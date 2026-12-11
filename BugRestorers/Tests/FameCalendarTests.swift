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
        XCTAssertEqual(fame.points, 43 + 30 + 50)
        fame.syncCounters()
        XCTAssertEqual(fame.points, 123, "counted once")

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
        // Mini-games (dig / board / merge) run in their own slot beside the main event (EventCalendarFix.swift).
        let main = events.activeEvents.filter { e in
            guard let k = e.kind else { return true }
            return ![LiveEventType.race, .double, .dig, .board, .merge].contains(k)
        }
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

    // MARK: Fame prestige (Dec 9)

    func testFamePrestigeGrantsAGoldPackEvery500PointsAfterLevel50() {
        let top = MuseumFame.threshold(for: MuseumFame.maxLevel)
        XCTAssertEqual(MuseumFame.prestige(forPoints: top - 1), 0)
        XCTAssertEqual(MuseumFame.prestige(forPoints: top), 0)
        XCTAssertEqual(MuseumFame.prestige(forPoints: top + 499), 0)
        XCTAssertEqual(MuseumFame.prestige(forPoints: top + 500), 1)
        XCTAssertEqual(MuseumFame.prestige(forPoints: top + 1_750), 3)
        XCTAssertEqual(MuseumFame.levelLabel(points: 0), "1")
        XCTAssertEqual(MuseumFame.levelLabel(points: top), "50")
        XCTAssertEqual(MuseumFame.levelLabel(points: top + 1_000), "50+2")

        let fame = MuseumFame(store: store, economy: economy)
        store.update { s in
            s.fame.initialized = true
            s.fame.points = top + 1_200
            s.fame.claimedLevel = MuseumFame.maxLevel
        }
        XCTAssertTrue(fame.isMaxed)
        XCTAssertEqual(fame.prestige, 2)
        XCTAssertEqual(fame.levelLabel, "50+2")
        XCTAssertEqual(fame.claimablePrestige, 2)
        XCTAssertTrue(fame.hasClaimable)
        XCTAssertEqual(fame.levelProgress.current, 200)
        XCTAssertEqual(fame.levelProgress.needed, MuseumFame.prestigeStep)
        XCTAssertEqual(fame.nextRewards(2).map { $0.level }, [51, 52])
        let r = fame.claimAll()
        XCTAssertEqual(r.packCount(.gold), 2, "one gold pack per prestige step")
        XCTAssertEqual(store.state.fame.claimedPrestige, 2)
        XCTAssertFalse(fame.hasClaimable)
        XCTAssertTrue(fame.claimAll().isEmpty, "nothing claimed twice")
        XCTAssertEqual(fame.nextRewards(1).first?.level, 53)
        fame.add(300, source: .level)
        XCTAssertEqual(fame.claimablePrestige, 1)
        XCTAssertEqual(fame.levelLabel, "50+3")
    }

    func testFameStateWithoutPrestigeDecodes() throws {
        let f = try JSONDecoder().decode(FameState.self, from: Data(#"{"points": 5, "claimedLevel": 3}"#.utf8))
        XCTAssertEqual(f.claimedPrestige, 0)
    }

    // MARK: Weekday race (Dec 9)

    func testCalendarHasAWeekdayRaceThatNeverOverlapsTheWeekendRace() {
        let monday = date("2027-02-15T00:00:00Z")
        let races = EventCalendar.events(forWeekStarting: monday).filter { $0.kind == .race }
        XCTAssertEqual(races.count, 2)
        guard let mid = races.first(where: { $0.id.hasSuffix("_mid") }),
              let wknd = races.first(where: { $0.id.hasSuffix("_wknd") }) else { return XCTFail("both races") }
        XCTAssertEqual(mid.start, date("2027-02-16T10:00:00Z"), "Tuesday 10:00 UTC")
        XCTAssertEqual(mid.end, date("2027-02-18T22:00:00Z"), "Thursday 22:00 UTC")
        XCTAssertFalse(mid.start < wknd.end && wknd.start < mid.end, "no overlap")
        XCTAssertNotEqual(mid.id, wknd.id)
        // Across many weeks: ids unique, races never overlap each other.
        var t = date("2026-11-30T00:30:00Z")
        while t < date("2027-04-30T00:00:00Z") {
            let all = EventCalendar.merged(rc: [], now: t).filter { $0.kind == .race }
            XCTAssertEqual(Set(all.map { $0.id }).count, all.count)
            for a in all { for b in all where a.id != b.id { XCTAssertFalse(a.start < b.end && b.start < a.end, "\(a.id) vs \(b.id)") } }
            t = t.addingTimeInterval(5 * 86_400)
        }
        // Wednesday noon: the weekday race is running.
        let wed = date("2027-02-17T12:00:00Z")
        XCTAssertTrue(EventCalendar.merged(rc: [], now: wed).contains { $0.kind == .race && $0.isActive(at: wed) })
        // Pass rotation: 6 tokens per step.
        let pass = (0..<4).flatMap { EventCalendar.events(forWeekStarting: monday.addingTimeInterval(Double($0) * EventCalendar.week)) }
            .first { $0.kind == .pass }
        XCTAssertEqual(pass?.int("tokens_per_step", 0), 6)
    }

    func testCalendarRunsAPassEveryOtherWeekAndA32WinStampCard() {
        // From Mar 1 2027: after the seasonal dig / board / merge slots (Jan 18 .. Mar 1).
        let monday = date("2027-03-01T00:00:00Z")
        let mains: [LiveEventDef] = (0..<12).compactMap { k in
            EventCalendar.events(forWeekStarting: monday.addingTimeInterval(Double(k) * EventCalendar.week))
                .first { $0.kind != .race && $0.kind != .double }
        }
        XCTAssertEqual(mains.count, 12)
        for k in 0..<11 {
            XCTAssertTrue(mains[k].kind == .pass || mains[k + 1].kind == .pass, "a pass in every 2 weeks (week \(k))")
        }
        XCTAssertEqual(mains.filter { $0.kind == .pass }.count, 6)
        guard let stamp = mains.first(where: { $0.kind == .stamp }) else { return XCTFail("stamp week") }
        XCTAssertEqual(stamp.int("stamps", 0) * stamp.int("wins_per_stamp", 0), 32)
    }

    // MARK: "Almost done" event finish offer (Dec 9)

    func testAlmostDoneEventOfferWindowAndFinish() {
        let json = #"[{"id":"stamp_t","type":"stamp","start":"2027-02-01T00:00:00Z","end":"2027-02-08T00:00:00Z","params":{"stamps":10}}]"#
        rc.overrides[RCKey.eventsSchedule.rawValue] = json
        let events = LiveEvents(store: store, rc: rc, economy: economy, clock: ServerClock(store: store))
        store.update { s in
            var p = EventProgress(eventId: "stamp_t", type: "stamp")
            p.joined = true
            p.progress = 5
            s.events["stamp_t"] = p
        }
        events.nowOverride = date("2027-02-03T00:00:00Z")
        XCTAssertNil(events.almostDoneEvent, "not in the last 48 h")
        events.nowOverride = date("2027-02-06T12:00:00Z")
        XCTAssertNil(events.almostDoneEvent, "50% is below 60%")
        store.update { $0.events["stamp_t"]?.progress = 7 }
        XCTAssertEqual(events.almostDoneEvent?.id, "stamp_t")
        guard let e = events.almostDoneEvent else { return XCTFail("offer target") }
        XCTAssertEqual(events.missingToFinish(e), 3)
        events.markAlmostDoneOffered(e)
        XCTAssertNil(events.almostDoneEvent, "once per event")
        XCTAssertTrue(events.finishAlmostDoneEvent())
        XCTAssertEqual(events.progressValue(for: e), 10)
        XCTAssertTrue(events.progress(for: e).completed)
        XCTAssertFalse(events.finishAlmostDoneEvent(), "nothing left to finish")
    }

    func testFinishAlmostDoneEventFinishesOnlyTheOfferedEventId() {
        let json = #"[{"id":"stamp_a","type":"stamp","start":"2027-02-01T00:00:00Z","end":"2027-02-08T00:00:00Z","params":{"stamps":10}},"#
            + #"{"id":"stamp_b","type":"stamp","start":"2027-02-01T00:00:00Z","end":"2027-02-08T00:00:00Z","params":{"stamps":10}}]"#
        rc.overrides[RCKey.eventsSchedule.rawValue] = json
        let events = LiveEvents(store: store, rc: rc, economy: economy, clock: ServerClock(store: store))
        store.update { s in
            for id in ["stamp_a", "stamp_b"] {
                var p = EventProgress(eventId: id, type: "stamp")
                p.joined = true
                p.progress = 7
                p.almostDoneOffered = true
                s.events[id] = p
            }
        }
        events.nowOverride = date("2027-02-06T12:00:00Z")
        guard let a = events.activeEvents.first(where: { $0.id == "stamp_a" }),
              let b = events.activeEvents.first(where: { $0.id == "stamp_b" }) else { return XCTFail("events") }
        XCTAssertTrue(events.finishAlmostDoneEvent(eventId: "stamp_b"))
        XCTAssertEqual(events.progressValue(for: b), 10)
        XCTAssertEqual(events.progressValue(for: a), 7, "the other offered event is untouched")
        XCTAssertFalse(events.finishAlmostDoneEvent(eventId: "stamp_b"), "already finished")
        XCTAssertFalse(events.finishAlmostDoneEvent(eventId: "gone"), "unknown id: no fallback to another event")
        XCTAssertEqual(events.progressValue(for: a), 7)
    }
}
