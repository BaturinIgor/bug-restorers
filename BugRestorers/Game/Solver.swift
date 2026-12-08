import Foundation

// Minimum-move solver. Line-by-line port of `Solver` in tools/gen_levels.py (the reference):
// same move order, same lower bound, same search, so `Generator` gets the same par / solution /
// charges as the Python tools (golden tests in Tests/GeneratorTests.swift).
//
// Same-colour 8-connected groups ("parts") never interact: every move eats cells of one part only and
// eating never merges anything. Moves on different parts commute, so the search only branches on the
// moves of the FIRST part (smallest cell index).
// Lower bound: cells that no single move can eat together now never can later (rays and floods only get
// shorter), so a greedy set of pairwise "never together" cells needs at least the sum of their layers.
// Moves of a part: for each species (index order) and tap (ascending index) the eaten set; duplicates and
// strict subsets of another move of the same species are dropped; tried biggest first, ties: the most
// specific bug first (ant, longhorn, bee, scarab, caterpillar: `rank`), then the lower tap index.
// The ladybug (booster) is not part of the solver.

struct SolverAbort: Error {}

/// Static per-cell data of a board with mechanics (levels 201+), taken from the board the solver is built for
/// (grime colours never change; cells only disappear). Port of `SolverMech` in tools/gen_levels.py.
/// Parts are 8-connected through cells that share a colour, plus `links` (key <-> its locks; cells around a
/// tunnel <-> cells around its pair that share a colour). The solver's invariants hold: a move eats inside one
/// part, eating never merges parts, and with locks open (`relaxed`) rays only get shorter, so the lower bound
/// uses the relaxed moves.
struct SolverMech {
    let col: [Int]          // primary colour, -1 = clean
    let cmask: [Int]        // colour bits (two-tone: 2 bits), 0 = clean
    let lockKey: [Int]
    let resin: [Bool]
    let arrow: [Int]
    let mold: [Bool]
    let grime2: [Int]
    let tunnel: [Int]
    let links: [[Int]]      // sorted
    let hasLocks: Bool

    init(board b: Board, mech m: Mechanics) {
        let w = b.width, h = b.height, n = w * h
        var col = [Int](repeating: -1, count: n)
        var cmask = [Int](repeating: 0, count: n)
        for i in 0..<n {
            if let g = b.cells[i].grime, !b.cells[i].isFrame {
                col[i] = g
                cmask[i] = (1 << g) | (m.grime2[i] >= 0 ? (1 << m.grime2[i]) : 0)
            }
        }
        var links = [Set<Int>](repeating: [], count: n)
        for i in 0..<n where m.lockKey[i] >= 0 {
            links[i].insert(m.lockKey[i])
            links[m.lockKey[i]].insert(i)
        }
        func around(_ t: Int) -> [Int] {
            let r = t / w, c = t % w
            var out: [Int] = []
            for dr in -1...1 {
                for dc in -1...1 where dr != 0 || dc != 0 {
                    let nr = r + dr, nc = c + dc
                    if nr >= 0 && nr < h && nc >= 0 && nc < w && cmask[nr * w + nc] != 0 { out.append(nr * w + nc) }
                }
            }
            return out
        }
        for a in 0..<n where m.tunnel[a] > a {
            let t = m.tunnel[a]
            for x in around(a) {
                for y in around(t) where x != y && (cmask[x] & cmask[y]) != 0 {
                    links[x].insert(y)
                    links[y].insert(x)
                }
            }
        }
        self.col = col
        self.cmask = cmask
        self.lockKey = m.lockKey
        self.resin = m.resin
        self.arrow = m.arrow
        self.mold = m.mold
        self.grime2 = m.grime2
        self.tunnel = m.tunnel
        self.links = links.map { $0.sorted() }
        self.hasLocks = m.lockKey.contains { $0 >= 0 }
    }
}

/// One move of a solver solution: species index (`Species.index`) and tapped flat index.
struct SolverStep: Equatable {
    let species: Int
    let tap: Int
}

final class Solver {
    typealias Part = [Int: Int]   // flat index -> layers

    struct Move {
        let species: Int
        let tap: Int
        let eaten: [Int]          // sorted
    }

    private struct LBKey: Hashable { let key: [Int]; let mask: Int }
    private struct FailKey: Hashable { let keys: [[Int]]; let charges: [Int]? }

    static let playN = 5
    /// Tie-break rank per species index (ant, longhorn, bee, caterpillar, scarab): caterpillar last.
    static let rank = [0, 1, 2, 4, 3]
    static let defaultNodeLimit = 200_000
    /// Node limit for the in-game dead-end check (also used by the bots in tools/sim_players.py).
    static let deadEndNodeLimit = 20_000
    /// Node budget of the live "3 stars still reachable?" check after every move (same as the dead-end check).
    static let starCheckNodeLimit = 20_000
    /// Node budget per board of the "Where did I lose a move?" review on the win screen (runs once, on tap).
    static let reviewNodeLimit = 400_000
    static let inf = 1 << 20
    private static let bfsDirs = [(-1, 0), (0, 1), (1, 0), (0, -1)]  // up, right, down, left

    let width: Int
    let height: Int
    let varnish: [Bool]
    let allowed: [Int]
    /// Levels 201+ (nil = the rules of levels 1-200).
    let mech: SolverMech?
    var nodeLimit: Int
    var nodes = 0

    private var moveCache: [[Int]: [Move]] = [:]
    private var moveCacheRelaxed: [[Int]: [Move]] = [:]
    private var lbCache: [LBKey: Int] = [:]
    private var fail: [FailKey: Int] = [:]

    init(width: Int, height: Int, varnish: [Bool], allowed: [Int], nodeLimit: Int = Solver.defaultNodeLimit,
         mech: SolverMech? = nil) {
        self.width = width
        self.height = height
        self.varnish = varnish
        self.allowed = allowed.sorted()
        self.nodeLimit = nodeLimit
        self.mech = mech
    }

    /// Solver for a board (varnish and the mechanics of levels 201+ taken from it; they never change during play).
    convenience init(board: Board, species: [Species], nodeLimit: Int = Solver.defaultNodeLimit) {
        self.init(width: board.width, height: board.height, varnish: board.cells.map { $0.special == .varnish },
                  allowed: species.filter { $0 != .ladybug }.map(\.index), nodeLimit: nodeLimit,
                  mech: board.mech.map { SolverMech(board: board, mech: $0) })
    }

    // MARK: geometry

    /// Sorted eaten cells of species index `sp` tapped at `i` inside one part; nil = illegal.
    /// `relaxed`: locks count as open (lower bound only).
    func eat(_ cells: Part, _ sp: Int, _ i: Int, relaxed: Bool = false) -> [Int]? {
        if let m = mech { return eatMech(m, cells, sp, i, relaxed) }
        let w = width, h = height
        let novar = sp <= 1
        if novar && varnish[i] { return nil }
        if sp == 3 {
            var out = [i]
            var seen = Set<Int>([i])
            var head = 0
            while head < out.count {
                let j = out[head]
                head += 1
                let r = j / w, c = j % w
                for (dr, dc) in Solver.bfsDirs {
                    let nr = r + dr, nc = c + dc
                    if nr >= 0 && nr < h && nc >= 0 && nc < w {
                        let k = nr * w + nc
                        if cells[k] != nil && !seen.contains(k) {
                            seen.insert(k)
                            out.append(k)
                        }
                    }
                }
            }
            return out.sorted()
        }
        var out = [i]
        let r = i / w, c = i % w
        let rays = Species(index: sp)?.rays ?? []
        for ray in rays {
            var nr = r + ray.dr, nc = c + ray.dc
            while nr >= 0 && nr < h && nc >= 0 && nc < w {
                let k = nr * w + nc
                if cells[k] == nil || (novar && varnish[k]) { break }
                out.append(k)
                nr += ray.dr
                nc += ray.dc
            }
        }
        return out.sorted()
    }

    /// Python `_eat_mech`: `Rules.cellsToEatMech` inside one part. A lock is shut while its key is in `cells`
    /// (key and lock are linked, so both are in the same part while both have grime).
    private func eatMech(_ m: SolverMech, _ cells: Part, _ sp: Int, _ i: Int, _ relaxed: Bool) -> [Int]? {
        let w = width, h = height
        let novar = sp <= 1
        if novar && varnish[i] { return nil }
        if m.grime2[i] >= 0 { return nil }
        let lk = m.lockKey
        if !relaxed && lk[i] >= 0 && cells[lk[i]] != nil { return nil }
        guard m.col[i] >= 0 else { return nil }
        let bit = 1 << m.col[i]
        func ok(_ k: Int) -> Bool {
            cells[k] != nil && (m.cmask[k] & bit) != 0 && (relaxed || lk[k] < 0 || cells[lk[k]] == nil)
        }
        if sp == 3 {
            var out = [i]
            var seen = Set<Int>([i])
            var head = 0
            while head < out.count {
                let j = out[head]
                head += 1
                if j != i && m.resin[j] { continue }
                let r = j / w, c = j % w
                for (dr, dc) in Solver.bfsDirs {
                    let nr = r + dr, nc = c + dc
                    if nr >= 0 && nr < h && nc >= 0 && nc < w {
                        let k = nr * w + nc
                        if !seen.contains(k) && ok(k) {
                            seen.insert(k)
                            out.append(k)
                        }
                    }
                }
            }
            return out.sorted()
        }
        var out = [i]
        var seen = Set<Int>([i])
        let r0 = i / w, c0 = i % w
        let rays = Species(index: sp)?.rays ?? []
        for ray in rays {
            var dr = ray.dr, dc = ray.dc
            var r = r0, c = c0
            while true {
                var nr = r + dr, nc = c + dc
                var hops = 0
                while nr >= 0 && nr < h && nc >= 0 && nc < w && m.tunnel[nr * w + nc] >= 0 && hops < 4 {
                    let t = m.tunnel[nr * w + nc]
                    nr = t / w + dr
                    nc = t % w + dc
                    hops += 1
                }
                guard nr >= 0 && nr < h && nc >= 0 && nc < w else { break }
                let k = nr * w + nc
                if seen.contains(k) || !ok(k) || (novar && varnish[k]) { break }
                seen.insert(k)
                out.append(k)
                if m.arrow[k] >= 0 { (dr, dc) = Solver.bfsDirs[m.arrow[k]] }
                if m.resin[k] { break }
                r = nr
                c = nc
            }
        }
        return out.sorted()
    }

    /// Part cells after the move (sp, tap) ate `eaten`: one layer off every eaten cell, then (levels 201+)
    /// mould hardening as in `Rules.moldHardens`. Python `Solver.bite`.
    func bite(_ part: Part, _ sp: Int, _ tap: Int, _ eaten: [Int]) -> Part {
        var rest = part
        for j in eaten {
            if rest[j]! <= 1 { rest[j] = nil } else { rest[j]! -= 1 }
        }
        guard let m = mech, eaten.contains(where: { m.mold[$0] }), m.col[tap] >= 0 else { return rest }
        let w = width, h = height
        let bit = 1 << m.col[tap]
        var seen = Set<Int>([tap])
        var stack = [tap]
        while let j = stack.popLast() {
            let r = j / w, c = j % w
            for dr in -1...1 {
                for dc in -1...1 {
                    let nr = r + dr, nc = c + dc
                    if nr >= 0 && nr < h && nc >= 0 && nc < w {
                        let k = nr * w + nc
                        if !seen.contains(k) && part[k] != nil && (m.cmask[k] & bit) != 0 {
                            seen.insert(k)
                            stack.append(k)
                        }
                    }
                }
            }
        }
        let es = Set(eaten)
        for k in seen where m.mold[k] && !es.contains(k) && rest[k] == 1 { rest[k] = 2 }
        return rest
    }

    /// 8-connected parts of a cell dictionary, ordered by their smallest index.
    func split(_ cells: Part) -> [Part] {
        if let m = mech { return splitMech(m, cells) }
        let w = width, h = height
        var seen = Set<Int>()
        var parts: [Part] = []
        for i in cells.keys.sorted() where !seen.contains(i) {
            seen.insert(i)
            var stack = [i]
            var part: Part = [:]
            while let j = stack.popLast() {
                part[j] = cells[j]
                let r = j / w, c = j % w
                for dr in -1...1 {
                    let nr = r + dr
                    if nr < 0 || nr >= h { continue }
                    for dc in -1...1 {
                        let nc = c + dc
                        if nc >= 0 && nc < w {
                            let k = nr * w + nc
                            if cells[k] != nil && !seen.contains(k) {
                                seen.insert(k)
                                stack.append(k)
                            }
                        }
                    }
                }
            }
            parts.append(part)
        }
        return parts
    }

    /// Parts with mechanics: 8-adjacent cells sharing a colour, plus `SolverMech.links`; by smallest index.
    private func splitMech(_ m: SolverMech, _ cells: Part) -> [Part] {
        let w = width, h = height
        var seen = Set<Int>()
        var parts: [Part] = []
        for i in cells.keys.sorted() where !seen.contains(i) {
            seen.insert(i)
            var stack = [i]
            var part: Part = [:]
            while let j = stack.popLast() {
                part[j] = cells[j]
                let r = j / w, c = j % w
                let mj = m.cmask[j]
                for dr in -1...1 {
                    let nr = r + dr
                    if nr < 0 || nr >= h { continue }
                    for dc in -1...1 {
                        let nc = c + dc
                        if nc >= 0 && nc < w {
                            let k = nr * w + nc
                            if cells[k] != nil && !seen.contains(k) && (m.cmask[k] & mj) != 0 {
                                seen.insert(k)
                                stack.append(k)
                            }
                        }
                    }
                }
                for k in m.links[j] where cells[k] != nil && !seen.contains(k) {
                    seen.insert(k)
                    stack.append(k)
                }
            }
            parts.append(part)
        }
        return parts
    }

    /// Same-colour 8-connected groups of a board, ordered by smallest index.
    func parts(of board: Board) -> [Part] {
        if mech != nil {
            var cells: Part = [:]
            for i in 0..<board.cells.count where board.cells[i].grime != nil && !board.cells[i].isFrame {
                cells[i] = max(1, board.cells[i].layers)
            }
            return split(cells)
        }
        var out: [Part] = []
        let colours = Set(board.cells.compactMap { $0.isFrame ? nil : $0.grime }).sorted()
        for col in colours {
            var cells: Part = [:]
            for i in 0..<board.cells.count where board.cells[i].grime == col && !board.cells[i].isFrame {
                cells[i] = max(1, board.cells[i].layers)
            }
            out += split(cells)
        }
        out.sort { Solver.minKey($0) < Solver.minKey($1) }
        return out
    }

    static func minKey(_ p: Part) -> Int { p.keys.min() ?? Int.max }

    static func key(_ cells: Part) -> [Int] {
        var out: [Int] = []
        out.reserveCapacity(cells.count * 2)
        for i in cells.keys.sorted() {
            out.append(i)
            out.append(cells[i]!)
        }
        return out
    }

    /// Moves in search order: key (-cells eaten, species index, tap). `relaxed`: locks open (lower bound).
    func moves(_ cells: Part, _ key: [Int], relaxed: Bool = false) -> [Move] {
        if let m = relaxed ? moveCacheRelaxed[key] : moveCache[key] { return m }
        var out: [Move] = []
        let idx = cells.keys.sorted()
        for sp in allowed {
            var seen = Set<[Int]>()
            var mine: [(tap: Int, eaten: [Int], set: Set<Int>)] = []
            for i in idx {
                guard let e = eat(cells, sp, i, relaxed: relaxed), !seen.contains(e) else { continue }
                seen.insert(e)
                mine.append((i, e, Set(e)))
            }
            for m in mine {
                let dominated = mine.contains { $0.set.count > m.set.count && m.set.isStrictSubset(of: $0.set) }
                if !dominated { out.append(Move(species: sp, tap: m.tap, eaten: m.eaten)) }
            }
        }
        out.sort { a, b in
            if a.eaten.count != b.eaten.count { return a.eaten.count > b.eaten.count }
            if a.species != b.species { return Solver.rank[a.species] < Solver.rank[b.species] }
            return a.tap < b.tap
        }
        if relaxed { moveCacheRelaxed[key] = out } else { moveCache[key] = out }
        return out
    }

    /// Lower bound on the moves a part needs with the species whose bit is set in `mask`.
    func lowerBound(_ cells: Part, _ key: [Int], _ mask: Int) -> Int {
        let ck = LBKey(key: key, mask: mask)
        if let v = lbCache[ck] { return v }
        var co: [Int: Set<Int>] = [:]
        for i in cells.keys { co[i] = [] }
        let relaxed = mech?.hasLocks ?? false
        for m in moves(cells, key, relaxed: relaxed) where (mask >> m.species) & 1 == 1 {
            for i in m.eaten { co[i]!.formUnion(m.eaten) }
        }
        var v = 0
        if co.values.contains(where: { $0.isEmpty }) {
            v = Solver.inf
        } else {
            let order = cells.keys.sorted { a, b in
                let ca = co[a]!.count, cb = co[b]!.count
                if ca != cb { return ca < cb }
                let la = cells[a]!, lb = cells[b]!
                if la != lb { return la > lb }
                return a < b
            }
            var blocked = Set<Int>()
            for i in order where !blocked.contains(i) {
                v += cells[i]!
                blocked.formUnion(co[i]!)
            }
        }
        lbCache[ck] = v
        return v
    }

    private static func mask(_ charges: [Int]?) -> Int {
        guard let ch = charges else { return 31 }
        var m = 0
        for t in 0..<playN where ch[t] > 0 { m |= 1 << t }
        return m
    }

    // MARK: search

    private func dfs(_ parts: [Part], _ keys: [[Int]], _ charges: [Int]?, _ budget: Int) throws -> [SolverStep]? {
        if parts.isEmpty { return [] }
        nodes += 1
        if nodes > nodeLimit { throw SolverAbort() }
        let mask = Solver.mask(charges)
        var total = 0
        for (p, k) in zip(parts, keys) {
            total += lowerBound(p, k, mask)
            if total > budget { return nil }
        }
        let mk = FailKey(keys: keys, charges: charges)
        if (fail[mk] ?? -1) >= budget { return nil }
        let first = parts[0], fkey = keys[0]
        for m in moves(first, fkey) {
            if let ch = charges, ch[m.species] <= 0 { continue }
            let rest = bite(first, m.species, m.tap, m.eaten)
            var np = split(rest) + parts.dropFirst()
            np.sort { Solver.minKey($0) < Solver.minKey($1) }
            var ch2: [Int]? = nil
            if var ch = charges {
                ch[m.species] -= 1
                ch2 = ch
            }
            if let r = try dfs(np, np.map { Solver.key($0) }, ch2, budget - 1) {
                return [SolverStep(species: m.species, tap: m.tap)] + r
            }
        }
        fail[mk] = budget
        return nil
    }

    private func ida(_ parts: [Part], _ charges: [Int]?) throws -> [SolverStep]? {
        let keys = parts.map { Solver.key($0) }
        let mask = Solver.mask(charges)
        var bound = 0
        for (p, k) in zip(parts, keys) { bound += lowerBound(p, k, mask) }
        let limit = charges.map { $0.reduce(0, +) } ?? parts.reduce(0) { $0 + $1.values.reduce(0, +) }
        while bound <= limit {
            if let r = try dfs(parts, keys, charges, bound) { return r }
            bound += 1
        }
        return nil
    }

    /// Optimal solution ignoring charges (each part solved on its own): par, usage per species index (0..4)
    /// and the moves as [speciesIndex, r, c]. Throws `SolverAbort` past `nodeLimit`.
    func bestUnlimited(_ board: Board) throws -> (par: Int, usage: [Int], solution: [[Int]])? {
        var sol: [SolverStep] = []
        for part in parts(of: board) {
            guard let r = try ida([part], nil) else { return nil }
            sol += r
        }
        var usage = [Int](repeating: 0, count: Solver.playN)
        for s in sol { usage[s.species] += 1 }
        return (sol.count, usage, sol.map { [$0.species, $0.tap / width, $0.tap % width] })
    }

    /// Cheapest solution within `charges` (5 counts, species index order) as [speciesIndex, r, c]; nil = none.
    func bestWith(_ board: Board, charges: [Int]) throws -> [[Int]]? {
        guard let r = try ida(parts(of: board), charges) else { return nil }
        return r.map { [$0.species, $0.tap / width, $0.tap % width] }
    }

    /// Is there any solution within `charges`?
    func feasible(_ board: Board, charges: [Int]) throws -> Bool {
        let ps = parts(of: board)
        return try dfs(ps, ps.map { Solver.key($0) }, charges, charges.reduce(0, +)) != nil
    }

    // MARK: game helpers

    /// Charges as 5 counts in species index order (ladybug ignored), plus `extra` species (+1 each).
    static func chargeVector(_ charges: [Species: Int], extra: [Species] = []) -> [Int] {
        var v = Species.playable.map { max(0, charges[$0] ?? 0) }
        for s in extra where s != .ladybug { v[s.index] += 1 }
        return v
    }

    /// Species of sleepers still under grime.
    static func remainingSleepers(_ board: Board) -> [Species] {
        board.cells.compactMap { $0.special == .sleeper && $0.grime != nil ? ($0.sleeperSpecies ?? .ant) : nil }
    }

    // MARK: star helpers (round-3 panel: "the star is lost silently")

    /// Bounded check: can the board be cleared in at most `budget` moves within `charges` (5 counts, nil =
    /// unlimited)? One depth-first pass with the lower bound as the cut-off, no iterative deepening.
    /// Throws `SolverAbort` past `nodeLimit` (the caller sets it; `nodes` is reset here).
    func canFinish(_ board: Board, charges: [Int]?, within budget: Int) throws -> Bool {
        if board.isClean { return budget >= 0 }
        guard budget > 0 else { return false }
        nodes = 0
        let ps = parts(of: board)
        return try dfs(ps, ps.map { Solver.key($0) }, charges, budget) != nil
    }

    /// Optimal solution of at most `budget` moves within `charges` (nil = unlimited) as [speciesIndex, r, c]:
    /// iterative deepening from the lower bound up to `budget`. Nil = none within the budget.
    func bestWithin(_ board: Board, charges: [Int]?, budget: Int) throws -> [[Int]]? {
        if board.isClean { return [] }
        nodes = 0
        let ps = parts(of: board)
        let keys = ps.map { Solver.key($0) }
        let mask = Solver.mask(charges)
        var bound = 0
        for (p, k) in zip(ps, keys) { bound += lowerBound(p, k, mask) }
        while bound <= budget {
            if let r = try dfs(ps, keys, charges, bound) {
                return r.map { [$0.species, $0.tap / width, $0.tap % width] }
            }
            bound += 1
        }
        return nil
    }

    /// Live star check for `GameSession`: true = 3 stars are still reachable after `moves` moves (sleepers still
    /// under grime counted as freed, ladybugs ignored), false = out of reach, nil = unknown (node limit).
    func threeStarsReachable(board: Board, charges: [Species: Int], moves: Int, par: Int) -> Bool? {
        if moves > par { return false }
        if board.isClean { return true }
        let saved = nodeLimit
        nodeLimit = Solver.starCheckNodeLimit
        defer { nodeLimit = saved }
        do {
            return try canFinish(board, charges: Solver.chargeVector(charges, extra: Solver.remainingSleepers(board)),
                                 within: par - moves)
        } catch {
            return nil
        }
    }

    /// Dead end: the bug charges (no ladybug) cannot clear the board even if every sleeper still under grime
    /// were already freed. False when the board is clean or the search runs out of nodes (unknown).
    func isDeadEnd(board: Board, charges: [Species: Int]) -> Bool {
        if board.isClean { return false }
        nodes = 0
        let saved = nodeLimit
        nodeLimit = Solver.deadEndNodeLimit
        defer { nodeLimit = saved }
        do {
            return try !feasible(board, charges: Solver.chargeVector(charges, extra: Solver.remainingSleepers(board)))
        } catch {
            return false
        }
    }
}
