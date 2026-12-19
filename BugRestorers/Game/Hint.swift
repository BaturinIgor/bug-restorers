import Foundation

struct HintMove: Equatable {
    let species: Species
    let pos: Pos
    /// True when taken from the generator's stored solution, false for the greedy fallback.
    let fromSolution: Bool
}

/// "Magnifier" booster (spec section 5).
/// 1. Stored solution: each solution move is valid while it still eats exactly the cells it ate when the
///    solution was replayed from the start (its piece is intact) and its species has a charge. This works
///    in any order the player solved other pieces.
/// 2. Otherwise the solver: first move of the cheapest solution with the charges left (if none, the same
///    with the sleepers still under grime counted as freed, if its first move's species has a charge now).
/// 3. Otherwise greedy: a move that clears a whole same-colour group (largest group first, then the species
///    with most charges left), else the move that eats the most cells. Ladybug only as a last resort.
enum Hint {
    /// Cell sets eaten by each solution move when replayed from the level start (index-aligned with
    /// `level.solutionMoves`). Cache it per level.
    static func expectedSets(level: LevelDef) -> [Set<Pos>] {
        var board = Board(level: level)
        var out: [Set<Pos>] = []
        for m in level.solutionMoves {
            let cells = Rules.cellsToEat(board: board, species: m.species, at: m.pos)
            out.append(Set(cells))
            Rules.apply(board: &board, cells: cells)
        }
        return out
    }

    static func next(board: Board, charges: [Species: Int], level: LevelDef, expected: [Set<Pos>]? = nil,
                     solver: Solver? = nil) -> HintMove? {
        guard !board.isClean else { return nil }
        let exp = expected ?? expectedSets(level: level)
        let moves = level.solutionMoves
        for (k, m) in moves.enumerated() where k < exp.count && (charges[m.species] ?? 0) > 0 {
            let cells = Rules.cellsToEat(board: board, species: m.species, at: m.pos)
            if !cells.isEmpty && Set(cells) == exp[k] {
                return HintMove(species: m.species, pos: m.pos, fromSolution: true)
            }
        }
        if let move = solved(board: board, charges: charges, solver: solver ?? Solver(board: board, species: level.squad)) {
            return move
        }
        return greedy(board: board, charges: charges)
    }

    /// First move of the solver's cheapest solution (see type doc, step 2); nil if none / search too big.
    static func solved(board: Board, charges: [Species: Int], solver: Solver) -> HintMove? {
        let attempts = [Solver.chargeVector(charges),
                        Solver.chargeVector(charges, extra: Solver.remainingSleepers(board))]
        for ch in attempts {
            solver.nodes = 0
            guard let sol = try? solver.bestWith(board, charges: ch) else { continue }
            if let m = sol.first, let sp = Species(index: m[0]), (charges[sp] ?? 0) > 0 {
                return HintMove(species: sp, pos: Pos(m[1], m[2]), fromSolution: false)
            }
        }
        return nil
    }

    /// Update 1.1 idle nudge (the player has not touched the screen for 7 s): a good move found without the
    /// solver, so it is cheap enough for the main thread on any board. A still-valid stored solution move (the
    /// selected bug's first, if it has one), else the greedy move of the selected bug, else any greedy move.
    /// Never the ladybug (it is a rescue, not "a good move").
    static func idle(board: Board, charges: [Species: Int], level: LevelDef, expected: [Set<Pos>],
                     prefer: Species?) -> HintMove? {
        guard !board.isClean else { return nil }
        var valid: [HintMove] = []
        for (k, m) in level.solutionMoves.enumerated() where k < expected.count && m.species != .ladybug
            && (charges[m.species] ?? 0) > 0 {
            let cells = Rules.cellsToEat(board: board, species: m.species, at: m.pos)
            if !cells.isEmpty && Set(cells) == expected[k] {
                valid.append(HintMove(species: m.species, pos: m.pos, fromSolution: true))
            }
        }
        if let m = valid.first(where: { $0.species == prefer }) ?? valid.first { return m }
        var noLadybug = charges
        noLadybug[.ladybug] = 0
        if let p = prefer, p != .ladybug, (charges[p] ?? 0) > 0,
           let m = greedy(board: board, charges: [p: charges[p] ?? 0]) {
            return m
        }
        return greedy(board: board, charges: noLadybug)
    }

    /// Review round 13 gate of the idle nudge: RC kill switch, campaign levels up to `maxLevel` only (not the
    /// daily / event levels, id 0), never on hard / very hard / boss levels, and once per attempt.
    static func idleAllowed(enabled: Bool, levelNumber: Int, maxLevel: Int, hard: Bool, boss: Bool,
                            shownThisAttempt: Bool) -> Bool {
        enabled && levelNumber >= 1 && levelNumber <= maxLevel && !hard && !boss && !shownThisAttempt
    }

    static func greedy(board: Board, charges: [Species: Int]) -> HintMove? {
        let avail = Species.playable.filter { (charges[$0] ?? 0) > 0 }
        let groups = Rules.groups(board: board).sorted { $0.count > $1.count }
        var best: (size: Int, charges: Int, move: HintMove)?
        for g in groups {
            if let b = best, b.size > g.count { break }
            let target = Set(g)
            for sp in avail {
                for p in g {
                    let e = Rules.cellsToEat(board: board, species: sp, at: p)
                    if e.count == g.count && Set(e) == target {
                        let ch = charges[sp] ?? 0
                        if best == nil || g.count > best!.size || (g.count == best!.size && ch > best!.charges) {
                            best = (g.count, ch, HintMove(species: sp, pos: p, fromSolution: false))
                        }
                        break
                    }
                }
            }
        }
        if let b = best { return b.move }
        var top: (count: Int, move: HintMove)?
        for sp in avail {
            for i in 0..<board.cells.count where board.cells[i].grime != nil {
                let p = board.pos(i)
                let n = Rules.cellsToEat(board: board, species: sp, at: p).count
                if n > 0 && (top == nil || n > top!.count) { top = (n, HintMove(species: sp, pos: p, fromSolution: false)) }
            }
        }
        if let t = top { return t.move }
        if (charges[.ladybug] ?? 0) > 0, let i = board.cells.firstIndex(where: { $0.grime != nil }) {
            return HintMove(species: .ladybug, pos: board.pos(i), fromSolution: false)
        }
        return nil
    }
}
