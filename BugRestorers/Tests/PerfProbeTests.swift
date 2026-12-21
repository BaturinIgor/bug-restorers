//
//  PerfProbeTests.swift
//  BugRestorersTests
//
//  Round 14, item 3: the perf probe (App/PerfProbe.swift). The numbers CI reports are only as good as the
//  counting, so the counting is tested: what is a dropped frame / a freeze, how a screen's opening is kept apart
//  from its steady state, where CPU time is booked. Also: the probe is off without `-perf`, the fixture gives a
//  player the scenario can run on, and the bot follows the stored solution.
//

import XCTest
@testable import BugRestorers

@MainActor
final class PerfProbeTests: XCTestCase {
    private let frame = 1.0 / 60

    func testProbeIsOffWithoutLaunchArgument() {
        XCTAssertFalse(PerfFlags.enabled)
        XCTAssertFalse(PerfFlags.noJuice)
        XCTAssertFalse(PerfFlags.noSound)
        XCTAssertFalse(PerfFlags.noDecor)
        XCTAssertFalse(LiveJuice.off, "the 1.1 effects are on unless a probe run asks otherwise")
    }

    func testWindowCountsDroppedFramesAndFreezes() {
        var w = PerfWindow()
        for _ in 0..<57 { w.addFrame(frame, frameDuration: frame) }
        w.addFrame(2 * frame, frameDuration: frame)      // one dropped frame (33 ms)
        w.addFrame(9 * frame, frameDuration: frame)      // a freeze (150 ms)
        w.addFrame(0, frameDuration: frame)              // ignored
        XCTAssertEqual(w.frames, 59)
        XCTAssertEqual(w.hitch33, 2, "both late frames are over 30 ms")
        XCTAssertEqual(w.hitch100, 1)
        XCTAssertEqual(w.dropped, 1 + 8)
        XCTAssertEqual(w.maxFrame, 9 * frame, accuracy: 1e-9)
        XCTAssertEqual(w.wall, 68 * frame, accuracy: 1e-9)
        XCTAssertEqual(w.fps, 59 / (68 * frame), accuracy: 1e-6)
    }

    func testSteadyFramesAreNotHitches() {
        var w = PerfWindow()
        for _ in 0..<600 { w.addFrame(frame * 1.2, frameDuration: frame) }   // jitter below two frame intervals
        XCTAssertEqual(w.hitch33, 0)
        XCTAssertEqual(w.dropped, 0)
    }

    func testCPUPercentIsPerCore() {
        var w = PerfWindow()
        for _ in 0..<600 { w.addFrame(frame, frameDuration: frame) }         // 10 s
        w.cpu = 1.2
        w.cpuMain = 0.9
        XCTAssertEqual(w.cpuPercent, 12, accuracy: 0.01)
        XCTAssertEqual(w.cpuMainPercent, 9, accuracy: 0.01)
        XCTAssertEqual(PerfWindow().cpuPercent, 0)
    }

    func testSegmentKeepsOpeningApartFromSteadyState() {
        var s = PerfSegment(name: "shop", start: 100, epoch: 0)
        // Opening: a 200 ms frame at 0.5 s and CPU spent before the steady state starts.
        s.addFrame(0.2, at: 100.5, frameDuration: frame)
        s.addCPU(process: 0.8, main: 0.7)
        XCTAssertFalse(s.steadyStarted)
        s.addFrame(frame, at: 102.0, frameDuration: frame)
        XCTAssertTrue(s.steadyStarted)
        s.addCPU(process: 0.1, main: 0.05)
        XCTAssertEqual(s.enter.hitch100, 1)
        XCTAssertEqual(s.steady.hitch100, 0)
        XCTAssertEqual(s.enter.cpu, 0.8, accuracy: 1e-9)
        XCTAssertEqual(s.steady.cpu, 0.1, accuracy: 1e-9)
        let json = s.json
        XCTAssertEqual(json["name"] as? String, "shop")
        XCTAssertEqual((json["enter"] as? [String: Any])?["maxFrameMs"] as? Double, 200)
        XCTAssertEqual(json["hitch100"] as? Int, 1, "the whole screen still reports the freeze")
        XCTAssertTrue(JSONSerialization.isValidJSONObject(json))
    }

    func testWindowsAddUp() {
        var a = PerfWindow()
        var b = PerfWindow()
        a.addFrame(0.05, frameDuration: frame)
        b.addFrame(0.2, frameDuration: frame)
        a.cpu = 1
        b.cpu = 2
        let sum = a + b
        XCTAssertEqual(sum.frames, 2)
        XCTAssertEqual(sum.hitch33, 2)
        XCTAssertEqual(sum.hitch100, 1)
        XCTAssertEqual(sum.maxFrame, 0.2, accuracy: 1e-9)
        XCTAssertEqual(sum.cpu, 3, accuracy: 1e-9)
    }

    func testMachReadingsWork() {
        let cpu0 = PerfProbe.processCPU()
        let main0 = PerfProbe.threadCPU(pthread_mach_thread_np(pthread_self()))
        var x = 0.0
        for i in 0..<2_000_000 { x += Double(i).squareRoot() }
        XCTAssertGreaterThan(x, 0)
        XCTAssertGreaterThan(PerfProbe.processCPU(), cpu0, "process CPU time grows with work")
        XCTAssertGreaterThanOrEqual(PerfProbe.threadCPU(pthread_mach_thread_np(pthread_self())), main0)
        XCTAssertGreaterThan(PerfProbe.footprint(), 1_000_000)
        XCTAssertGreaterThanOrEqual(PerfProbe.threadCount(), 1)
    }

    func testScenarioStepsAreTheSameEveryRun() {
        XCTAssertEqual(PerfScenario.perf, PerfScenario())
        XCTAssertEqual(PerfScenario.perf.home, 20)
        XCTAssertEqual(PerfScenario.perf.goldenHall, 20)
        XCTAssertLessThan(PerfScenario.motion.home, PerfScenario.perf.home)
        XCTAssertEqual(PerfScenario.levels.map(\.tag), ["regular", "mech", "boss"])
    }

    func testBotLevelsAreWhatTheScenarioSays() {
        let ids = PaintingStore.shared.paintings.map(\.id)
        func level(_ tag: String) -> LevelDef {
            let n = PerfScenario.levels.first { $0.tag == tag }!.level
            return LevelStore.shared.level(n, paintingIds: ids)
        }
        let regular = level("regular"), mech = level("mech"), boss = level("boss")
        XCTAssertFalse(regular.isBoss)
        XCTAssertNil(Mechanics(level: regular), "the plain level has no 201+ mechanics")
        XCTAssertNotNil(Mechanics(level: mech), "the second level has 201+ mechanics")
        XCTAssertFalse(mech.isBoss)
        XCTAssertTrue(boss.isBoss)
        for lv in [regular, mech, boss] {
            XCTAssertEqual(lv.solutionMoves.count, lv.solution.count)
            XCTAssertFalse(lv.solutionMoves.isEmpty)
            XCTAssertLessThanOrEqual(lv.id, PerfFixture.wonLevels + 1, "the fixture player can play it")
        }
    }

    func testBotFollowsTheStoredSolution() {
        let ids = PaintingStore.shared.paintings.map(\.id)
        let lv = LevelStore.shared.level(36, paintingIds: ids)
        let solution = lv.solutionMoves
        let session = GameSession(level: lv)
        session.start()
        var guardCount = 0
        while session.phase == .playing, guardCount < 60 {
            guardCount += 1
            guard let m = PerfScenario.scripted(solution, move: session.moves) else { break }
            session.select(m.species)
            XCTAssertNotNil(session.play(at: m.pos), "stored move \(session.moves) is legal")
            session.finishMove()
        }
        guard case .won = session.phase else { return XCTFail("the stored solution wins level 36") }
        XCTAssertEqual(session.moves, solution.count)
        XCTAssertNil(PerfScenario.scripted(solution, move: solution.count))
        XCTAssertNil(PerfScenario.scripted(solution, move: -1))
    }

    func testFixtureProgress() {
        let ids = PaintingStore.shared.paintings.map(\.id)
        let levels = (1...40).map { LevelStore.shared.level($0, paintingIds: ids) }
        var s = PlayerState()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        PerfFixture.applyProgress(&s, levels: levels, bosses: [30], now: now)
        XCTAssertTrue(s.tutorialDone)
        XCTAssertEqual(s.maxLevel, 41)
        XCTAssertEqual(s.levelStars.count, 40)
        XCTAssertEqual(s.completedPaintings.count, 10)
        XCTAssertEqual(s.museum.earnedTotal, s.levelStars.values.reduce(0, +) + 1)
        XCTAssertGreaterThanOrEqual(s.firstTryStreak, 3, "the streak flames are part of the measured home screen")
        XCTAssertTrue(s.goldenHall.opened)
        XCTAssertTrue(s.attAsked, "no tracking prompt in the middle of a run")
        XCTAssertEqual(Set(s.onboarding.shownBeats), Set(BeatID.allCases.map(\.rawValue)))
        XCTAssertEqual(s.settings.language, "ru")
        XCTAssertEqual(s.firstInstallDate, now.addingTimeInterval(-45 * 86_400))
        XCTAssertEqual(s.pendingPacks[PackType.rare.rawValue], 1)
        // Applying it twice changes nothing.
        let once = s
        PerfFixture.applyProgress(&s, levels: levels, bosses: [30], now: now)
        XCTAssertEqual(s, once)
    }

    func testPopupNamesDoNotDependOnContent() {
        XCTAssertEqual(PerfProbe.popupName("painting_complete_mona_lisa"), "painting_complete")
        XCTAssertEqual(PerfProbe.popupName("offer_starter"), "offer")
        XCTAssertEqual(PerfProbe.popupName("pack_open"), "pack_open")
        XCTAssertEqual(PerfProbe.popupName("shop"), "shop")
    }

    func testForcedHotPausesDecorAndIsReversible() {
        let perf = Perf.shared
        let before = perf.hot
        perf.forceHot(true)
        XCTAssertTrue(perf.hot)
        perf.forceHot(false)
        XCTAssertEqual(perf.hot, before)
    }
}
