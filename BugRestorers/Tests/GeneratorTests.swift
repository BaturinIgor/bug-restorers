import XCTest
@testable import BugRestorers

/// Python/Swift parity. Golden values come from `python3 -I tools/gen_levels.py --golden`
/// (tools/gen_levels.py is the reference). If a test fails, the Swift port diverged from Python.
final class GeneratorTests: XCTestCase {

    func testSplitMix64KnownValues() {
        var rng = SplitMix64(seed: 42)
        XCTAssertEqual(rng.next(), 13679457532755275413)
        XCTAssertEqual(rng.next(), 2949826092126892291)
        XCTAssertEqual(rng.next(), 5139283748462763858)
        var r2 = SplitMix64(state: 42)
        XCTAssertEqual(r2.int(10), 3)  // 13679457532755275413 % 10
    }

    func testDeterministic() {
        let p = Generator.params(forLevel: 77)
        XCTAssertEqual(Generator.generate(params: p, seed: 99), Generator.generate(params: p, seed: 99))
    }

    func testParamsSawTooth() {
        XCTAssertEqual(Generator.params(forLevel: 5).difficulty, 0)    // no "hard" badge before 15
        XCTAssertEqual(Generator.params(forLevel: 15).difficulty, 1)
        XCTAssertEqual(Generator.params(forLevel: 20).difficulty, 2)
        XCTAssertEqual(Generator.params(forLevel: 20).slack, 1)        // very hard: slack 1, never 0
        XCTAssertEqual(Generator.params(forLevel: 21).slack, 4)        // band 3, +1 after a hard level
        XCTAssertEqual(Generator.params(forLevel: 45).slack, 1)        // hard: band 2 - 1
        XCTAssertEqual(Generator.params(forLevel: 150).slack, 1)       // hard in band 1: stays 1
        XCTAssertEqual(Generator.params(forLevel: 7).width, 6)
        XCTAssertEqual(Generator.params(forLevel: 7).touchPct, 0)
        XCTAssertEqual(Generator.params(forLevel: 8).touchPct, 10)
        XCTAssertEqual(Generator.params(forLevel: 65).touchPct, 40)
        XCTAssertFalse(Generator.params(forLevel: 3).combo)             // tutorial stays trivial
        XCTAssertTrue(Generator.params(forLevel: 4).combo)
        XCTAssertEqual(Generator.params(forLevel: 4).guest, .caterpillar)
        XCTAssertEqual(Generator.params(forLevel: 20).guest, .caterpillar)
        XCTAssertNil(Generator.params(forLevel: 21).guest)
        XCTAssertNil(Generator.params(forLevel: 3).guest)
        XCTAssertNil(Generator.dailyParams().guest)
        XCTAssertTrue(Generator.params(forLevel: 21).combo)
        XCTAssertEqual(Generator.params(forLevel: 150).species, [.ant, .longhorn, .bee, .caterpillar, .scarab])
        XCTAssertEqual(Generator.params(forLevel: 107).frameShape, 7)
        XCTAssertEqual(Generator.params(forLevel: 123).frameShape, 2)  // every 3rd level after 120
        XCTAssertEqual(Generator.params(forLevel: 124).frameShape, 0)
    }

    func testFrameShapePillars() {
        XCTAssertEqual(Generator.frameCells(shape: 7, width: 9, height: 9), [29, 33, 38, 42, 47, 51])
        XCTAssertTrue(Generator.frameCells(shape: 0, width: 9, height: 9).isEmpty)
    }

    func testManySeedsSolvable() {
        for id in stride(from: 1, through: 1200, by: 13) {   // bundled 1-1000 and the runtime curve past it
            let p = Generator.params(forLevel: id)
            guard let lv = Generator.generate(params: p, seed: UInt64(id) &* 7919) else { return XCTFail("level \(id) nil") }
            assertSolutionReplays(lv)
        }
    }

    func testDailyLevel() {
        let date = Date(timeIntervalSince1970: 1_796_601_600)  // 2026-12-07 UTC
        XCTAssertEqual(Generator.dailySeed(for: date), 20261207)
        let lv = Generator.dailyLevel(date: date, paintingId: "mona_lisa")
        XCTAssertNotNil(lv)
        XCTAssertEqual(lv?.width, 8)
    }

    func testGolden_level35() {
        // python3 -I tools/gen_levels.py --golden  (seed 12345, params(forLevel: 35)); biggest solution move 11 cells
        guard let lv = Generator.generate(params: Generator.params(forLevel: 35), seed: 12345) else { return XCTFail("nil level") }
        XCTAssertEqual(lv.grime, [4,1,1,2,-1,1,-1,1,4,0,0,2,-1,-1,1,-1,0,0,-1,2,-1,1,-1,1,0,0,0,0,1,1,1,-1,0,-1,0,-1,1,1,-1,-1,-1,0,-1,1,1,1,1,-1,0,-1,0,4,4,1,2,2,-1,-1,4,4,4,4,4,-1])
        XCTAssertEqual(lv.layers, [1,1,1,1,0,1,0,1,1,1,1,1,0,0,1,0,1,1,0,1,0,1,0,1,1,1,1,1,1,1,1,0,1,0,1,0,1,1,0,0,0,1,0,1,1,1,1,0,1,0,1,1,1,1,1,1,0,0,1,1,1,1,1,0])
        XCTAssertEqual(nonNone(lv.special), [:])
        XCTAssertEqual(lv.charges, ["ant": 3, "longhorn": 2, "bee": 2, "caterpillar": 3])
        XCTAssertEqual(lv.par, 9)
        XCTAssertEqual(lv.solution, [[1, 0, 0], [0, 0, 1], [1, 0, 3], [3, 2, 5], [2, 1, 6], [3, 1, 1], [2, 5, 1], [3, 6, 3], [0, 6, 6]])
        assertSolutionReplays(lv)
    }
    func testGolden_daily() {
        // python3 -I tools/gen_levels.py --golden  (seed 20261207, dailyParams()); biggest solution move 10 cells
        guard let lv = Generator.generate(params: Generator.dailyParams(), seed: 20261207) else { return XCTFail("nil level") }
        XCTAssertEqual(lv.grime, [-1,-1,-1,-1,-1,-1,-1,4,-1,0,4,4,4,0,4,-1,5,5,0,5,0,4,-1,-1,5,-1,5,0,4,-1,4,-1,5,5,0,5,0,-1,2,4,5,0,-1,1,-1,0,2,2,0,-1,-1,1,5,5,2,2,5,5,5,1,5,5,2,2])
        XCTAssertEqual(lv.layers, [0,0,0,0,0,0,0,1,0,1,2,2,1,1,1,0,1,1,1,1,1,1,0,0,1,0,1,1,1,0,1,0,1,1,1,1,1,0,1,1,1,1,0,1,0,1,1,2,1,0,0,1,1,1,1,2,1,1,1,1,1,1,1,2])
        XCTAssertEqual(nonNone(lv.special), [59: "sleeper:bee"])
        XCTAssertEqual(lv.charges, ["ant": 3, "longhorn": 3, "bee": 4, "caterpillar": 3])
        XCTAssertEqual(lv.par, 11)
        XCTAssertEqual(lv.solution, [[2, 2, 5], [0, 1, 2], [0, 1, 2], [2, 3, 3], [2, 3, 2], [1, 2, 0], [3, 4, 6], [1, 5, 7], [1, 5, 3], [3, 6, 4], [0, 7, 0]])
        assertSolutionReplays(lv)
    }
    func testGolden_level150() {
        // python3 -I tools/gen_levels.py --golden  (seed 987654321, params(forLevel: 150)); biggest solution move 15 cells
        guard let lv = Generator.generate(params: Generator.params(forLevel: 150), seed: 987654321) else { return XCTFail("nil level") }
        XCTAssertEqual(lv.grime, [-1,-1,2,2,5,5,5,3,-1,-1,-1,2,2,5,5,5,5,5,3,-1,-1,5,5,5,5,5,-1,1,1,1,0,-1,0,5,-1,-1,-1,1,1,5,-1,0,-1,5,0,-1,1,1,1,5,0,-1,0,3,0,-1,0,1,-1,-1,3,-1,3,0,0,-1,0,1,-1,5,-1,3,0,0,0,0,0,5,5,5,-1,-1,3,-1,0,-1,3,5,5,-1,-1,-1,-1,-1,0,-1,3,5,-1,-1])
        XCTAssertEqual(lv.layers, [0,0,1,1,1,1,1,2,0,0,0,2,2,1,1,1,1,1,2,0,0,1,1,1,1,1,0,1,1,1,1,0,1,1,0,0,0,1,1,1,0,1,0,1,2,0,1,1,1,1,1,0,1,1,2,0,1,1,0,0,1,0,1,1,2,0,1,1,0,1,0,1,2,2,2,2,2,1,1,1,0,0,1,0,2,0,1,1,1,0,0,0,0,0,2,0,1,1,0,0])
        XCTAssertEqual(nonNone(lv.special), [0: "frame", 1: "frame", 8: "frame", 9: "frame", 10: "frame", 19: "frame", 45: "frame", 46: "crumb", 55: "frame", 65: "frame", 78: "crumb", 80: "frame", 89: "frame", 90: "frame", 91: "frame", 96: "sleeper:caterpillar", 98: "frame", 99: "frame"])
        XCTAssertEqual(lv.charges, ["ant": 1, "longhorn": 2, "bee": 4, "caterpillar": 6, "scarab": 1])
        XCTAssertEqual(lv.par, 13)
        XCTAssertEqual(lv.solution, [[3, 0, 2], [0, 1, 1], [3, 0, 4], [2, 0, 7], [2, 0, 7], [3, 2, 7], [3, 4, 4], [2, 4, 1], [4, 7, 4], [1, 3, 9], [2, 7, 1], [3, 6, 9], [1, 8, 6]])
        assertSolutionReplays(lv)
    }
    func testGolden_level107Frame() {
        // python3 -I tools/gen_levels.py --golden  (seed 555, params(forLevel: 107)); biggest solution move 21 cells
        guard let lv = Generator.generate(params: Generator.params(forLevel: 107), seed: 555) else { return XCTFail("nil level") }
        XCTAssertEqual(lv.grime, [0,0,0,0,0,0,0,5,5,4,4,0,-1,-1,0,-1,5,5,1,-1,-1,-1,-1,1,-1,5,5,-1,1,-1,1,1,-1,-1,-1,5,2,-1,-1,1,1,1,-1,-1,1,2,1,-1,1,1,-1,-1,1,1,-1,1,-1,-1,1,1,-1,1,1,-1,-1,3,3,-1,1,1,1,1,3,3,3,3,3,3,1,1,1])
        XCTAssertEqual(lv.layers, [1,1,1,1,1,1,1,1,1,1,1,1,0,0,1,0,1,1,1,0,0,0,0,1,0,1,1,0,1,0,1,1,0,0,0,1,2,0,0,1,2,2,0,0,1,2,1,0,1,1,0,0,1,1,0,1,0,0,1,1,0,1,1,0,0,1,1,0,1,1,1,1,1,1,1,1,1,1,1,1,1])
        XCTAssertEqual(nonNone(lv.special), [1: "sleeper:ant", 26: "crumb", 29: "frame", 33: "frame", 38: "frame", 40: "crumb", 42: "frame", 47: "frame", 51: "frame"])
        XCTAssertEqual(lv.charges, ["ant": 3, "longhorn": 4, "bee": 1, "caterpillar": 4])
        XCTAssertEqual(lv.par, 11)
        XCTAssertEqual(lv.solution, [[3, 0, 0], [3, 0, 7], [0, 1, 0], [2, 2, 0], [3, 3, 3], [0, 2, 5], [0, 4, 4], [1, 4, 0], [1, 4, 0], [1, 5, 1], [3, 7, 2]])
        assertSolutionReplays(lv)
    }
    func testGolden_level12Touching() {
        // python3 -I tools/gen_levels.py --golden  (seed 4242, params(forLevel: 12): ant + longhorn + guest caterpillar,
        // the guest makes at most one move); biggest solution move 13 cells
        guard let lv = Generator.generate(params: Generator.params(forLevel: 12), seed: 4242) else { return XCTFail("nil level") }
        XCTAssertEqual(lv.grime, [-1,-1,-1,2,2,2,2,1,-1,1,1,-1,1,-1,1,1,1,-1,-1,1,1,1,1,1,-1,-1,1,1,1,1,1,-1,-1,-1,1,-1,1,2,2,3,-1,-1,0,0,-1,-1,3,-1,-1])
        XCTAssertEqual(lv.layers, [0,0,0,1,1,1,1,1,0,1,1,0,1,0,1,1,1,0,0,1,1,1,1,1,0,0,1,1,1,1,1,0,0,0,1,0,1,1,1,1,0,0,1,1,0,0,1,0,0])
        XCTAssertEqual(nonNone(lv.special), [:])
        XCTAssertEqual(lv.charges, ["ant": 6, "longhorn": 3, "caterpillar": 1])
        XCTAssertEqual(lv.charges["caterpillar"], 1)
        XCTAssertEqual(lv.par, 7)
        XCTAssertEqual(lv.solution, [[0, 0, 3], [3, 1, 0], [1, 1, 5], [1, 2, 6], [0, 5, 2], [1, 5, 4], [0, 6, 0]])
        assertSolutionReplays(lv)
    }

    func testGolden_level211Lock() {
        // python3 -I tools/gen_levels.py --golden  (seed 2011, params_legacy(211), the 500-level build); biggest solution move 14 cells
        guard let lv = Generator.generate(params: Generator.legacyParams(forLevel: 211), seed: 2011) else { return XCTFail("nil level") }
        XCTAssertEqual(lv.grime, [2,2,2,2,2,4,4,-1,-1,3,2,2,-1,1,-1,-1,3,-1,3,-1,-1,2,-1,1,1,1,1,3,-1,-1,1,1,1,1,1,1,3,1,3,4,2,2,-1,1,3,3,3,1,-1,4,2,3,3,1,4,-1,-1,1,3,4,2,-1,-1,1,4,2,2,1,3,-1,-1,-1,-1,-1,4,3,-1,3,3,3,-1,4,4,-1,3,3,3,3,3,-1,-1,4,4,-1,-1,3,3,3,2,2])
        XCTAssertEqual(lv.layers, [1,1,1,1,1,1,1,0,0,1,1,1,0,1,0,0,1,0,1,0,0,1,0,1,1,1,1,1,0,0,1,1,1,1,1,1,1,1,1,1,1,1,0,1,2,2,2,1,0,1,1,1,1,1,1,0,0,1,1,1,1,0,0,1,1,1,1,1,1,0,0,0,0,0,1,2,0,1,1,1,0,1,1,0,2,2,2,2,1,0,0,1,1,0,0,2,1,1,2,2])
        XCTAssertEqual(nonNone(lv.special), [31: "crumb", 32: "crumb", 49: "varnish", 68: "sleeper:ant"])
        XCTAssertEqual(lv.mech?.levelKeys.locks, [[47,30]])
        XCTAssertNil(lv.mech?.levelKeys.resin)
        XCTAssertNil(lv.mech?.levelKeys.arrows)
        XCTAssertNil(lv.mech?.levelKeys.mold)
        XCTAssertNil(lv.mech?.levelKeys.bridges)
        XCTAssertNil(lv.mech?.levelKeys.tunnels)
        XCTAssertEqual(lv.charges, ["ant": 6, "longhorn": 2, "bee": 1, "caterpillar": 5, "scarab": 5])
        XCTAssertEqual(lv.par, 17)
        XCTAssertEqual(lv.solution, [[3, 0, 0], [0, 0, 5], [4, 4, 6], [2, 2, 7], [0, 4, 4], [1, 3, 7], [3, 1, 3], [4, 3, 9], [4, 4, 0], [0, 5, 1], [1, 5, 4], [3, 5, 8], [4, 8, 5], [0, 6, 5], [3, 8, 1], [0, 9, 8], [0, 9, 8]])
        assertSolutionReplays(lv)
    }
    func testGolden_level261Resin() {
        // python3 -I tools/gen_levels.py --golden  (seed 2611, params_legacy(261), the 500-level build); biggest solution move 10 cells
        guard let lv = Generator.generate(params: Generator.legacyParams(forLevel: 261), seed: 2611) else { return XCTFail("nil level") }
        XCTAssertEqual(lv.grime, [-1,-1,5,5,5,5,-1,-1,-1,-1,-1,-1,4,4,5,5,-1,2,-1,-1,-1,4,2,5,5,5,2,-1,2,2,0,-1,0,2,5,2,1,-1,0,0,-1,0,-1,-1,2,2,1,3,-1,3,0,-1,0,2,2,-1,2,-1,3,-1,-1,2,2,0,-1,2,2,3,-1,3,2,2,2,2,-1,4,4,2,2,-1,-1,-1,0,0,0,4,4,2,-1,-1,-1,-1,0,-1,4,4,3,3,-1,-1])
        XCTAssertEqual(lv.layers, [0,0,1,1,1,1,0,0,0,0,0,0,1,1,1,1,0,1,0,0,0,1,1,1,1,1,1,0,1,1,1,0,1,1,1,1,1,0,1,1,0,1,0,0,1,1,1,1,0,1,1,0,1,1,1,0,1,0,1,0,0,2,1,1,0,1,1,1,0,1,2,2,2,2,0,1,2,1,1,0,0,0,1,1,1,1,2,1,0,0,0,0,1,0,1,1,1,1,0,0])
        XCTAssertEqual(nonNone(lv.special), [0: "frame", 1: "frame", 8: "frame", 9: "frame", 10: "frame", 11: "frame", 15: "sleeper:longhorn", 18: "frame", 19: "frame", 22: "crumb", 55: "frame", 80: "frame", 81: "frame", 88: "frame", 89: "frame", 90: "frame", 91: "frame", 98: "frame", 99: "frame"])
        XCTAssertNil(lv.mech?.levelKeys.locks)
        XCTAssertEqual(lv.mech?.levelKeys.resin, [44,66,71,75])
        XCTAssertNil(lv.mech?.levelKeys.arrows)
        XCTAssertNil(lv.mech?.levelKeys.mold)
        XCTAssertNil(lv.mech?.levelKeys.bridges)
        XCTAssertNil(lv.mech?.levelKeys.tunnels)
        XCTAssertEqual(lv.charges, ["ant": 7, "longhorn": 3, "bee": 4, "caterpillar": 3, "scarab": 3])
        XCTAssertEqual(lv.par, 18)
        XCTAssertEqual(lv.solution, [[3, 0, 2], [0, 1, 2], [0, 2, 1], [3, 7, 1], [2, 4, 4], [0, 2, 8], [2, 4, 5], [4, 7, 1], [4, 7, 7], [0, 6, 5], [2, 4, 1], [1, 3, 6], [0, 3, 8], [2, 5, 8], [3, 7, 5], [1, 7, 6], [4, 8, 2], [0, 9, 6]])
        assertSolutionReplays(lv)
    }
    func testGolden_level311Arrow() {
        // python3 -I tools/gen_levels.py --golden  (seed 3111, params_legacy(311), the 500-level build); biggest solution move 24 cells
        guard let lv = Generator.generate(params: Generator.legacyParams(forLevel: 311), seed: 3111) else { return XCTFail("nil level") }
        XCTAssertEqual(lv.grime, [2,1,1,2,-1,-1,2,-1,1,1,2,1,1,2,2,2,2,2,1,1,1,1,1,2,5,5,2,-1,1,-1,2,2,2,2,2,2,-1,-1,-1,0,-1,-1,-1,2,-1,2,-1,1,1,0,4,-1,4,2,2,2,2,2,-1,0,4,4,4,2,-1,2,0,-1,0,-1,4,4,4,4,4,4,5,0,5,-1,5,5,4,-1,0,-1,0,5,0,2,5,5,4,-1,0,0,5,-1,5,2])
        XCTAssertEqual(lv.layers, [1,1,1,1,0,0,1,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,1,0,1,1,1,1,1,1,0,0,0,1,0,0,0,1,0,1,0,1,1,1,1,0,1,1,1,1,1,1,0,2,1,1,1,1,0,1,2,0,2,0,1,1,1,1,1,1,1,2,1,0,1,1,1,0,1,0,2,1,2,1,1,1,1,0,1,2,1,0,1,1])
        XCTAssertEqual(nonNone(lv.special), [49: "crumb", 99: "sleeper:ant"])
        XCTAssertNil(lv.mech?.levelKeys.locks)
        XCTAssertNil(lv.mech?.levelKeys.resin)
        XCTAssertEqual(lv.mech?.levelKeys.arrows, [[11,0],[16,0]])
        XCTAssertNil(lv.mech?.levelKeys.mold)
        XCTAssertNil(lv.mech?.levelKeys.bridges)
        XCTAssertNil(lv.mech?.levelKeys.tunnels)
        XCTAssertEqual(lv.charges, ["ant": 2, "longhorn": 5, "bee": 4, "caterpillar": 5])
        XCTAssertEqual(lv.par, 14)
        XCTAssertEqual(lv.solution, [[1, 0, 0], [3, 0, 1], [3, 0, 3], [3, 0, 8], [0, 2, 4], [2, 7, 7], [2, 7, 7], [1, 3, 9], [1, 8, 4], [0, 4, 7], [3, 5, 0], [2, 8, 7], [3, 8, 0], [1, 8, 9]])
        assertSolutionReplays(lv)
    }
    func testGolden_level361Mold() {
        // python3 -I tools/gen_levels.py --golden  (seed 3611, params_legacy(361), the 500-level build); biggest solution move 11 cells
        guard let lv = Generator.generate(params: Generator.legacyParams(forLevel: 361), seed: 3611) else { return XCTFail("nil level") }
        XCTAssertEqual(lv.grime, [4,-1,0,-1,2,-1,2,-1,1,-1,4,0,0,0,-1,2,1,1,1,1,4,2,0,2,2,1,2,-1,1,2,4,-1,2,2,-1,1,-1,2,1,2,-1,2,-1,2,-1,1,0,0,0,2,2,-1,1,1,1,1,1,1,-1,2,5,5,0,0,0,1,-1,3,3,-1,5,5,-1,4,4,1,-1,-1,1,1,5,5,5,-1,4,4,-1,1,1,1,-1,-1,4,4,-1,4,4,1,1,1])
        XCTAssertEqual(lv.layers, [1,0,1,0,2,0,2,0,1,0,1,1,1,1,0,2,1,1,1,1,1,1,1,1,2,1,2,0,1,1,1,0,1,2,0,1,0,2,1,1,0,1,0,1,0,1,1,1,1,1,1,0,1,1,1,1,1,1,0,1,1,1,1,1,1,1,0,1,1,0,1,1,0,1,1,1,0,0,2,2,1,1,1,0,1,1,0,2,2,2,0,0,1,1,0,1,1,2,2,2])
        XCTAssertEqual(nonNone(lv.special), [0: "crumb", 53: "sleeper:bee"])
        XCTAssertNil(lv.mech?.levelKeys.locks)
        XCTAssertNil(lv.mech?.levelKeys.resin)
        XCTAssertNil(lv.mech?.levelKeys.arrows)
        XCTAssertEqual(lv.mech?.levelKeys.mold, [60,61,70,71,80,81,82])
        XCTAssertNil(lv.mech?.levelKeys.bridges)
        XCTAssertNil(lv.mech?.levelKeys.tunnels)
        XCTAssertEqual(lv.charges, ["ant": 5, "longhorn": 3, "bee": 3, "caterpillar": 4, "scarab": 3])
        XCTAssertEqual(lv.par, 16)
        XCTAssertEqual(lv.solution, [[1, 0, 0], [4, 1, 2], [2, 1, 5], [2, 1, 5], [2, 3, 2], [4, 5, 5], [4, 1, 8], [1, 2, 9], [0, 4, 6], [3, 6, 0], [0, 6, 2], [0, 6, 7], [3, 7, 3], [0, 9, 2], [3, 7, 8], [3, 7, 8]])
        assertSolutionReplays(lv)
    }
    func testGolden_level411Bridge() {
        // python3 -I tools/gen_levels.py --golden  (seed 4111, params_legacy(411), the 500-level build); biggest solution move 11 cells
        guard let lv = Generator.generate(params: Generator.legacyParams(forLevel: 411), seed: 4111) else { return XCTFail("nil level") }
        XCTAssertEqual(lv.grime, [-1,-1,3,-1,5,5,5,5,-1,-1,-1,-1,3,5,4,4,4,4,-1,-1,-1,-1,5,1,-1,0,2,1,2,-1,-1,5,-1,5,1,0,1,2,1,1,5,-1,4,-1,5,1,2,-1,2,-1,4,4,4,4,1,-1,1,0,0,2,0,-1,4,1,3,3,3,1,-1,-1,0,-1,1,5,4,4,0,-1,1,4,-1,-1,-1,5,0,0,0,0,-1,-1,-1,-1,-1,5,-1,-1,0,4,-1,-1])
        XCTAssertEqual(lv.layers, [0,0,1,0,1,1,1,1,0,0,0,0,1,1,1,1,1,1,0,0,0,0,1,1,0,2,1,1,1,0,0,1,0,1,1,2,1,1,1,1,1,0,1,0,1,1,1,0,1,0,1,1,1,1,1,0,1,1,1,1,1,0,1,1,1,1,1,1,0,0,1,0,1,2,2,2,1,0,1,1,0,0,0,2,1,1,1,1,0,0,0,0,0,2,0,0,1,1,0,0])
        XCTAssertEqual(nonNone(lv.special), [0: "frame", 1: "frame", 8: "frame", 9: "frame", 10: "frame", 11: "frame", 18: "frame", 19: "frame", 55: "frame", 64: "sleeper:caterpillar", 80: "frame", 81: "frame", 83: "varnish", 86: "crumb", 88: "frame", 89: "frame", 90: "frame", 91: "frame", 98: "frame", 99: "frame"])
        XCTAssertNil(lv.mech?.levelKeys.locks)
        XCTAssertNil(lv.mech?.levelKeys.resin)
        XCTAssertNil(lv.mech?.levelKeys.arrows)
        XCTAssertNil(lv.mech?.levelKeys.mold)
        XCTAssertEqual(lv.mech?.levelKeys.bridges, [[14,5],[50,5],[76,3]])
        XCTAssertNil(lv.mech?.levelKeys.tunnels)
        XCTAssertEqual(lv.charges, ["ant": 9, "longhorn": 4, "bee": 4, "scarab": 5])
        XCTAssertEqual(lv.par, 20)
        XCTAssertEqual(lv.solution, [[1, 0, 2], [2, 2, 2], [0, 1, 5], [0, 0, 5], [4, 5, 2], [2, 4, 5], [0, 3, 8], [1, 2, 5], [1, 2, 5], [2, 3, 7], [0, 5, 7], [1, 6, 0], [4, 8, 6], [0, 6, 4], [4, 7, 3], [4, 7, 3], [0, 7, 4], [0, 7, 4], [0, 7, 9], [0, 9, 7]])
        assertSolutionReplays(lv)
    }
    func testGolden_level461Tunnel() {
        // python3 -I tools/gen_levels.py --golden  (seed 4611, params_legacy(461), the 500-level build); biggest solution move 11 cells
        guard let lv = Generator.generate(params: Generator.legacyParams(forLevel: 461), seed: 4611) else { return XCTFail("nil level") }
        XCTAssertEqual(lv.grime, [5,-1,5,2,2,5,5,5,5,5,-1,5,-1,5,5,5,5,5,5,-1,5,-1,5,0,-1,0,0,1,1,1,-1,0,5,5,0,0,5,5,5,5,3,-1,0,0,0,0,-1,0,-1,-1,3,-1,2,0,2,3,3,0,-1,2,3,-1,0,2,0,-1,0,0,0,2,-1,0,2,-1,2,0,-1,0,2,2,4,2,2,2,2,-1,0,0,2,-1,4,-1,2,2,-1,2,2,2,2,2])
        XCTAssertEqual(lv.layers, [1,0,1,1,1,1,1,1,1,1,0,1,0,1,1,1,1,1,1,0,1,0,1,1,0,1,1,1,1,1,0,1,1,1,1,1,1,1,1,1,1,0,1,1,1,1,0,1,0,0,1,0,1,1,1,2,2,1,0,2,1,0,1,1,1,0,1,1,1,2,0,1,1,0,1,1,0,1,2,2,1,1,1,1,1,0,1,1,2,0,1,0,1,1,0,1,1,1,1,1])
        XCTAssertEqual(nonNone(lv.special), [15: "sleeper:caterpillar", 45: "crumb", 50: "varnish", 53: "crumb"])
        XCTAssertNil(lv.mech?.levelKeys.locks)
        XCTAssertNil(lv.mech?.levelKeys.resin)
        XCTAssertNil(lv.mech?.levelKeys.arrows)
        XCTAssertNil(lv.mech?.levelKeys.mold)
        XCTAssertNil(lv.mech?.levelKeys.bridges)
        XCTAssertEqual(lv.mech?.levelKeys.tunnels, [[10,49]])
        XCTAssertEqual(lv.charges, ["ant": 6, "longhorn": 3, "bee": 4, "caterpillar": 4, "scarab": 2])
        XCTAssertEqual(lv.par, 17)
        XCTAssertEqual(lv.solution, [[3, 0, 5], [2, 1, 1], [0, 3, 2], [0, 3, 6], [0, 0, 3], [2, 5, 3], [2, 3, 4], [4, 6, 7], [0, 2, 7], [4, 4, 0], [3, 5, 9], [3, 7, 2], [2, 6, 3], [3, 5, 9], [0, 5, 5], [0, 5, 5], [1, 8, 0]])
        assertSolutionReplays(lv)
    }

    func testGolden_level236Curve() {
        // python3 -I tools/gen_levels.py --golden  (seed 2361, params(forLevel: 236), curve role normal); biggest solution move 11 cells
        guard let lv = Generator.generate(params: Generator.params(forLevel: 236), seed: 2361) else { return XCTFail("nil level") }
        XCTAssertEqual(lv.grime, [5,5,0,0,0,2,2,2,-1,2,5,5,-1,-1,3,1,1,1,2,-1,5,5,-1,3,3,3,3,2,-1,2,5,5,5,-1,3,-1,2,-1,0,2,-1,5,1,-1,1,0,-1,-1,0,2,-1,1,1,1,1,0,4,0,0,0,3,-1,1,-1,-1,0,-1,4,0,4,3,-1,0,0,0,0,0,0,4,-1,4,4,-1,4,4,0,-1,4,-1,4,4,4,4,4,4,0,4,-1,4,4])
        XCTAssertEqual(lv.layers, [1,1,1,1,1,1,1,1,0,1,1,1,0,0,1,1,1,1,1,0,1,1,0,1,1,1,1,1,0,1,1,1,1,0,1,0,1,0,1,1,0,1,1,0,1,1,0,0,1,1,0,1,1,1,1,1,1,1,1,1,2,0,1,0,0,1,0,1,1,1,2,0,1,1,1,1,1,1,1,0,1,1,0,2,2,1,0,1,0,1,1,1,1,2,2,1,1,0,2,2])
        XCTAssertEqual(nonNone(lv.special), [49: "crumb", 89: "sleeper:longhorn"])
        XCTAssertEqual(lv.mech?.levelKeys.locks, [[7,9]])
        XCTAssertNil(lv.mech?.levelKeys.resin)
        XCTAssertNil(lv.mech?.levelKeys.arrows)
        XCTAssertNil(lv.mech?.levelKeys.mold)
        XCTAssertNil(lv.mech?.levelKeys.bridges)
        XCTAssertNil(lv.mech?.levelKeys.tunnels)
        XCTAssertEqual(lv.charges, ["ant": 5, "longhorn": 3, "bee": 3, "caterpillar": 5, "scarab": 4])
        XCTAssertEqual(lv.par, 17)
        XCTAssertEqual(lv.solution, [[3, 0, 0], [0, 0, 2], [0, 0, 5], [2, 1, 8], [1, 3, 9], [4, 2, 4], [0, 1, 5], [4, 7, 5], [4, 5, 8], [3, 4, 2], [2, 7, 8], [0, 9, 8], [0, 9, 8], [1, 6, 0], [1, 6, 0], [3, 8, 0], [3, 8, 3]])
        assertSolutionReplays(lv)
    }
    func testGolden_level511PairLockArrow() {
        // python3 -I tools/gen_levels.py --golden  (seed 5111, params(forLevel: 511), curve role normal); biggest solution move 17 cells
        guard let lv = Generator.generate(params: Generator.params(forLevel: 511), seed: 5111) else { return XCTFail("nil level") }
        XCTAssertEqual(lv.grime, [-1,-1,0,0,-1,3,-1,0,0,0,0,0,0,-1,5,3,-1,2,-1,0,0,0,2,2,5,3,2,2,2,2,0,-1,2,2,2,2,-1,2,-1,-1,-1,2,2,2,-1,2,-1,1,-1,1,-1,2,2,2,2,2,2,-1,1,-1,-1,4,3,4,3,2,4,1,4,1,-1,-1,4,3,-1,2,1,4,1,1,-1,4,3,4,3,-1,4,-1,4,4,4,4,4,4,4,4,4,4,4,4])
        XCTAssertEqual(lv.layers, [0,0,1,1,0,2,0,1,1,1,1,1,1,0,1,2,0,1,0,1,1,1,1,1,1,2,1,1,1,1,1,0,1,1,1,2,0,1,0,0,0,1,1,1,0,2,0,1,0,1,0,1,1,2,2,2,2,0,1,0,0,1,1,1,1,2,1,1,1,1,0,0,1,1,0,2,1,1,1,1,0,1,1,1,1,0,1,0,1,1,1,2,2,2,2,1,1,1,1,1])
        XCTAssertEqual(nonNone(lv.special), [3: "crumb", 25: "sleeper:caterpillar", 98: "crumb"])
        XCTAssertEqual(lv.mech?.levelKeys.locks, [[21,2],[51,53]])
        XCTAssertNil(lv.mech?.levelKeys.resin)
        XCTAssertEqual(lv.mech?.levelKeys.arrows, [[55,3],[99,3]])
        XCTAssertNil(lv.mech?.levelKeys.mold)
        XCTAssertNil(lv.mech?.levelKeys.bridges)
        XCTAssertNil(lv.mech?.levelKeys.tunnels)
        XCTAssertEqual(lv.charges, ["ant": 5, "longhorn": 4, "bee": 4, "caterpillar": 2, "scarab": 4])
        XCTAssertEqual(lv.par, 17)
        XCTAssertEqual(lv.solution, [[3, 1, 0], [0, 0, 2], [1, 0, 5], [1, 0, 5], [4, 0, 9], [1, 1, 4], [3, 2, 2], [4, 5, 5], [4, 2, 7], [0, 5, 3], [2, 5, 8], [0, 7, 8], [2, 7, 7], [2, 7, 2], [0, 8, 9], [0, 9, 1], [2, 7, 3]])
        assertSolutionReplays(lv)
    }
    func testGolden_level611PairBridgeTunnel() {
        // python3 -I tools/gen_levels.py --golden  (seed 6111, params(forLevel: 611), curve role normal); biggest solution move 12 cells
        guard let lv = Generator.generate(params: Generator.params(forLevel: 611), seed: 6111) else { return XCTFail("nil level") }
        XCTAssertEqual(lv.grime, [3,3,1,-1,0,0,1,-1,4,4,-1,2,-1,1,-1,1,-1,-1,4,-1,2,2,2,2,1,4,-1,4,4,-1,-1,2,-1,1,-1,1,4,-1,4,2,-1,2,1,-1,-1,4,1,4,-1,2,3,1,-1,4,4,-1,3,1,4,2,3,4,4,4,4,1,3,0,0,2,3,5,-1,4,-1,1,3,4,4,3,3,5,4,4,1,1,1,1,3,3,3,5,4,4,4,1,-1,3,3,3])
        XCTAssertEqual(lv.layers, [1,1,1,0,1,1,1,0,1,1,0,1,0,1,0,1,0,0,1,0,1,1,1,1,1,1,0,1,1,0,0,1,0,1,0,1,1,0,1,1,0,1,1,0,0,1,1,1,0,1,1,1,0,1,1,0,1,1,1,1,1,1,1,1,1,1,1,2,2,1,1,1,0,1,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,1,1,1])
        XCTAssertEqual(nonNone(lv.special), [42: "sleeper:longhorn", 46: "crumb", 75: "crumb", 85: "crumb"])
        XCTAssertNil(lv.mech?.levelKeys.locks)
        XCTAssertNil(lv.mech?.levelKeys.resin)
        XCTAssertNil(lv.mech?.levelKeys.arrows)
        XCTAssertNil(lv.mech?.levelKeys.mold)
        XCTAssertEqual(lv.mech?.levelKeys.bridges, [[11,3],[94,1]])
        XCTAssertEqual(lv.mech?.levelKeys.tunnels, [[16,74]])
        XCTAssertEqual(lv.charges, ["ant": 5, "longhorn": 5, "bee": 3, "caterpillar": 3, "scarab": 2])
        XCTAssertEqual(lv.par, 16)
        XCTAssertEqual(lv.solution, [[4, 2, 1], [0, 0, 0], [3, 5, 3], [2, 2, 4], [3, 0, 8], [2, 3, 6], [4, 8, 5], [0, 0, 4], [1, 3, 9], [1, 5, 0], [1, 5, 6], [0, 6, 7], [0, 6, 7], [1, 7, 1], [0, 7, 7], [3, 7, 9]])
        assertSolutionReplays(lv)
    }
    func testGolden_level1011Runtime() {
        // python3 -I tools/gen_levels.py --golden  (seed 10111, params(forLevel: 1011), curve role normal); biggest solution move 20 cells
        guard let lv = Generator.generate(params: Generator.params(forLevel: 1011), seed: 10111) else { return XCTFail("nil level") }
        XCTAssertEqual(lv.grime, [-1,-1,5,-1,2,2,3,4,-1,-1,-1,-1,5,5,2,2,-1,3,-1,-1,5,2,5,2,2,2,2,2,3,4,2,2,2,-1,-1,2,-1,3,-1,3,2,2,2,-1,5,-1,5,-1,5,-1,2,2,2,-1,5,-1,5,5,5,5,2,5,-1,5,5,5,5,-1,5,-1,2,2,5,5,5,5,5,5,5,-1,-1,-1,-1,5,-1,5,1,1,-1,-1,-1,-1,-1,-1,-1,5,4,4,-1,-1])
        XCTAssertEqual(lv.layers, [0,0,2,0,1,1,1,1,0,0,0,0,2,2,1,1,0,1,0,0,2,1,2,1,1,1,1,1,1,1,1,1,1,0,0,1,0,1,0,1,1,1,1,0,1,0,1,0,2,0,1,1,1,0,1,0,2,2,2,2,1,1,0,1,1,1,1,0,2,0,1,1,1,1,1,1,1,1,2,0,0,0,0,1,0,1,1,1,0,0,0,0,0,0,0,1,1,1,0,0])
        XCTAssertEqual(nonNone(lv.special), [0: "frame", 1: "frame", 6: "crumb", 8: "frame", 9: "frame", 10: "frame", 11: "frame", 18: "frame", 19: "frame", 40: "sleeper:scarab", 55: "frame", 80: "frame", 81: "frame", 88: "frame", 89: "frame", 90: "frame", 91: "frame", 98: "frame", 99: "frame"])
        XCTAssertEqual(lv.mech?.levelKeys.locks, [[42,24],[66,73]])
        XCTAssertNil(lv.mech?.levelKeys.resin)
        XCTAssertEqual(lv.mech?.levelKeys.arrows, [[14,2],[58,2]])
        XCTAssertNil(lv.mech?.levelKeys.mold)
        XCTAssertNil(lv.mech?.levelKeys.bridges)
        XCTAssertNil(lv.mech?.levelKeys.tunnels)
        XCTAssertEqual(lv.charges, ["ant": 7, "bee": 2, "caterpillar": 4, "scarab": 4])
        XCTAssertEqual(lv.par, 15)
        XCTAssertEqual(lv.solution, [[4, 1, 2], [4, 1, 2], [3, 2, 1], [3, 0, 4], [2, 2, 8], [0, 0, 7], [0, 2, 0], [0, 2, 0], [0, 2, 9], [3, 4, 4], [4, 5, 8], [2, 6, 1], [0, 7, 3], [0, 8, 6], [0, 9, 6]])
        assertSolutionReplays(lv)
    }

    func testParamsLevels201to500() {
        XCTAssertEqual(Generator.levelCount, 1000)
        XCTAssertEqual(Generator.params(forLevel: 200).locksMax, 0)              // levels 1-200: no new mechanic
        XCTAssertFalse(Generator.params(forLevel: 200).hasMechanics)
        XCTAssertEqual(Generator.params(forLevel: 200).varnishMax, 2)
        XCTAssertEqual(Generator.params(forLevel: 201).varnishMax, 1)
        XCTAssertEqual(Generator.params(forLevel: 201).locksMin, 1)
        XCTAssertEqual(Generator.params(forLevel: 251).resinMax, 4)
        XCTAssertEqual(Generator.params(forLevel: 251).locksMax, 0)              // odd level: only its own mechanic
        XCTAssertEqual(Generator.params(forLevel: 252).locksMax, 1)              // even level: one earlier mechanic back
        XCTAssertEqual(Generator.params(forLevel: 301).arrowsMin, 2)
        XCTAssertEqual(Generator.params(forLevel: 351).moldMax, 2)
        XCTAssertEqual(Generator.params(forLevel: 401).bridgesMax, 3)
        XCTAssertEqual(Generator.params(forLevel: 451).tunnelsMax, 1)
        XCTAssertEqual(Generator.params(forLevel: 500).width, 10)
        XCTAssertEqual(Generator.params(forLevel: 500).difficulty, 2)
        XCTAssertEqual(Generator.params(forLevel: 455).difficulty, 1)
        XCTAssertEqual(Generator.params(forLevel: 456).slack, 2)               // 401-500 tier: slack 2, 13-14 pieces
        XCTAssertEqual(Generator.newMechanic[201], "lock")
        XCTAssertEqual(Generator.newMechanic[451], "tunnel")
    }

    func testCurve201Plus() {
        // Dec 2026 saw-tooth (tools/gen_levels.py CURVE_TIERS / curve_role)
        XCTAssertEqual(Generator.curveRole(230), .veryHard)
        XCTAssertEqual(Generator.curveRole(235), .hard)
        XCTAssertEqual(Generator.curveRole(250), .boss)
        XCTAssertEqual(Generator.curveRole(251), .breather)
        XCTAssertEqual(Generator.curveRole(253), .breather)                  // 3 breather levels after a 50th boss
        XCTAssertEqual(Generator.curveRole(263), .normal)                    // 2 after the boss 260
        XCTAssertEqual(Generator.curveRole(249), .ramp)
        XCTAssertEqual(Generator.curveRole(231), .normal)
        XCTAssertEqual(Generator.params(forLevel: 231).piecesMin, 11)          // tiers: 11-12 / 12-13 / 13-14 pieces,
        XCTAssertEqual(Generator.params(forLevel: 231).slack, 3)               // slack 3 / 2 / 2
        XCTAssertEqual(Generator.params(forLevel: 331).piecesMin, 12)
        XCTAssertEqual(Generator.params(forLevel: 331).slack, 2)
        XCTAssertEqual(Generator.params(forLevel: 431).piecesMax, 14)
        XCTAssertEqual(Generator.params(forLevel: 251).slack, 4)               // breather: +1 spare, -2 pieces
        XCTAssertEqual(Generator.params(forLevel: 251).piecesMin, 9)
        XCTAssertEqual(Generator.params(forLevel: 249).piecesMin, 12)          // ramp: +1 piece
        XCTAssertEqual(Generator.params(forLevel: 235).slack, 2)               // hard: slack - 1, +2 pieces
        XCTAssertEqual(Generator.params(forLevel: 235).piecesMin, 13)
        XCTAssertEqual(Generator.params(forLevel: 335).slack, 1)
        XCTAssertEqual(Generator.params(forLevel: 330).slack, 1)               // very hard: slack 1, +3 pieces
        XCTAssertEqual(Generator.params(forLevel: 330).piecesMin, 15)
        XCTAssertEqual(Generator.params(forLevel: 330).difficulty, 2)
        XCTAssertEqual(Generator.params(forLevel: 335).difficulty, 1)
        for id in 201...1300 {
            XCTAssertGreaterThanOrEqual(Generator.params(forLevel: id).slack, 1, "level \(id)")
        }
        // 501+: a pair of mechanics per 50-level block, cycling past the bundled 1000
        XCTAssertEqual(Generator.params(forLevel: 511).locksMin, 1)
        XCTAssertEqual(Generator.params(forLevel: 511).arrowsMax, 2)
        XCTAssertEqual(Generator.params(forLevel: 612).tunnelsMax, 1)
        XCTAssertEqual(Generator.params(forLevel: 612).bridgesMax, 3)
        XCTAssertEqual(Generator.params(forLevel: 1011).locksMax, 2)           // block 11 = pair 1 again
        XCTAssertEqual(Generator.params(forLevel: 1011).piecesMin, 12)         // runtime tier past 1000
        XCTAssertEqual(Generator.params(forLevel: 1011).slack, 2)
        XCTAssertEqual(Generator.newMechanic[501], "lock+arrow")
        // levels 1-200 keep the band table
        XCTAssertEqual(Generator.params(forLevel: 150), Generator.legacyParams(forLevel: 150))
        // past the bundled 1000: generated at runtime on the curve (python: seed 1001 * 7919 -> 10x10, par 21)
        let lv = LevelStore.generatedLevel(1001, paintingIds: [])
        XCTAssertEqual(lv.id, 1001)
        XCTAssertEqual(lv.width, 10)
        XCTAssertEqual(lv.par, 21)
    }

    // MARK: helpers

    private func nonNone(_ special: [String]) -> [Int: String] {
        var d: [Int: String] = [:]
        for (i, s) in special.enumerated() where s != "none" { d[i] = s }
        return d
    }

    /// Replays the stored solution: board ends clean, moves == par, charges suffice.
    func assertSolutionReplays(_ g: GeneratedLevel, file: StaticString = #filePath, line: UInt = #line) {
        let lv = g.levelDef(id: 1, paintingId: "x", fragment: 0)   // with the optional keys of levels 201+
        var board = Board(level: lv)
        var charges = lv.typedCharges
        var moves = 0
        for m in lv.solutionMoves {
            XCTAssertGreaterThan(charges[m.species] ?? 0, 0, "no charge for \(m.species)", file: file, line: line)
            let cells = Rules.cellsToEat(board: board, species: m.species, at: m.pos)
            XCTAssertFalse(cells.isEmpty, file: file, line: line)
            charges[m.species, default: 0] -= 1
            let out = Rules.apply(board: &board, cells: cells)
            for s in out.freedSleepers { charges[s, default: 0] += 1 }
            moves += 1
        }
        XCTAssertTrue(board.isClean, file: file, line: line)
        XCTAssertEqual(moves, lv.par, file: file, line: line)
        XCTAssertGreaterThanOrEqual(lv.charges.values.reduce(0, +), lv.par + 1, "slack >= 1", file: file, line: line)
    }
}
