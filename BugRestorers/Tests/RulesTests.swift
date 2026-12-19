import XCTest
@testable import BugRestorers

final class RulesTests: XCTestCase {

    /// rows: "." clean, "#" frame, digit = grime colour (1 layer).
    private func board(_ rows: [String]) -> Board {
        let h = rows.count, w = rows[0].count
        var cells: [Cell] = []
        for row in rows {
            for ch in row {
                if ch == "#" {
                    cells.append(Cell(grime: nil, layers: 0, special: .frame))
                } else if let d = ch.wholeNumberValue {
                    cells.append(Cell(grime: d, layers: 1))
                } else {
                    cells.append(Cell())
                }
            }
        }
        return Board(width: w, height: h, cells: cells)
    }

    private func P(_ r: Int, _ c: Int) -> Pos { Pos(r, c) }

    func testAntLeftThenRight() {
        let b = board(["00010", "00000"])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ant, at: P(0, 1)), [P(0, 1), P(0, 0), P(0, 2)])
    }

    func testLonghornUpThenDown() {
        let b = board(["0", "0", "0", "1"])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .longhorn, at: P(1, 0)), [P(1, 0), P(0, 0), P(2, 0)])
    }

    func testBeeOrderNE_NW_SE_SW() {
        let b = board(["0...0", ".0.0.", "..0..", ".0.0.", "0...0"])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .bee, at: P(2, 2)),
                       [P(2, 2), P(1, 3), P(0, 4), P(1, 1), P(0, 0), P(3, 3), P(4, 4), P(3, 1), P(4, 0)])
    }

    func testScarabLeftRightUpDown() {
        let b = board([".0.", "000", ".0."])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .scarab, at: P(1, 1)),
                       [P(1, 1), P(1, 0), P(1, 2), P(0, 1), P(2, 1)])
    }

    func testCaterpillarBFSUpRightDownLeft() {
        let b = board([".0.", "000", ".0.", ".00"])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .caterpillar, at: P(1, 1)),
                       [P(1, 1), P(0, 1), P(1, 2), P(2, 1), P(1, 0), P(3, 1), P(3, 2)])
    }

    func testCaterpillarIgnoresDiagonals() {
        let b = board(["0.", ".0"])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .caterpillar, at: P(0, 0)), [P(0, 0)])
    }

    func testRayStopsAtOtherColourAndFrame() {
        let b = board(["0010", "00#0"])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ant, at: P(0, 0)), [P(0, 0), P(0, 1)])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ant, at: P(1, 1)), [P(1, 1), P(1, 0)])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ant, at: P(1, 2)), [])
    }

    func testCleanAndOutOfBounds() {
        let b = board(["0."])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ant, at: P(0, 1)), [])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ladybug, at: P(5, 5)), [])
    }

    func testVarnish() {
        var b = board(["000", "000"])
        b[P(0, 1)].special = .varnish
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ant, at: P(0, 1)), [])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ant, at: P(0, 0)), [P(0, 0)])   // ray stops before varnish
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .longhorn, at: P(1, 1)), [P(1, 1)])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .scarab, at: P(0, 1)), [P(0, 1), P(0, 0), P(0, 2), P(1, 1)])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ladybug, at: P(0, 1)), [P(0, 1)])
    }

    func testLadybugOneCellAnyColour() {
        let b = board(["012"])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ladybug, at: P(0, 1)), [P(0, 1)])
    }

    func testApplyLayersSleeperCrumb() {
        var b = board(["000"])
        b[P(0, 0)].layers = 2
        b[P(0, 1)].special = .sleeper
        b[P(0, 1)].sleeperSpecies = .bee
        b[P(0, 2)].special = .crumb
        let cells = Rules.cellsToEat(board: b, species: .ant, at: P(0, 1))
        let out = Rules.apply(board: &b, cells: cells)
        XCTAssertEqual(out.eaten, [P(0, 1), P(0, 0), P(0, 2)])
        XCTAssertEqual(out.cleared, [P(0, 1), P(0, 2)])
        XCTAssertEqual(out.freedSleepers, [.bee])
        XCTAssertEqual(out.crumbs, 1)
        XCTAssertEqual(b[P(0, 0)].layers, 1)
        XCTAssertEqual(b[P(0, 0)].grime, 0)
        XCTAssertEqual(b.grimeLeft, 1)
        // the 2-layer cell keeps its colour: same move again finishes it
        let again = Rules.apply(board: &b, cells: Rules.cellsToEat(board: b, species: .ant, at: P(0, 0)))
        XCTAssertEqual(again.cleared, [P(0, 0)])
        XCTAssertTrue(b.isClean)
    }

    func testGroupsAre8Connected() {
        let b = board(["0.1", ".01", "..."])
        let g = Rules.groups(board: b)
        XCTAssertEqual(g.count, 2)
        XCTAssertTrue(g.contains([P(0, 0), P(1, 1)]))
    }

    func testStars() {
        XCTAssertEqual(Rules.stars(moves: 10, par: 10), 3)
        XCTAssertEqual(Rules.stars(moves: 11, par: 10), 2)
        XCTAssertEqual(Rules.stars(moves: 12, par: 10), 1)
    }

    func testSpecialParsing() {
        XCTAssertTrue(Cell.parseSpecial("sleeper:caterpillar") == (.sleeper, .caterpillar))
        XCTAssertTrue(Cell.parseSpecial("frame") == (.frame, nil))
        XCTAssertTrue(Cell.parseSpecial("garbage") == (.none, nil))
    }

    // MARK: GameSession

    private func tinyLevel(id: Int = 20, charges: [String: Int] = ["ant": 1, "longhorn": 1]) -> LevelDef {
        // row 0: ant segment of colour 0 (cols 0-2); column 3: longhorn segment of colour 1 (rows 0-1), crumb at (1,3)
        let grime = [0, 0, 0, 1,
                     -1, -1, -1, 1]
        let layers = grime.map { $0 >= 0 ? 1 : 0 }
        var special = [String](repeating: "none", count: 8)
        special[7] = "crumb"
        return LevelDef(id: id, paintingId: "mona_lisa", fragment: 0, width: 4, height: 2, grime: grime, layers: layers,
                        special: special, charges: charges, par: 2, solution: [[0, 0, 1], [1, 0, 3]],
                        difficulty: 0, newMechanic: nil)
    }

    @MainActor
    func testSessionWinWithThreeStarsAndCoins() {
        let s = GameSession(level: tinyLevel())
        s.start()
        XCTAssertEqual(s.selectedSpecies, .ant)
        XCTAssertNotNil(s.play(at: Pos(0, 1)))
        XCTAssertEqual(s.phase, .animating)
        s.finishMove()
        XCTAssertEqual(s.phase, .playing)
        XCTAssertEqual(s.selectedSpecies, .longhorn)   // ant ran out
        XCTAssertNil(s.play(at: Pos(1, 0)))            // clean cell: no move
        XCTAssertNotNil(s.play(at: Pos(1, 3)))
        s.finishMove()
        XCTAssertEqual(s.phase, .won(stars: 3))
        XCTAssertEqual(s.coinsCollected, GameSession.coinsPerCrumb)
    }

    @MainActor
    func testSessionFailUndoAndContinue() {
        let s = GameSession(level: tinyLevel(id: 70, charges: ["ant": 1, "longhorn": 1]))
        s.start()
        XCTAssertFalse(s.isDeadEnd)
        s.select(.longhorn)
        s.play(at: Pos(0, 0))           // wastes the longhorn on the ant row (eats 1 cell)
        s.finishMove()
        XCTAssertTrue(s.isDeadEnd)      // the colour-1 column needs the longhorn: flagged at once
        XCTAssertEqual(s.phase, .playing)
        s.play(at: Pos(0, 1))           // ant eats the rest of the row
        s.finishMove()
        XCTAssertEqual(s.phase, .failed)
        XCTAssertFalse(s.isDeadEnd)     // the fail screen takes over
        XCTAssertTrue(s.undo())         // level 70 > 60: one free undo
        XCTAssertEqual(s.phase, .playing)
        XCTAssertEqual(s.moves, 1)
        XCTAssertFalse(s.undo())        // no free undo left, not paid
        s.play(at: Pos(0, 1))
        s.finishMove()
        XCTAssertEqual(s.phase, .failed)
        s.grantCharges(.ladybug, count: 3, isContinue: true)
        XCTAssertEqual(s.phase, .playing)
        s.select(.ladybug)
        s.play(at: Pos(0, 3)); s.finishMove()
        s.play(at: Pos(1, 3)); s.finishMove()
        XCTAssertEqual(s.phase, .won(stars: 1))      // 4 moves, par 2
    }

    /// Round 3: the live star check fires once on the move that costs the 3rd star (not a dead end), undo
    /// restores it, and the win-screen review finds that move and the optimal one instead.
    @MainActor
    func testStarSlipAndWhereLostReview() {
        let s = GameSession(level: tinyLevel(id: 70, charges: ["ant": 3, "longhorn": 1]))
        s.start()
        XCTAssertTrue(s.threeStarsReachable)
        s.select(.ant)
        s.play(at: Pos(0, 3))            // the ant on the colour-1 column eats 1 cell: 3 moves needed now
        s.finishMove()
        XCTAssertFalse(s.isDeadEnd)
        XCTAssertFalse(s.threeStarsReachable)
        XCTAssertEqual(s.starSlipCount, 1)
        XCTAssertTrue(s.undo())
        XCTAssertTrue(s.threeStarsReachable, "undo restores the third star")
        XCTAssertEqual(s.starSlipCount, 1, "undo never fires the toast")
        s.play(at: Pos(0, 3)); s.finishMove()
        XCTAssertEqual(s.starSlipCount, 2)
        s.play(at: Pos(0, 1)); s.finishMove()          // ant: the whole colour-0 row
        XCTAssertEqual(s.starSlipCount, 2, "already out of reach: no second toast")
        s.select(.longhorn)
        s.play(at: Pos(1, 3)); s.finishMove()
        XCTAssertEqual(s.phase, .won(stars: 2))
        guard let r = s.starLossReview() else { return XCTFail("review expected") }
        XCTAssertEqual(r.moveIndex, 1)
        XCTAssertEqual(r.played.pos, Pos(0, 3))
        XCTAssertEqual(r.playedCells, [Pos(0, 3)])
        XCTAssertEqual(r.board, Board(level: s.level))
        XCTAssertNotNil(r.better)
        XCTAssertEqual(r.optimalLeft, 2)
        XCTAssertGreaterThan(r.betterCells.count, 1, "the optimal first move eats a whole piece")
    }

    @MainActor
    func testNoReviewWithThreeStars() {
        let s = GameSession(level: tinyLevel())
        s.start()
        s.play(at: Pos(0, 1)); s.finishMove()
        s.play(at: Pos(1, 3)); s.finishMove()
        XCTAssertEqual(s.phase, .won(stars: 3))
        XCTAssertEqual(s.starSlipCount, 0)
        XCTAssertNil(s.starLossReview())
    }

    func testSolverCanFinishWithinBudget() throws {
        let b = board(["0001", "...1"])
        let solver = Solver(board: b, species: [.ant, .longhorn])
        XCTAssertTrue(try solver.canFinish(b, charges: [1, 1, 0, 0, 0], within: 2))
        XCTAssertFalse(try solver.canFinish(b, charges: [1, 1, 0, 0, 0], within: 1))
        XCTAssertFalse(try solver.canFinish(b, charges: [2, 0, 0, 0, 0], within: 2), "the column needs the longhorn")
        XCTAssertEqual(try solver.bestWithin(b, charges: nil, budget: 2)?.count, 2)
        XCTAssertNil(try solver.bestWithin(b, charges: nil, budget: 1))
    }

    @MainActor
    func testDeadEndUndoClearsFlag() {
        let s = GameSession(level: tinyLevel(id: 20))
        XCTAssertEqual(s.freeUndosLeft, 3)                 // levels 1-60: 3 free undos
        s.start()
        s.select(.longhorn)
        s.play(at: Pos(0, 0))
        XCTAssertFalse(s.isDeadEnd)                        // not checked while animating
        s.finishMove()
        XCTAssertTrue(s.isDeadEnd)
        XCTAssertTrue(s.undo())
        XCTAssertFalse(s.isDeadEnd)
        XCTAssertEqual(s.freeUndosLeft, 2)
    }

    func testFreeUndosPerLevel() {
        XCTAssertEqual(GameSession.defaultFreeUndos(levelId: 1), 3)
        XCTAssertEqual(GameSession.defaultFreeUndos(levelId: 60), 3)
        XCTAssertEqual(GameSession.defaultFreeUndos(levelId: 61), 1)
        XCTAssertEqual(GameSession.defaultFreeUndos(levelId: 0), 1)   // daily / event
    }

    func testBetterTapForBee() {
        let b = board(["0...0", ".0.0.", "..0..", ".0.0.", "0...0"])
        XCTAssertEqual(Rules.betterTap(board: b, species: .bee, at: P(1, 1)), P(2, 2))
        XCTAssertNil(Rules.betterTap(board: b, species: .bee, at: P(2, 2)))
        XCTAssertNil(Rules.betterTap(board: b, species: .ant, at: P(1, 1)))
    }

    /// Order matters: a row and a column of one colour touching in a T.
    /// Ant first (row), then longhorn (rest of the column) = 2 moves; longhorn first splits the row = 3.
    /// Same values as the Python solver (tools/gen_levels.py).
    func testSolverOrderMatters() throws {
        let b = board(["000..", ".0...", ".0..."])
        let solver = Solver(board: b, species: [.ant, .longhorn])
        let best = try XCTUnwrap(try solver.bestUnlimited(b))
        XCTAssertEqual(best.par, 2)
        XCTAssertEqual(best.usage, [1, 1, 0, 0, 0])
        XCTAssertEqual(best.solution, [[0, 0, 0], [1, 1, 1]])
        XCTAssertTrue(try solver.feasible(b, charges: [1, 1, 0, 0, 0]))
        var after = b
        Rules.apply(board: &after, cells: Rules.cellsToEat(board: after, species: .longhorn, at: P(1, 1)))
        XCTAssertTrue(solver.isDeadEnd(board: after, charges: [.ant: 1]))
        XCTAssertFalse(solver.isDeadEnd(board: after, charges: [.ant: 2]))
    }

    @MainActor
    func testBonusChargeAndHint() {
        let s = GameSession(level: tinyLevel(), bonusSpecies: .longhorn)
        XCTAssertEqual(s.chargeCount(.longhorn), 2)
        XCTAssertEqual(s.bonusSpecies, .longhorn)
        let none = GameSession(level: tinyLevel(), bonusSpecies: .scarab)   // not in level: ignored
        XCTAssertNil(none.bonusSpecies)
        let h = s.hint()
        XCTAssertEqual(h, HintMove(species: .ant, pos: Pos(0, 1), fromSolution: true))
    }

    /// Update 1.1 idle nudge: the stored solution move without a solver search; never the ladybug; nil when clean.
    @MainActor
    func testIdleHint() {
        let s = GameSession(level: tinyLevel(), bonusSpecies: .longhorn)
        let h = s.idleHint()
        XCTAssertEqual(h, HintMove(species: .ant, pos: Pos(0, 1), fromSolution: true))
        XCTAssertTrue(s.idleHintShown)
        XCTAssertNil(s.idleHint(), "review round 13: at most one idle nudge per attempt")
        s.restart()
        XCTAssertFalse(s.idleHintShown, "a new attempt may nudge again")
        s.selectedSpecies = .longhorn   // the selected bug's solution move first
        XCTAssertEqual(s.idleHint(), HintMove(species: .longhorn, pos: Pos(0, 3), fromSolution: true))
        let level = tinyLevel()
        let onlyLadybug = Hint.idle(board: Board(level: level), charges: [.ladybug: 3], level: level,
                                    expected: Hint.expectedSets(level: level), prefer: .ladybug)
        XCTAssertNil(onlyLadybug)
        XCTAssertEqual(RewardFlight.spriteCount(5), 3)
        XCTAssertEqual(RewardFlight.spriteCount(5_000), 10)
    }

    // MARK: - Mechanics of levels 201+ (spec 02 section 4.1)
    // Expected values come from the Python reference (tools/gen_levels.py: `_cells_to_eat_mech`, `mold_hardens`,
    // `Solver` with `SolverMech`).

    private func mechBoard(_ rows: [String], _ edit: (inout Mechanics) -> Void) -> Board {
        var b = board(rows)
        var m = Mechanics(count: b.width * b.height)
        edit(&m)
        b.mech = m
        return b
    }

    func testLockAndKey() throws {
        // row 0: key at (0,0), lock at (0,2)
        var b = mechBoard(["0000"]) { $0.lockKey[2] = 0 }
        XCTAssertTrue(b.isLocked(2))
        XCTAssertTrue(b.isKey(0))
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ant, at: P(0, 1)), [P(0, 1), P(0, 0)])   // stops before the lock
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ant, at: P(0, 2)), [])                  // locked: no tap
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .caterpillar, at: P(0, 1)), [P(0, 1), P(0, 0)])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ladybug, at: P(0, 2)), [P(0, 2)])       // the booster eats anything
        let best = try XCTUnwrap(try Solver(board: b, species: [.ant]).bestUnlimited(b))
        XCTAssertEqual(best.par, 2)
        XCTAssertEqual(best.solution, [[0, 0, 0], [0, 0, 2]])
        let out = Rules.apply(board: &b, cells: Rules.cellsToEat(board: b, species: .ant, at: P(0, 0)))
        XCTAssertEqual(out.unlocked, [P(0, 2)])
        XCTAssertFalse(b.isLocked(2))
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ant, at: P(0, 2)), [P(0, 2), P(0, 3)])
    }

    func testResin() throws {
        let b = mechBoard(["00000", "00..."]) { $0.resin[2] = true; $0.resin[6] = true }
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ant, at: P(0, 0)), [P(0, 0), P(0, 1), P(0, 2)])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ant, at: P(0, 2)), [P(0, 2), P(0, 1), P(0, 0), P(0, 3), P(0, 4)])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .caterpillar, at: P(0, 0)),
                       [P(0, 0), P(0, 1), P(1, 0), P(0, 2), P(1, 1)])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .caterpillar, at: P(0, 2)),
                       [P(0, 2), P(0, 3), P(0, 1), P(0, 4), P(1, 1), P(0, 0), P(1, 0)])
        let best = try XCTUnwrap(try Solver(board: b, species: [.ant, .caterpillar]).bestUnlimited(b))
        XCTAssertEqual(best.par, 1)
        XCTAssertEqual(best.solution, [[3, 0, 2]])
    }

    func testArrowTurnsRays() throws {
        let b = mechBoard(["000", "..0", "..0"]) { $0.arrow[2] = 2 }   // (0,2) points down
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ant, at: P(0, 0)), [P(0, 0), P(0, 1), P(0, 2), P(1, 2), P(2, 2)])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .longhorn, at: P(2, 2)), [P(2, 2), P(1, 2), P(0, 2)])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ant, at: P(0, 2)), [P(0, 2), P(0, 1), P(0, 0)])  // tap: no turn
        let best = try XCTUnwrap(try Solver(board: b, species: [.ant, .longhorn]).bestUnlimited(b))
        XCTAssertEqual(best.par, 1)
        XCTAssertEqual(best.solution, [[0, 0, 0]])
    }

    func testMoldHardens() throws {
        let b = mechBoard(["000", "0.."]) { for i in 0...2 { $0.mold[i] = true } }
        var after = b
        let out = Rules.apply(board: &after, cells: Rules.cellsToEat(board: after, species: .longhorn, at: P(0, 0)))
        XCTAssertEqual(out.hardened, [P(0, 1), P(0, 2)])
        XCTAssertEqual(after.cells.map(\.layers), [0, 2, 2, 0, 0, 0])
        XCTAssertEqual(Rules.moldHardens(board: b, cells: Rules.cellsToEat(board: b, species: .ant, at: P(0, 1))), [])
        let best = try XCTUnwrap(try Solver(board: b, species: [.ant, .longhorn]).bestUnlimited(b))
        XCTAssertEqual(best.par, 2)
        XCTAssertEqual(best.solution, [[0, 0, 0], [0, 1, 0]])
    }

    func testTwoToneCell() throws {
        let b = mechBoard(["001", "..1"]) { $0.grime2[1] = 1 }       // (0,1): colour 0 + colour 1
        XCTAssertEqual(b.secondColor(1), 1)
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ant, at: P(0, 0)), [P(0, 0), P(0, 1)])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ant, at: P(0, 2)), [P(0, 2), P(0, 1)])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ant, at: P(0, 1)), [])                   // cannot be tapped
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ladybug, at: P(0, 1)), [P(0, 1)])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .caterpillar, at: P(1, 2)), [P(1, 2), P(0, 2), P(0, 1)])
        let solver = Solver(board: b, species: [.ant, .longhorn])
        XCTAssertEqual(solver.parts(of: b).count, 1)                  // one part: the two colours share the cell
        let best = try XCTUnwrap(try solver.bestUnlimited(b))
        XCTAssertEqual(best.par, 2)
        XCTAssertEqual(best.solution, [[0, 0, 0], [1, 0, 2]])
    }

    func testTunnel() throws {
        let b = mechBoard(["00.", "...", ".00"]) { $0.tunnel[2] = 6; $0.tunnel[6] = 2 }
        XCTAssertEqual(b.tunnelPartner(2), 6)
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ant, at: P(0, 0)), [P(0, 0), P(0, 1), P(2, 1), P(2, 2)])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .ant, at: P(2, 2)), [P(2, 2), P(2, 1), P(0, 1), P(0, 0)])
        XCTAssertEqual(Rules.cellsToEat(board: b, species: .caterpillar, at: P(0, 0)), [P(0, 0), P(0, 1)])  // no tunnels
        let solver = Solver(board: b, species: [.ant, .caterpillar])
        XCTAssertEqual(solver.parts(of: b).count, 1)
        let best = try XCTUnwrap(try solver.bestUnlimited(b))
        XCTAssertEqual(best.par, 1)
        XCTAssertEqual(best.solution, [[0, 0, 0]])
    }

    func testOldLevelsHaveNoMechanics() {
        let lv = tinyLevel()
        XCTAssertNil(Board(level: lv).mech)
        XCTAssertNil(lv.locks)
    }
}
