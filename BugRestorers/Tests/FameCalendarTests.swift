//
//  FameCalendarTests.swift
//  BugRestorersTests
//
//  Museum Fame thresholds / rewards / earning and the rolling event calendar (always an event).
//

import XCTest
@testable import BugRestorers

@MainActor
final class FameCalendarTests: XCTestCase {
    var store: SaveStore!
    var rc: RemoteConfigService!
    var economy: Economy!

    override func setUp() async throws {
        try await super.setUp()
        store = SaveStore(fileURL: nil, cloudSync: false)
        rc = RemoteConfigService(useFirebase: false)
        Analytics.isEnabled = false
        let s = store!
        Analytics.stateProvider = { s.state }
        economy = Economy(store: store, rc: rc)
    }

    // MARK: Fame thresholds

    func testFameThresholdsRiseAndMatchThePacing() {
        XCTAssertEqual(MuseumFame.threshold(for: 1), 0)
        XCTAssertEqual(MuseumFame.cost(toLeave: 1), 70)
        XCTAssertEqual(MuseumFame.threshold(for: 2), 70)
        XCTAssertEqual(MuseumFame.cost(toLeave: MuseumFame.maxLevel), 0)
        for l in 2..<MuseumFame.maxLevel {
            XCTAssertGreaterThanOrEqual(MuseumFame.cost(toLeave: l), MuseumFame.cost(toLeave: l - 1), "costs never drop (level \(l))")
            XCTAssertGreaterThan(MuseumFame.threshold(for: l + 1), MuseumFame.threshold(for: l))
            XCTAssertEqual(MuseumFame.cost(toLeave: l) % 5, 0)
        }
        XCTAssertEqual(MuseumFame.threshold(for: 51), MuseumFame.threshold(for: 50), "capped at level 50")

        // Average player ≈ 170 fame a day: level 10 in week 1, 25 after ~a month, 50 after ~3 months.
        let perDay = 170.0
        func days(_ level: Int) -> Double { Double(MuseumFame.threshold(for: level)) / perDay }
        XCTAssertLessThanOrEqual(days(10), 7.5)
        XCTAssertTrue((25.0...35.0).contains(days(25)), "level 25 ≈ month 1, got \(days(25)) days")
        XCTAssertTrue((80.0...100.0).contains(days(50)), "level 50 ≈ month 3, got \(days(50)) days")
    }

    func testFameLevelForPoints() {
        XCTAssertEqual(MuseumFame.level(forPoints: 0), 1)
        XCTAssertEqual(MuseumFame.level(forPoints: 69), 1)
        XCTAssertEqual(MuseumFame.level(forPoints: 70), 2)
        let t10 = MuseumFame.threshold(for: 10)
        XCTAssertEqual(MuseumFame.level(forPoints: t10 - 1), 9)
        XCTAssertEqual(MuseumFame.level(forPoints: t10), 10)
        XCTAssertEqual(MuseumFame.level(forPoints: 10_000_000), 50)
    }

    func testFameRewards() {
        for l in 2...MuseumFame.maxLevel {
            XCTAssertFalse(MuseumFame.reward(for: l).isEmpty, "level \(l) has a reward")
        }
        XCTAssertTrue(MuseumFame.reward(for: 1).isEmpty)
        XCTAssertTrue(MuseumFame.reward(for: 51).isEmpty)
        XCTAssertEqual(MuseumFame.reward(for: 5).packCount(.rare), 1, "every 5th level is bigger")
        XCTAssertEqual(MuseumFame.reward(for: 10, owned: [], frames: ["frame_a", "frame_b"]).frames, ["frame_a"])
        XCTAssertEqual(MuseumFame.reward(for: 20, owned: [], frames: ["frame_a", "frame_b"]).frames, ["frame_b"])
        let owned = MuseumFame.reward(for: 10, owned: ["frame_a"], frames: ["frame_a"])
        XCTAssertTrue(owned.frames.isEmpty)
        XCTAssertGreaterThan(owned.gems, 0, "owned frame -> gems")
        XCTAssertGreaterThan(MuseumFame.reward(for: 30, owned: [], frames: []).gems, 0, "no frame list -> gems")
    }

    func testFameEarnClaimAndCounters() {
        let fame = MuseumFame(store: store, economy: economy)
        fame.syncCounters() // baseline
        XCTAssertTrue(store.state.fame.initialized)

        CoreBus.send(.levelWon(level: 1, stars: 3, hardness: 0))
        XCTAssertEqual(fame.points, 3)
        CoreBus.send(.museumTaskDone(roomId: "lobby"))
        CoreBus.send(.setCompleted(seasonId: "s1", setId: "set1"))
        XCTAssertEqual(fame.points, 3 + 10 + 30)

        store.update { $0.completedPaintings.append("p1") }
        store.update { s in
            var p = EventProgress(eventId: "e1", type: "stamp")
            p.completed = true
            s.events["e1"] = p
        }
        fame.syncCounters()
        XCTAssertEqual(fame.points, 43 + 20 + 50)
        fame.syncCounters()
        XCTAssertEqual(fame.points, 113, "counted once")

        XCTAssertEqual(fame.level, 2)
        XCTAssertEqual(fame.claimableLevels, [2])
        let coinsBefore = economy.coins
        let r = fame.claimAll()
        XCTAssertFalse(r.isEmpty)
        XCTAssertEqual(store.state.fame.claimedLevel, 2)
        XCTAssertTrue(fame.claimableLevels.isEmpty)
        XCTAssertTrue(fame.claimAll().isEmpty, "nothing claimed twice")
        XCTAssertGreaterThanOrEqual(economy.coins, coinsBefore)
        XCTAssertEqual(fame.nextRewards(3).map { $0.level }, [3, 4, 5])
    }

    func testFameStateDecodesOldSaves() throws {
        let data = Data(#"{"points": 5}"#.utf8)
        let f = try JSONDecoder().decode(FameState.self, from: data)
        XCTAssertEqual(f.points, 5)
        XCTAssertEqual(f.claimedLevel, 1)
        XCTAssertFalse(f.initialized)
    }

    // MARK: Event calendar

    private func date(_ s: String) -> Date { ISODate.parse(s) ?? Date() }

    func testCalendarAlwaysHasAMainEventAndAWeekendRace() {
        var t = date("2026-11-30T00:30:00Z")
        let end = date("2027-04-30T00:00:00Z")
        while t < end {
            let schedule = EventCalendar.merged(rc: [], now: t)
            let active = schedule.filter { $0.isActive(at: t) }
            XCTAssertTrue(active.contains { $0.kind != .race && $0.kind != .double }, "main event at \(t)")
            let upcoming = schedule.filter { $0.end > t && $0.start < t.addingTimeInterval(7 * 86_400) }
            XCTAssertTrue(upcoming.contains { $0.kind == .race }, "race within 7 days of \(t)")
            for e in schedule { XCTAssertNotNil(e.kind, "only known types: \(e.type)") }
            XCTAssertEqual(Set(schedule.map { $0.id }).count, schedule.count, "unique ids")
            t = t.addingTimeInterval(11 * 3_600)
        }
        // Saturday 2026-12-12 12:00 UTC: the weekend race runs.
        let sat = date("2026-12-12T12:00:00Z")
        XCTAssertTrue(EventCalendar.merged(rc: [], now: sat).contains { $0.kind == .race && $0.isActive(at: sat) })
    }

    func testCalendarIsDeterministicAndWinterThemed() {
        let t = date("2026-12-20T10:00:00Z")
        XCTAssertEqual(EventCalendar.generated(around: t), EventCalendar.generated(around: t))
        let active = EventCalendar.merged(rc: [], now: t).filter { $0.isActive(at: t) }
        XCTAssertFalse(active.isEmpty)
        XCTAssertTrue(active.allSatisfy { $0.id.hasPrefix("winter_") && $0.theme == EventCalendar.winterTheme })
        XCTAssertTrue(EventCalendar.isWinterDay(date("2026-12-15T00:00:00Z")))
        XCTAssertTrue(EventCalendar.isWinterDay(date("2027-01-11T23:00:00Z")))
        XCTAssertFalse(EventCalendar.isWinterDay(date("2027-01-12T00:00:00Z")))
        XCTAssertFalse(EventCalendar.isWinterDay(date("2026-12-14T12:00:00Z")))
        let march = date("2027-03-10T10:00:00Z")
        XCTAssertTrue(EventCalendar.merged(rc: [], now: march).filter { $0.isActive(at: march) }.allSatisfy { $0.id.hasPrefix("auto_") })
        // ISO weeks start on Monday 00:00 UTC.
        XCTAssertEqual(EventCalendar.weekStart(of: date("2026-12-09T15:00:00Z")), date("2026-12-07T00:00:00Z"))
    }

    func testRCScheduleTakesPriority() {
        let json = #"[{"id":"stamp_rc","type":"stamp","start":"2027-01-04T00:00:00Z","end":"2027-01-11T00:00:00Z","params":{"stamps":10}},{"id":"race_rc","type":"race","start":"2027-01-09T12:00:00Z","end":"2027-01-09T16:00:00Z","params":{"goal":10}}]"#
        rc.overrides[RCKey.eventsSchedule.rawValue] = json
        let events = LiveEvents(store: store, rc: rc, economy: economy, clock: ServerClock(store: store))
        XCTAssertEqual(events.schedule.map { $0.id }, ["stamp_rc", "race_rc"], "injected stores keep the plain RC schedule")
        events.nowOverride = date("2027-01-06T10:00:00Z")
        events.autoCalendar = true
        let main = events.activeEvents.filter { $0.kind != .race && $0.kind != .double }
        XCTAssertEqual(main.map { $0.id }, ["stamp_rc"], "RC main event replaces the generated one")
        // The RC race (Sat 12-16) overlaps the generated weekend race (Sat 10:00 - Sun 22:00): RC wins.
        XCTAssertFalse(events.schedule.contains { $0.isGenerated && $0.kind == .race && $0.start == date("2027-01-09T10:00:00Z") })
        // Gap weeks around it are still filled.
        events.nowOverride = date("2027-01-13T10:00:00Z")
        events.reloadSchedule()
        XCTAssertTrue(events.activeEvents.contains { $0.isGenerated && $0.kind != .race })
    }

    func testLiveEventsFillsEmptyRCSchedule() {
        rc.overrides[RCKey.eventsSchedule.rawValue] = "[]"
        let events = LiveEvents(store: store, rc: rc, economy: economy, clock: ServerClock(store: store))
        events.nowOverride = date("2026-12-28T09:00:00Z")
        events.autoCalendar = true
        XCTAssertFalse(events.activeEvents.isEmpty, "an event every day even with no RC events")
        let raceSoon = (events.activeEvents + events.upcomingEvents(withinDays: 7)).contains { $0.kind == .race }
        XCTAssertTrue(raceSoon, "a weekend race is active or within 7 days")
    }
}
