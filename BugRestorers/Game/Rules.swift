import Foundation

/// Result of one move, for animation and bookkeeping.
struct MoveOutcome: Equatable {
    /// Cells that lost a layer, in animation order (tapped cell first, then rays / BFS order).
    var eaten: [Pos]
    /// Subset of `eaten` whose grime is now gone (same order). 2-layer cells are eaten but not cleared.
    var cleared: [Pos]
    /// Species of sleepers freed by this move (+1 charge each), in clearing order.
    var freedSleepers: [Species]
    /// Number of crumb cells cleared by this move (GameSession turns each into `GameSession.coinsPerCrumb` coins).
    var crumbs: Int
    /// Levels 201+: mould cells that got a 2nd layer because this move bit their patch without finishing it
    /// (row-major order). Animate after the eat animation (spec 02 section 4.1).
    var hardened: [Pos] = []
    /// Levels 201+: lock cells opened by this move (their key was cleared), row-major. Animate the padlock opening.
    var unlocked: [Pos] = []

    static let empty = MoveOutcome(eaten: [], cleared: [], freedSleepers: [], crumbs: 0)

    /// "Yum!" at >= 6 cells, "Glutton!" at >= 10 (spec 3.1). Counted on **cleared** cells (round 3 item 6,
    /// docs/10 2.5 A): biting the first layer of 2-layer grime is not a feast. Levels 1-40 have no layers, so it
    /// is the same as the eaten count there.
    var feedback: EatFeedback {
        if cleared.count >= 10 { return .glutton }
        if cleared.count >= 6 { return .yum }
        return .none
    }

    /// The pre-v2 tier by eaten cells (kept for callers that want the old behaviour).
    var eatenFeedback: EatFeedback {
        if eaten.count >= 10 { return .glutton }
        if eaten.count >= 6 { return .yum }
        return .none
    }
}

enum EatFeedback: Equatable { case none, yum, glutton }

/// Eating rules. Mirrors `tools/gen_levels.py` (`cells_to_eat`, `apply_cells`) exactly.
enum Rules {
    /// Cells eaten when `species` is used on `at`, in animation order. Empty = illegal move.
    ///
    /// - empty if `at` is out of bounds, clean, or a frame cell; empty if ant/longhorn tap varnish;
    /// - first element is always `at`;
    /// - rays (see `Species.rays` for the order) run outward while the next cell is in bounds and has
    ///   grime of the tapped colour (layers ignored); for ant/longhorn a ray stops before varnish;
    /// - caterpillar: BFS over 4-neighbours of the same colour, neighbour order up, right, down, left;
    /// - ladybug: only `at`, any colour (varnish too).
    static func cellsToEat(board: Board, species: Species, at: Pos) -> [Pos] {
        if board.mech != nil { return cellsToEatMech(board: board, species: species, at: at) }
        guard board.inBounds(at) else { return [] }
        let cell = board[at]
        guard let color = cell.grime, cell.special != .frame else { return [] }
        if !species.eatsVarnish && cell.special == .varnish { return [] }
        let w = board.width, h = board.height

        if species == .caterpillar {
            var out = [at]
            var seen = Set<Int>([board.index(at)])
            var head = 0
            let dirs = [(-1, 0), (0, 1), (1, 0), (0, -1)]  // up, right, down, left
            while head < out.count {
                let p = out[head]
                head += 1
                for (dr, dc) in dirs {
                    let nr = p.r + dr, nc = p.c + dc
                    if nr >= 0 && nr < h && nc >= 0 && nc < w {
                        let j = nr * w + nc
                        if !seen.contains(j) && board.cells[j].grime == color {
                            seen.insert(j)
                            out.append(Pos(nr, nc))
                        }
                    }
                }
            }
            return out
        }

        var out = [at]
        let blockVarnish = !species.eatsVarnish
        for ray in species.rays {
            var nr = at.r + ray.dr, nc = at.c + ray.dc
            while nr >= 0 && nr < h && nc >= 0 && nc < w {
                let c = board.cells[nr * w + nc]
                if c.grime != color || (blockVarnish && c.special == .varnish) { break }
                out.append(Pos(nr, nc))
                nr += ray.dr
                nc += ray.dc
            }
        }
        return out
    }

    /// `cellsToEat` with the mechanics of levels 201+ (spec 02 section 4.1; Python `_cells_to_eat_mech`):
    /// - tap: illegal on a locked cell and on a two-tone cell; the ladybug eats any one grime cell;
    /// - a cell matches the tapped colour if its colour or its second colour (two-tone) is that colour and it is
    ///   not locked: rays and the caterpillar stop before locked cells;
    /// - rays: reaching a tunnel cell, the ray goes on from the paired tunnel in the same direction; after eating
    ///   an arrow cell it turns to the arrow's direction; after eating a resin cell it stops; it never eats a cell
    ///   twice (stops there);
    /// - caterpillar: BFS as usual but it does not spread from resin cells (except from the tap); no tunnels.
    static func cellsToEatMech(board: Board, species: Species, at: Pos) -> [Pos] {
        guard board.inBounds(at), let m = board.mech else { return [] }
        let w = board.width, h = board.height
        let i0 = board.index(at)
        guard let color = board.cells[i0].grime, board.cells[i0].special != .frame else { return [] }
        if species == .ladybug { return [at] }
        let blockVarnish = !species.eatsVarnish
        if blockVarnish && board.cells[i0].special == .varnish { return [] }
        if m.grime2[i0] >= 0 || board.isLocked(i0) { return [] }

        func match(_ j: Int) -> Bool {
            guard let g = board.cells[j].grime else { return false }
            return (g == color || m.grime2[j] == color) && !board.isLocked(j)
        }

        if species == .caterpillar {
            var out = [i0]
            var seen = Set<Int>([i0])
            var head = 0
            let dirs = [(-1, 0), (0, 1), (1, 0), (0, -1)]  // up, right, down, left
            while head < out.count {
                let i = out[head]
                head += 1
                if i != i0 && m.resin[i] { continue }
                let r = i / w, c = i % w
                for (dr, dc) in dirs {
                    let nr = r + dr, nc = c + dc
                    if nr >= 0 && nr < h && nc >= 0 && nc < w {
                        let j = nr * w + nc
                        if !seen.contains(j) && match(j) {
                            seen.insert(j)
                            out.append(j)
                        }
                    }
                }
            }
            return out.map { board.pos($0) }
        }

        var out = [i0]
        var seen = Set<Int>([i0])
        let turn = [(-1, 0), (0, 1), (1, 0), (0, -1)]  // arrow directions: up, right, down, left
        for ray in species.rays {
            var dr = ray.dr, dc = ray.dc
            var r = at.r, c = at.c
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
                let j = nr * w + nc
                if seen.contains(j) || !match(j) || (blockVarnish && board.cells[j].special == .varnish) { break }
                seen.insert(j)
                out.append(j)
                if m.arrow[j] >= 0 { (dr, dc) = turn[m.arrow[j]] }
                if m.resin[j] { break }
                r = nr
                c = nc
            }
        }
        return out.map { board.pos($0) }
    }

    /// Mould (spec 02 section 4.1, Python `mold_hardens`): if the move eats at least one mould cell, every mould
    /// cell of the tapped colour's 8-connected group (before the move; two-tone cells count for both colours)
    /// that the move does not eat and that has 1 layer gets a 2nd layer. `cells[0]` is the tap. Flat indices,
    /// sorted; computed before the move is applied.
    static func moldHardens(board: Board, cells: [Pos]) -> [Int] {
        guard let m = board.mech, let tapPos = cells.first, board.inBounds(tapPos) else { return [] }
        let flat = cells.filter { board.inBounds($0) }.map { board.index($0) }
        guard flat.contains(where: { m.mold[$0] && board.cells[$0].grime != nil }) else { return [] }
        let w = board.width, h = board.height
        let tap = board.index(tapPos)
        guard let color = board.cells[tap].grime else { return [] }
        func has(_ j: Int) -> Bool {
            guard let g = board.cells[j].grime else { return false }
            return g == color || m.grime2[j] == color
        }
        var seen = Set<Int>([tap])
        var stack = [tap]
        while let i = stack.popLast() {
            let r = i / w, c = i % w
            for dr in -1...1 {
                for dc in -1...1 {
                    let nr = r + dr, nc = c + dc
                    if nr >= 0 && nr < h && nc >= 0 && nc < w {
                        let j = nr * w + nc
                        if !seen.contains(j) && has(j) {
                            seen.insert(j)
                            stack.append(j)
                        }
                    }
                }
            }
        }
        let eaten = Set(flat)
        return seen.filter { m.mold[$0] && !eaten.contains($0) && board.cells[$0].layers == 1 }.sorted()
    }

    /// Every listed cell with grime loses one layer; at 0 the grime is removed. Clean cells are skipped.
    /// Levels 201+: `cells[0]` is the tap (as `cellsToEat` returns it): mould hardening and opened locks.
    @discardableResult
    static func apply(board: inout Board, cells: [Pos]) -> MoveOutcome {
        var outcome = MoveOutcome.empty
        let harden = board.mech != nil ? moldHardens(board: board, cells: cells) : []
        for p in cells where board.inBounds(p) {
            let i = board.index(p)
            guard board.cells[i].grime != nil else { continue }
            outcome.eaten.append(p)
            board.cells[i].layers -= 1
            if board.cells[i].layers <= 0 {
                board.cells[i].layers = 0
                board.cells[i].grime = nil
                outcome.cleared.append(p)
                switch board.cells[i].special {
                case .sleeper: outcome.freedSleepers.append(board.cells[i].sleeperSpecies ?? .ant)
                case .crumb: outcome.crumbs += 1
                case .none, .frame, .varnish: break
                }
            }
        }
        if let m = board.mech {
            for i in harden { board.cells[i].layers = 2 }
            outcome.hardened = harden.map { board.pos($0) }
            let clearedFlat = Set(outcome.cleared.map { board.index($0) })
            outcome.unlocked = (0..<m.lockKey.count)
                .filter { m.lockKey[$0] >= 0 && clearedFlat.contains(m.lockKey[$0]) && board.cells[$0].grime != nil }
                .map { board.pos($0) }
        }
        return outcome
    }

    /// Booster eat (docs/09 2.1 "Vacuum" / "Rainbow bug"): every listed cell with grime loses one layer, any colour,
    /// locked / varnish / two-tone cells included. Unlike `apply`, mould never hardens. Opened locks are reported.
    @discardableResult
    static func removeLayer(board: inout Board, cells: [Pos]) -> MoveOutcome {
        var outcome = MoveOutcome.empty
        for p in cells where board.inBounds(p) {
            let i = board.index(p)
            guard board.cells[i].grime != nil else { continue }
            outcome.eaten.append(p)
            board.cells[i].layers -= 1
            if board.cells[i].layers <= 0 {
                board.cells[i].layers = 0
                board.cells[i].grime = nil
                outcome.cleared.append(p)
                switch board.cells[i].special {
                case .sleeper: outcome.freedSleepers.append(board.cells[i].sleeperSpecies ?? .ant)
                case .crumb: outcome.crumbs += 1
                case .none, .frame, .varnish: break
                }
            }
        }
        if let m = board.mech {
            let clearedFlat = Set(outcome.cleared.map { board.index($0) })
            outcome.unlocked = (0..<m.lockKey.count)
                .filter { m.lockKey[$0] >= 0 && clearedFlat.contains(m.lockKey[$0]) && board.cells[$0].grime != nil }
                .map { board.pos($0) }
        }
        return outcome
    }

    /// True if at least one species with a positive charge can eat something.
    static func hasLegalMove(board: Board, charges: [Species: Int]) -> Bool {
        for sp in Species.allCases where (charges[sp] ?? 0) > 0 {
            for i in 0..<board.cells.count where board.cells[i].grime != nil {
                if !cellsToEat(board: board, species: sp, at: board.pos(i)).isEmpty { return true }
            }
        }
        return false
    }

    /// 8-connected groups of the same colour ("pieces" as the player sees them). Each group is row-major sorted.
    static func groups(board: Board) -> [[Pos]] {
        let w = board.width, h = board.height
        var seen = [Bool](repeating: false, count: w * h)
        var result: [[Pos]] = []
        for i in 0..<(w * h) {
            guard let color = board.cells[i].grime, !seen[i] else { continue }
            seen[i] = true
            var stack = [i]
            var comp: [Int] = []
            while let j = stack.popLast() {
                comp.append(j)
                let r = j / w, c = j % w
                for dr in -1...1 {
                    for dc in -1...1 {
                        let nr = r + dr, nc = c + dc
                        if nr >= 0 && nr < h && nc >= 0 && nc < w {
                            let k = nr * w + nc
                            if !seen[k] && board.cells[k].grime == color {
                                seen[k] = true
                                stack.append(k)
                            }
                        }
                    }
                }
            }
            result.append(comp.sorted().map { board.pos($0) })
        }
        return result
    }

    /// The group containing `p` (empty if clean).
    static func group(board: Board, containing p: Pos) -> [Pos] {
        groups(board: board).first(where: { $0.contains(p) }) ?? []
    }

    /// Preview aid for bee / scarab: an 8-neighbour of `at` where the same species would eat strictly more
    /// cells (the most; ties -> row-major first), or nil. The tap itself is never moved: the UI only marks
    /// this cell next to the preview ("the centre is here").
    static func betterTap(board: Board, species: Species, at: Pos) -> Pos? {
        guard species == .bee || species == .scarab else { return nil }
        let here = cellsToEat(board: board, species: species, at: at).count
        guard here > 0 else { return nil }
        var best: (count: Int, pos: Pos)?
        for dr in -1...1 {
            for dc in -1...1 where dr != 0 || dc != 0 {
                let p = Pos(at.r + dr, at.c + dc)
                guard board.inBounds(p), board[p].grime == board[at].grime else { continue }
                let n = cellsToEat(board: board, species: species, at: p).count
                if n > here && (best == nil || n > best!.count) { best = (n, p) }
            }
        }
        return best?.pos
    }

    /// Stars for a won level: 3 if moves <= par, 2 if <= par + 1, else 1. Ladybug moves count.
    static func stars(moves: Int, par: Int) -> Int {
        if moves <= par { return 3 }
        if moves <= par + 1 { return 2 }
        return 1
    }

    /// Stars with the "Net" booster (docs/09 2.1): a win in `par + 1` moves counts as 3 stars.
    static func stars(moves: Int, par: Int, net: Bool) -> Int {
        net ? stars(moves: moves, par: par + 1) : stars(moves: moves, par: par)
    }
}
