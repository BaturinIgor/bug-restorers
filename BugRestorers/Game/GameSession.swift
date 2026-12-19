import Foundation
import Combine

/// Analytics / economy hooks. The app wires this to GameCore (Analytics, Economy); Game/ does not import it.
/// All methods have empty default implementations.
@MainActor
protocol GameSessionDelegate: AnyObject {
    func gameSessionDidStart(_ session: GameSession)
    /// After every move (analytics `level_move`).
    func gameSession(_ session: GameSession, didMove move: MoveRecord)
    func gameSession(_ session: GameSession, didWin stars: Int)
    /// No legal move left with grime remaining (analytics `level_fail`; show "One more try?").
    func gameSessionDidFail(_ session: GameSession)
    /// Crumbs cleared: `coins` = crumbs * GameSession.coinsPerCrumb. Each crumb pays once per session, even after undo.
    func gameSession(_ session: GameSession, didCollectCoins coins: Int)
    func gameSession(_ session: GameSession, didFreeSleeper species: Species)
    /// `free` = one of the level's free undos was used; false = the UI must have charged a booster.
    func gameSession(_ session: GameSession, didUndo free: Bool)
    func gameSession(_ session: GameSession, didGrantCharges species: Species, count: Int)
}

extension GameSessionDelegate {
    func gameSessionDidStart(_ session: GameSession) {}
    func gameSession(_ session: GameSession, didMove move: MoveRecord) {}
    func gameSession(_ session: GameSession, didWin stars: Int) {}
    func gameSessionDidFail(_ session: GameSession) {}
    func gameSession(_ session: GameSession, didCollectCoins coins: Int) {}
    func gameSession(_ session: GameSession, didFreeSleeper species: Species) {}
    func gameSession(_ session: GameSession, didUndo free: Bool) {}
    func gameSession(_ session: GameSession, didGrantCharges species: Species, count: Int) {}
}

/// One played move, for analytics and the Wordle-like share grid.
struct MoveRecord: Equatable {
    let index: Int            // 1-based
    let species: Species
    let pos: Pos
    let cellsEaten: Int
    /// "wasted": the move did not eat a whole same-colour group (it split a piece).
    let wasted: Bool
    /// v2: "vacuum" / "rainbow" for a booster move (then `species` is `.ladybug`, a placeholder); nil for bug moves.
    var booster: String? = nil
}

/// "Where did I lose a move?" (win screen with < 3 stars): the first move after which 3 stars were out of reach,
/// the board before it and the optimal move instead (ghost preview). See `GameSession.starLossReview()`.
struct StarLossReview: Equatable {
    /// 1-based index of the move that cost the star.
    let moveIndex: Int
    /// Board before that move.
    let board: Board
    let played: MoveRecord
    /// Cells the played move ate (on `board`).
    let playedCells: [Pos]
    /// First move of an optimal finish from `board` (nil = the solver ran out of nodes).
    let better: HintMove?
    /// Cells `better` would eat (on `board`), for the ghost preview.
    let betterCells: [Pos]
    /// Moves an optimal finish from `board` needs (par - moveIndex + 1 at most).
    let optimalLeft: Int?
}

/// State of one level attempt.
///
/// Flow: `select(_:)` a species, `play(at:)` returns a `MoveOutcome` and sets phase `.animating`
/// (the model `board` is already updated; `boardBeforeMove` still shows the old grime). The UI animates
/// `outcome.eaten` in order (70 ms per cell), then calls `finishMove()`, which applies win/fail.
/// A UI without animation calls `finishMove()` right away.
///
/// After every settled move `isDeadEnd` tells whether the bug charges can still clear the board (the solver,
/// sleepers still under grime counted as freed, ladybugs ignored). The UI then offers undo / ladybug right
/// away; the level only fails when no legal move is left.
@MainActor
final class GameSession: ObservableObject {
    enum Phase: Equatable {
        case playing
        case animating
        case won(stars: Int)
        case failed
    }

    static let coinsPerCrumb = 5

    let level: LevelDef
    weak var delegate: GameSessionDelegate?

    @Published private(set) var phase: Phase = .playing
    @Published private(set) var board: Board
    /// Board before the move being animated (nil when not animating).
    @Published private(set) var boardBeforeMove: Board?
    @Published private(set) var charges: [Species: Int]
    @Published var selectedSpecies: Species?
    @Published private(set) var moves: Int = 0
    @Published private(set) var lastOutcome: MoveOutcome?
    @Published private(set) var freeUndosLeft: Int
    @Published private(set) var coinsCollected: Int = 0
    @Published private(set) var history: [MoveRecord] = []
    /// True when the remaining bug charges cannot clear the board any more (see type doc). Updated after
    /// `finishMove`, `undo`, `grantCharges`, `restart` and `start`; false while animating, won or failed.
    @Published private(set) var isDeadEnd = false
    /// Round 3 ("the star is lost silently"): increments on the settled move that puts 3 stars out of reach
    /// (moves + optimal rest > par, bounded solver check, see `Solver.threeStarsReachable`). The UI shows the
    /// gentle toast "The star is slipping - undo?" and pulses the undo button. Not on a dead end (its banner wins).
    @Published private(set) var starSlipCount = 0
    /// False once 3 stars are out of reach (restored by undo / restart). Unknown (node limit) keeps the old value.
    @Published private(set) var threeStarsReachable = true
    /// Move index of the last star slip (nil after undo / restart).
    private(set) var starSlipMove: Int?
    /// RC `star_slip_hint_enabled` (set by the UI before `start()`); false = no live check at all.
    var starCheckEnabled = true

    /// Species that got the album bonus charge (nil if none applied).
    let bonusSpecies: Species?
    /// v2 (docs/09 2.1, 3): pre-level boosters and boss mercy of this launch.
    let preBoosters: PreLevelBoosters
    /// "Anthill": the species that got +1 charge each (show "who got it").
    private(set) var anthillGranted: [Species] = []
    /// Boss mercy (+1 charge after 4 fails in a row): the species that got it.
    private(set) var mercyGranted: Species?
    /// "Net": set on the win in `par + 1` moves that the net turned into 3 stars (then `Economy.consumeNet`).
    private(set) var netTriggered = false
    /// Grime cells of the level at the start ("Save the attempt": cleared %).
    let totalCells: Int
    /// "Almost!" thresholds of the rescue screen (RC rescue_near_cells / rescue_near_pct).
    var rescueNearCells = 5
    var rescueNearPct = 10
    let startDate: Date
    private(set) var continuesUsed = 0
    private(set) var boostersUsed: [String] = []

    private struct Snapshot {
        let board: Board
        let charges: [Species: Int]
        let moves: Int
        let history: [MoveRecord]
        let selected: Species?
    }

    private var undoStack: [Snapshot] = []
    private var paidCrumbs = Set<Pos>()
    private var expectedSolutionSets: [Set<Pos>]?
    private let initialCharges: [Species: Int]
    private let initialFreeUndos: Int
    /// Shared by the dead-end check and the hint (its caches stay valid for the whole level).
    private lazy var solver = Solver(board: Board(level: level), species: level.squad)

    /// Free undos per attempt (spec 5): 3 up to level 60, then 1; daily / event levels (id 0): 1.
    nonisolated static func defaultFreeUndos(levelId: Int) -> Int {
        if levelId <= 0 { return 1 }
        return levelId <= 60 ? 3 : 1
    }

    /// - Parameters:
    ///   - level: the level definition.
    ///   - bonusSpecies: species chosen by the album rule (species level 3+, max level wins, max 1 per level, RC
    ///     `species_bonus_enabled`); gets +1 charge if the level uses it. Pass nil for no bonus.
    ///   - ladybugCharges: ladybug charges available from the start (pre-selected boosters).
    ///   - freeUndos: free undos for this attempt; default `defaultFreeUndos(levelId:)`.
    init(level: LevelDef, bonusSpecies: Species? = nil, ladybugCharges: Int = 0, freeUndos: Int? = nil,
         delegate: GameSessionDelegate? = nil, now: Date = Date(), preBoosters: PreLevelBoosters = .none) {
        self.level = level
        self.delegate = delegate
        self.board = Board(level: level)
        self.totalCells = Board(level: level).grimeLeft
        self.preBoosters = preBoosters
        var ch = level.typedCharges
        ch[.ladybug] = nil
        var applied: Species?
        if let b = bonusSpecies, b != .ladybug, ch[b] != nil {
            ch[b, default: 0] += 1
            applied = b
        }
        if ladybugCharges > 0 { ch[.ladybug] = ladybugCharges }
        // v2 pre-level boosters: Anthill (+1 to each of the 2 most used species) and boss mercy (+1 to the first).
        let ranked = GameSession.speciesByUse(level)
        if preBoosters.anthill, !ranked.isEmpty {
            var given: [Species] = []
            for k in 0..<PreLevelBoosters.anthillCharges {
                let sp = ranked[k % ranked.count]
                ch[sp, default: 0] += 1
                given.append(sp)
            }
            self.anthillGranted = given
        }
        if preBoosters.mercy, let sp = ranked.first {
            ch[sp, default: 0] += 1
            self.mercyGranted = sp
        }
        self.bonusSpecies = applied
        self.charges = ch
        self.initialCharges = ch
        let undos = max(0, freeUndos ?? GameSession.defaultFreeUndos(levelId: level.id))
        self.freeUndosLeft = undos
        self.initialFreeUndos = undos
        self.startDate = now
        self.selectedSpecies = Species.allCases.first(where: { (ch[$0] ?? 0) > 0 })
    }

    /// Call once when the board appears (analytics `level_start`).
    func start() {
        delegate?.gameSessionDidStart(self)
        checkFailed()
        updateDeadEnd()
    }

    // MARK: queries

    /// Squad bar content: level species in `Species.allCases` order, plus ladybug if it has charges.
    var squad: [Species] {
        var s = level.squad
        if (charges[.ladybug] ?? 0) > 0 { s.append(.ladybug) }
        return s
    }

    func chargeCount(_ s: Species) -> Int { charges[s] ?? 0 }

    var par: Int { level.par }
    /// "Net" is armed: on, and no "Save the attempt" used in this attempt (docs/09 2.1).
    var netArmed: Bool { preBoosters.net && continuesUsed == 0 }
    /// `par + 1` while the net is armed (top-bar stars, star-slip check), else `par`.
    var effectivePar: Int { level.par + (netArmed ? 1 : 0) }
    /// Skin being tried on in this attempt (the UI draws it instead of the species' look).
    var tryOnSkinId: String? { preBoosters.tryOnSkinId }
    var cellsLeft: Int { board.grimeLeft }
    /// Cells cleared so far in this attempt (tiers "Yum / Glutton" count cleared cells).
    var clearedCellsTotal: Int { max(0, totalCells - board.grimeLeft) }
    var durationSec: Int { max(0, Int(Date().timeIntervalSince(startDate))) }
    var chargesLeft: Int { charges.filter { $0.key != .ladybug }.values.reduce(0, +) }
    var canUndo: Bool { !undoStack.isEmpty && (phase == .playing || phase == .failed) }

    /// Star thresholds for the top bar: 3 stars up to `par` moves, 2 up to `par + 1`.
    var currentStars: Int { Rules.stars(moves: moves, par: effectivePar) }

    /// Cells the selected species would eat at `pos` (press-and-hold preview); empty = illegal.
    func preview(at pos: Pos) -> [Pos] {
        guard let s = selectedSpecies, chargeCount(s) > 0 else { return [] }
        return Rules.cellsToEat(board: board, species: s, at: pos)
    }

    /// Bee / scarab only: a neighbour of `pos` where the selected bug would eat more (`Rules.betterTap`).
    /// The UI marks it during the preview; the move itself always uses the cell the player released on.
    func betterTap(at pos: Pos) -> Pos? {
        guard let s = selectedSpecies, chargeCount(s) > 0 else { return nil }
        return Rules.betterTap(board: board, species: s, at: pos)
    }

    // MARK: actions

    /// Selects a species; ignored (returns false) when it has no charges.
    @discardableResult
    func select(_ species: Species) -> Bool {
        guard chargeCount(species) > 0 else { return false }
        selectedSpecies = species
        return true
    }

    /// Plays the selected species at `pos`. Returns nil (no state change) for an illegal tap:
    /// wrong phase, no species/charge, clean/frame cell, ant/longhorn on varnish. The UI shakes then.
    @discardableResult
    func play(at pos: Pos) -> MoveOutcome? {
        guard phase == .playing, let sp = selectedSpecies, chargeCount(sp) > 0 else { return nil }
        let cells = Rules.cellsToEat(board: board, species: sp, at: pos)
        guard !cells.isEmpty else { return nil }

        let group = Set(Rules.group(board: board, containing: pos))
        undoStack.append(Snapshot(board: board, charges: charges, moves: moves, history: history, selected: selectedSpecies))
        boardBeforeMove = board

        var b = board
        let outcome = Rules.apply(board: &b, cells: cells)
        board = b
        charges[sp, default: 0] -= 1
        if sp == .ladybug { boostersUsed.append("ladybug") }
        moves += 1
        for s in outcome.freedSleepers {
            charges[s, default: 0] += 1
            delegate?.gameSession(self, didFreeSleeper: s)
        }
        let newCrumbs = outcome.cleared.filter { board[$0].special == .crumb && !paidCrumbs.contains($0) }
        if !newCrumbs.isEmpty {
            newCrumbs.forEach { paidCrumbs.insert($0) }
            let coins = newCrumbs.count * GameSession.coinsPerCrumb
            coinsCollected += coins
            delegate?.gameSession(self, didCollectCoins: coins)
        }
        let record = MoveRecord(index: moves, species: sp, pos: pos, cellsEaten: outcome.eaten.count,
                                wasted: Set(cells) != group)
        history.append(record)
        lastOutcome = outcome
        if chargeCount(sp) <= 0 {
            selectedSpecies = squad.first(where: { chargeCount($0) > 0 && $0 != .ladybug })
                ?? squad.first(where: { chargeCount($0) > 0 })
        }
        phase = .animating
        isDeadEnd = false
        delegate?.gameSession(self, didMove: record)
        return outcome
    }

    /// Ends the animation of the last move and resolves win / fail.
    func finishMove() {
        guard phase == .animating else { return }
        boardBeforeMove = nil
        if board.isClean {
            let armed = netArmed
            let stars = Rules.stars(moves: moves, par: level.par, net: armed)
            netTriggered = armed && moves == level.par + 1
            phase = .won(stars: stars)
            delegate?.gameSession(self, didWin: stars)
            return
        }
        phase = .playing
        checkFailed()
        updateDeadEnd()
        updateStarCheck(fire: true)
    }

    /// Undo the last move (board, charges, moves). Uses the free undo first; otherwise requires `paid: true`
    /// (the UI has already taken the "Back in time" booster). Returns false if nothing was undone.
    @discardableResult
    func undo(paid: Bool = false) -> Bool {
        guard canUndo, let snap = undoStack.last else { return false }
        let free = freeUndosLeft > 0
        guard free || paid else { return false }
        undoStack.removeLast()
        if free { freeUndosLeft -= 1 } else { boostersUsed.append("undo") }
        board = snap.board
        charges = snap.charges
        moves = snap.moves
        history = snap.history
        selectedSpecies = snap.selected
        lastOutcome = nil
        boardBeforeMove = nil
        phase = .playing
        updateDeadEnd()
        updateStarCheck(fire: false)
        delegate?.gameSession(self, didUndo: free)
        return true
    }

    /// Adds charges (continue after fail: `.ladybug`, 3; or a ladybug booster from inventory).
    /// Revives a failed session.
    func grantCharges(_ species: Species, count: Int, isContinue: Bool = false) {
        guard count > 0 else { return }
        charges[species, default: 0] += count
        if isContinue { continuesUsed += 1 }
        delegate?.gameSession(self, didGrantCharges: species, count: count)
        if phase == .failed { phase = .playing }
        if selectedSpecies == nil || chargeCount(selectedSpecies!) == 0 { selectedSpecies = species }
        checkFailed()
        updateDeadEnd()
        updateStarCheck(fire: false)
    }

    /// Next hint move (stored solution if still valid, else the solver, else greedy). Does not change state;
    /// the UI charges the "Magnifier" booster and highlights `pos` + `species`.
    func hint() -> HintMove? {
        guard phase == .playing else { return nil }
        if expectedSolutionSets == nil { expectedSolutionSets = Hint.expectedSets(level: level) }
        return Hint.next(board: board, charges: charges, level: level, expected: expectedSolutionSets, solver: solver)
    }

    /// Update 1.1: the free idle nudge (`Hint.idle`, no solver search). Does not change state.
    func idleHint() -> HintMove? {
        guard phase == .playing, !idleHintShown else { return nil }
        if expectedSolutionSets == nil { expectedSolutionSets = Hint.expectedSets(level: level) }
        let move = Hint.idle(board: board, charges: charges, level: level, expected: expectedSolutionSets ?? [],
                             prefer: selectedSpecies)
        if move != nil { idleHintShown = true }
        return move
    }

    /// Review round 13: the idle nudge is shown at most once per attempt (reset by `restart`).
    private(set) var idleHintShown = false

    /// Restart the level from scratch (bonus charge, pre-selected ladybugs and free undos of this launch are
    /// restored; ladybugs granted during play are lost).
    func restart() {
        idleHintShown = false
        board = Board(level: level)
        charges = initialCharges
        moves = 0
        history = []
        undoStack = []
        lastOutcome = nil
        boardBeforeMove = nil
        freeUndosLeft = initialFreeUndos
        selectedSpecies = Species.allCases.first(where: { (charges[$0] ?? 0) > 0 })
        phase = .playing
        threeStarsReachable = true
        starSlipMove = nil
        checkFailed()
        updateDeadEnd()
    }

    // MARK: v2 boosters (docs/09 section 2)

    /// Species of the level's squad ordered by how often the stored optimal solution uses them (most first);
    /// ties in the order ant, longhorn, bee, caterpillar, scarab ("Anthill", boss mercy).
    nonisolated static func speciesByUse(_ level: LevelDef) -> [Species] {
        var count: [Species: Int] = [:]
        for m in level.solutionMoves where m.species != .ladybug { count[m.species, default: 0] += 1 }
        let squad = level.squad
        let pool = squad.isEmpty ? Array(count.keys) : squad
        return pool.sorted { a, b in
            let ca = count[a] ?? 0, cb = count[b] ?? 0
            return ca != cb ? ca > cb : a.index < b.index
        }
    }

    /// "X-ray magnifier": the next `count` moves of an optimal finish with the charges left (sleepers under grime
    /// counted as freed), solver limit `nodeLimit`. `threeStarsLost` = even the optimal finish misses 3 stars
    /// ("The star is gone: the best way to win is this"). Nil = the solver ran out of nodes or no finish exists:
    /// show the plain magnifier (`hint()`) and do not charge the X-ray.
    func xray(count: Int = 2, nodeLimit: Int = 400_000) -> XRayResult? {
        guard phase == .playing, !board.isClean else { return nil }
        let s = Solver(board: Board(level: level), species: level.squad, nodeLimit: nodeLimit)
        let vec = Solver.chargeVector(charges, extra: Solver.remainingSleepers(board))
        let found: [[Int]]?
        do { found = try s.bestWith(board, charges: vec) } catch { found = nil }
        guard let sol = found, !sol.isEmpty else { return nil }
        let moves = sol.prefix(max(1, count)).compactMap { m -> HintMove? in
            guard m.count == 3, let sp = Species(index: m[0]) else { return nil }
            return HintMove(species: sp, pos: Pos(m[1], m[2]), fromSolution: false)
        }
        guard !moves.isEmpty else { return nil }
        return XRayResult(moves: moves, threeStarsLost: self.moves + sol.count > effectivePar)
    }

    /// Grime cells inside the 3x3 "Vacuum" frame whose top-left corner is `topLeft` (clamped into the board).
    func vacuumCells(topLeft: Pos) -> [Pos] {
        let r0 = max(0, min(topLeft.r, board.height - 3)), c0 = max(0, min(topLeft.c, board.width - 3))
        var out: [Pos] = []
        for r in r0..<min(board.height, r0 + 3) {
            for c in c0..<min(board.width, c0 + 3) where board[Pos(r, c)].grime != nil { out.append(Pos(r, c)) }
        }
        return out
    }

    /// The frame position that clears the most cells (ties: more layers removed, then row-major): initial frame.
    func vacuumBestTopLeft() -> Pos {
        var best = Pos(0, 0), bestKey = (-1, -1)
        for r in 0...max(0, board.height - 3) {
            for c in 0...max(0, board.width - 3) {
                let cells = vacuumCells(topLeft: Pos(r, c))
                let key = (cells.filter { board[$0].layers <= 1 }.count, cells.count)
                if key > bestKey { bestKey = key; best = Pos(r, c) }
            }
        }
        return best
    }

    /// "Vacuum": one layer off every grime cell in the 3x3 frame (any colour; locks, varnish, two-tone cells too).
    /// Mould does not harden. Counts as 1 move. Same flow as `play(at:)` (animate `eaten`, then `finishMove()`).
    @discardableResult
    func useVacuum(topLeft: Pos) -> MoveOutcome? {
        boosterEat(vacuumCells(topLeft: topLeft), booster: "vacuum")
    }

    /// Grime colours on the board, second colours of two-tone cells included (sorted).
    func rainbowColors() -> [Int] {
        var set = Set<Int>()
        for i in 0..<board.cells.count where board.cells[i].grime != nil {
            set.insert(board.cells[i].grime!)
            if let c2 = board.secondColor(i) { set.insert(c2) }
        }
        return set.sorted()
    }

    /// Cells the "Rainbow bug" eats for `color` (two-tone cells match either colour), row-major.
    func rainbowCells(color: Int) -> [Pos] {
        (0..<board.cells.count).filter { i in
            board.cells[i].grime != nil && (board.cells[i].grime == color || board.secondColor(i) == color)
        }.map { board.pos($0) }
    }

    /// "Rainbow bug": one layer off every cell of `color` on the board. Counts as 1 move.
    @discardableResult
    func useRainbow(color: Int) -> MoveOutcome? {
        boosterEat(rainbowCells(color: color), booster: "rainbow")
    }

    private func boosterEat(_ cells: [Pos], booster: String) -> MoveOutcome? {
        guard phase == .playing, !cells.isEmpty else { return nil }
        undoStack.append(Snapshot(board: board, charges: charges, moves: moves, history: history, selected: selectedSpecies))
        boardBeforeMove = board
        var b = board
        let outcome = Rules.removeLayer(board: &b, cells: cells)
        board = b
        moves += 1
        boostersUsed.append(booster)
        for s in outcome.freedSleepers {
            charges[s, default: 0] += 1
            delegate?.gameSession(self, didFreeSleeper: s)
        }
        let newCrumbs = outcome.cleared.filter { board[$0].special == .crumb && !paidCrumbs.contains($0) }
        if !newCrumbs.isEmpty {
            newCrumbs.forEach { paidCrumbs.insert($0) }
            let coins = newCrumbs.count * GameSession.coinsPerCrumb
            coinsCollected += coins
            delegate?.gameSession(self, didCollectCoins: coins)
        }
        let record = MoveRecord(index: moves, species: .ladybug, pos: cells[0], cellsEaten: outcome.eaten.count,
                                wasted: false, booster: booster)
        history.append(record)
        lastOutcome = outcome
        phase = .animating
        isDeadEnd = false
        delegate?.gameSession(self, didMove: record)
        return outcome
    }

    // MARK: v2 "Save the attempt" (docs/09 1.1)

    /// Numbers for the rescue screen: cells left, cleared %, "Almost!" (<= rescueNearCells or <= rescueNearPct %).
    var rescueInfo: RescueInfo {
        let left = board.grimeLeft
        let total = max(1, totalCells)
        let pct = Int((Double(total - left) * 100 / Double(total)).rounded(.down))
        let near = left <= rescueNearCells || left * 100 <= total * rescueNearPct
        return RescueInfo(cellsLeft: left, totalCells: totalCells, pctCleared: max(0, min(100, pct)), near: near)
    }

    /// Best move size of a species right now (cells), 0 if it cannot eat anything.
    func bestMoveSize(_ sp: Species) -> Int { ghostMove(for: sp).count }

    /// Cells of the species' best move right now (most cells; ties row-major), for the ghost preview.
    func ghostMove(for sp: Species) -> [Pos] {
        var best: [Pos] = []
        for i in 0..<board.cells.count where board.cells[i].grime != nil {
            let cells = Rules.cellsToEat(board: board, species: sp, at: board.pos(i))
            if cells.count > best.count { best = cells }
        }
        return best
    }

    /// Squad species by their best move right now (most cells first; ties ant, longhorn, bee, caterpillar,
    /// scarab). Species that cannot eat anything come last.
    func rescueSpeciesOrder() -> [Species] {
        let squad = level.squad.isEmpty ? Species.playable : level.squad
        let size = Dictionary(squad.map { ($0, bestMoveSize($0)) }, uniquingKeysWith: { a, _ in a })
        return squad.sorted { a, b in
            let sa = size[a] ?? 0, sb = size[b] ?? 0
            return sa != sb ? sa > sb : a.index < b.index
        }
    }

    /// What a rescue package gives: charges round-robin over `rescueSpeciesOrder()`, then the ladybugs.
    func rescuePreview(_ p: RescuePackage) -> [(species: Species, count: Int)] {
        let order = rescueSpeciesOrder()
        var count: [Species: Int] = [:]
        var seq: [Species] = []
        if !order.isEmpty {
            let useful = order.filter { bestMoveSize($0) > 0 }
            let pool = useful.isEmpty ? order : useful
            for k in 0..<max(0, p.charges) {
                let sp = pool[k % pool.count]
                if count[sp] == nil { seq.append(sp) }
                count[sp, default: 0] += 1
            }
        }
        var out = seq.map { (species: $0, count: count[$0] ?? 0) }
        if p.ladybugs > 0 { out.append((species: .ladybug, count: p.ladybugs)) }
        return out
    }

    /// Applies "Save the attempt": the package's charges (see `rescuePreview`), revives a failed session.
    /// Counts a continue (the Net no longer applies). Returns what was granted.
    @discardableResult
    func applyRescue(_ p: RescuePackage) -> [(species: Species, count: Int)] {
        let grant = rescuePreview(p)
        guard !grant.isEmpty else { return [] }
        continuesUsed += 1
        for g in grant where g.count > 0 {
            charges[g.species, default: 0] += g.count
            delegate?.gameSession(self, didGrantCharges: g.species, count: g.count)
        }
        if phase == .failed { phase = .playing }
        if selectedSpecies == nil || chargeCount(selectedSpecies!) == 0 {
            selectedSpecies = grant.first(where: { $0.species != .ladybug })?.species ?? grant.first?.species
        }
        checkFailed()
        updateDeadEnd()
        updateStarCheck(fire: false)
        return grant
    }

    /// Share grid (spec 9): one row of species per move.
    var shareSpeciesSequence: [Species] { history.map(\.species) }

    private func updateDeadEnd() {
        isDeadEnd = phase == .playing && solver.isDeadEnd(board: board, charges: charges)
    }

    /// Live star check after a settled move (`fire`: count a slip when 3 stars were reachable before).
    private func updateStarCheck(fire: Bool) {
        guard starCheckEnabled, phase == .playing else { return }
        let was = threeStarsReachable
        if moves == 0 {
            threeStarsReachable = true
            starSlipMove = nil
            return
        }
        guard let now = solver.threeStarsReachable(board: board, charges: charges, moves: moves, par: effectivePar)
        else { return }   // unknown: keep the old value, no toast
        threeStarsReachable = now
        if now {
            starSlipMove = nil
        } else if fire && was && !isDeadEnd {
            starSlipMove = moves
            starSlipCount += 1
        }
    }

    /// "Where did I lose a move?": replays this attempt (the undo snapshots hold the board and charges before
    /// every move) and finds the first move after which `moves + optimal rest > par`, with the optimal move
    /// instead. Reachability only gets worse along one history, so a binary search needs ~log2(moves) solver
    /// runs (`Solver.reviewNodeLimit` nodes each; an unknown result counts as "still reachable").
    /// Nil when 3 stars were never lost (or the search ran out of nodes everywhere).
    func starLossReview() -> StarLossReview? {
        let steps = history.count
        guard steps > 0, undoStack.count == steps else { return nil }
        let par = effectivePar
        let review = Solver(board: Board(level: level), species: level.squad, nodeLimit: Solver.reviewNodeLimit)
        // State after move k + 1 (k = 0-based index of the move).
        func after(_ k: Int) -> (Board, [Species: Int]) {
            k + 1 < steps ? (undoStack[k + 1].board, undoStack[k + 1].charges) : (board, charges)
        }
        func reachable(after k: Int) -> Bool {
            let (b, ch) = after(k)
            let budget = par - (k + 1)
            if budget < 0 { return false }
            let vec = Solver.chargeVector(ch, extra: Solver.remainingSleepers(b))
            return (try? review.canFinish(b, charges: vec, within: budget)) ?? true
        }
        guard !reachable(after: steps - 1) else { return nil }
        var lo = 0, hi = steps - 1       // the first k with !reachable(after: k) is in lo...hi
        while lo < hi {
            let mid = (lo + hi) / 2
            if reachable(after: mid) { lo = mid + 1 } else { hi = mid }
        }
        let k = lo
        let snap = undoStack[k]
        let before = snap.board
        let played = history[k]
        let playedCells = Rules.cellsToEat(board: before, species: played.species, at: played.pos)
        let budget = par - k
        let vec = Solver.chargeVector(snap.charges, extra: Solver.remainingSleepers(before))
        let sol = (try? review.bestWithin(before, charges: vec, budget: budget))
            ?? (try? review.bestWithin(before, charges: nil, budget: budget))
        var better: HintMove?
        var betterCells: [Pos] = []
        if let m = sol?.first, let sp = Species(index: m[0]) {
            let p = Pos(m[1], m[2])
            better = HintMove(species: sp, pos: p, fromSolution: false)
            betterCells = Rules.cellsToEat(board: before, species: sp, at: p)
        }
        return StarLossReview(moveIndex: k + 1, board: before, played: played, playedCells: playedCells,
                              better: better, betterCells: betterCells, optimalLeft: sol?.count)
    }

    private func checkFailed() {
        guard phase == .playing, !board.isClean else { return }
        if !Rules.hasLegalMove(board: board, charges: charges) {
            phase = .failed
            delegate?.gameSessionDidFail(self)
        }
    }
}
