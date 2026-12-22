//
//  PassSaleGuardTests.swift
//  BugRestorersTests
//
//  Review round 14, item 1 (GameCore/PassSaleGuard.swift): the gold track of the season pass is not sold when
//  the last step is out of reach. Pure maths on fixed numbers (start, middle, last day, finished, over), the
//  player's own pace on a fixed calendar, and the LiveEvents glue on fixed dates (never "today").
//

import XCTest
@testable import BugRestorers

@MainActor
final class PassSaleGuardTests: XCTestCase {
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

    // MARK: Pure maths

    private let day: TimeInterval = 86_400

    /// The calendar pass: 20 steps x 6 keys, 3 daily tasks x 6 keys, a step skip for 30 gems.
    private func reach(keys: Int, left: TimeInterval, own: Double = 0, tasks: Int = 18) -> PassReach {
        PassReach(.init(totalSteps: 20, keysPerStep: 6, keys: keys, secondsLeft: left,
                        taskKeysPerDay: tasks, ownKeysPerDay: own, skipCostGems: 30))
    }

    func testStartOfAWeekLongPassIsInReachOnDailyTasksAlone() {
        let r = reach(keys: 0, left: 7 * day)
        XCTAssertEqual(r.reachedSteps, 0)
        XCTAssertEqual(r.reachableSteps, 20, "7 days x 18 keys = 126 keys = 21 steps, capped at 20")
        XCTAssertTrue(r.canFinish)
        XCTAssertEqual(r.keysPerDay, 18)
        XCTAssertEqual(r.gemsToGrandPrize, 600, "20 steps x 30 gems")
        XCTAssertTrue(reach(keys: 0, left: 14 * day).canFinish, "the 14-day RC pass")
    }

    func testNineHoursLateWithNoPaceOfYourOwnIsOneStepShort() {
        let r = reach(keys: 0, left: 7 * day - 9 * 3_600)
        XCTAssertEqual(r.reachableSteps, 19, "6.625 days x 18 = 119 keys")
        XCTAssertFalse(r.canFinish)
        XCTAssertTrue(reach(keys: 0, left: 7 * day - 9 * 3_600, own: 1).canFinish, "one win a day closes the gap")
    }

    func testMiddleOfThePass() {
        XCTAssertEqual(reach(keys: 54, left: 3.5 * day).reachableSteps, 19, "54 + 63 = 117 keys")
        XCTAssertFalse(reach(keys: 54, left: 3.5 * day).canFinish)
        XCTAssertTrue(reach(keys: 60, left: 3.5 * day).canFinish, "60 + 63 = 123 keys")
        XCTAssertTrue(reach(keys: 54, left: 3.5 * day, own: 4).canFinish, "54 + 3.5 x 22 = 131 keys")
        XCTAssertEqual(reach(keys: 54, left: 3.5 * day).reachedSteps, 9)
        XCTAssertEqual(reach(keys: 54, left: 3.5 * day).gemsToGrandPrize, 330, "11 steps left x 30")
    }

    /// The reviewers' screenshot: "1d 04h left, step 0/20, Gold track $4.99".
    func testLastDayFromZeroIsFarOutOfReach() {
        let r = reach(keys: 0, left: 28 * 3_600)
        XCTAssertEqual(r.reachableSteps, 3, "28 h x 18 keys a day = 21 keys")
        XCTAssertFalse(r.canFinish)
        XCTAssertEqual(r.gemsToGrandPrize, 600)
    }

    func testLastDayOneStepAwayIsInReach() {
        let r = reach(keys: 117, left: 10 * 3_600)
        XCTAssertEqual(r.reachedSteps, 19)
        XCTAssertTrue(r.canFinish, "117 + 7.5 = 124 keys")
        XCTAssertEqual(r.gemsToGrandPrize, 30)
        XCTAssertFalse(reach(keys: 114, left: 3_600).canFinish, "one hour is not a step")
    }

    func testKeysTowardTheCurrentStepCount() {
        // 5 keys in hand + 1 from the forecast make a step; "steps done + floor(forecast / 6)" would lose it.
        XCTAssertEqual(reach(keys: 5, left: day / 18).reachableSteps, 1)
    }

    func testFinishedAndOverPasses() {
        let done = reach(keys: 120, left: 3_600)
        XCTAssertEqual(done.reachedSteps, 20)
        XCTAssertTrue(done.canFinish)
        XCTAssertEqual(done.gemsToGrandPrize, 0)
        XCTAssertEqual(reach(keys: 500, left: 0).reachedSteps, 20, "never past the goal")

        let over = reach(keys: 30, left: -5 * day, own: 100)
        XCTAssertEqual(over.reachableSteps, 5, "after the end nothing is added")
        XCTAssertFalse(over.canFinish)
    }

    func testBrokenInputNeverCrashesOrGoesBackwards() {
        let r = PassReach(.init(totalSteps: 0, keysPerStep: 0, keys: -5, secondsLeft: 100,
                                taskKeysPerDay: -3, ownKeysPerDay: -1, skipCostGems: -30))
        XCTAssertEqual(r.totalSteps, 1)
        XCTAssertEqual(r.reachedSteps, 0)
        XCTAssertEqual(r.reachableSteps, 0)
        XCTAssertEqual(r.gemsToGrandPrize, 0)
        for keys in stride(from: 0, through: 130, by: 7) {
            let x = reach(keys: keys, left: 2 * day)
            XCTAssertGreaterThanOrEqual(x.reachableSteps, x.reachedSteps)
            XCTAssertLessThanOrEqual(x.reachableSteps, 20)
        }
    }

    // MARK: The player's own pace

    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    func testOwnPaceIsTheBetterOfTheTwoThreeDayWindows() throws {
        let today = try XCTUnwrap(ISODate.parse("2027-01-10T12:00:00Z"))
        XCTAssertEqual(PassReach.ownKeysPerDay(history: [:], today: today, calendar: utc), 0)
        // Morning: nothing today yet, the last three full days count.
        let h1 = ["2027-01-09": 9, "2027-01-08": 6, "2027-01-07": 0, "2027-01-05": 400]
        XCTAssertEqual(PassReach.ownKeysPerDay(history: h1, today: today, calendar: utc), 5, "(9 + 6 + 0) / 3; Jan 5 is too old")
        // First day back after a break: today counts at once.
        XCTAssertEqual(PassReach.ownKeysPerDay(history: ["2027-01-10": 12], today: today, calendar: utc), 4)
        // A good day today on top of yesterday.
        let h2 = ["2027-01-10": 12, "2027-01-09": 9, "2027-01-08": 6, "2027-01-07": 30]
        XCTAssertEqual(PassReach.ownKeysPerDay(history: h2, today: today, calendar: utc), 15, "max(45, 27) / 3")
        // Month and year borders.
        let jan1 = try XCTUnwrap(ISODate.parse("2027-01-01T00:30:00Z"))
        XCTAssertEqual(PassReach.ownKeysPerDay(history: ["2026-12-31": 3, "2026-12-30": 3, "2026-12-29": 3], today: jan1, calendar: utc), 3)
    }

    func testRecordingKeepsOneWeek() throws {
        var h: [String: Int] = [:]
        for d in 1...10 {
            let date = try XCTUnwrap(ISODate.parse(String(format: "2027-03-%02dT10:00:00Z", d)))
            h = PassReach.recording(d, into: h, today: date, calendar: utc)
        }
        XCTAssertEqual(h.count, 7)
        XCTAssertNil(h["2027-03-03"])
        XCTAssertEqual(h["2027-03-04"], 4)
        XCTAssertEqual(h["2027-03-10"], 10)
        let same = try XCTUnwrap(ISODate.parse("2027-03-10T22:00:00Z"))
        XCTAssertEqual(PassReach.recording(5, into: h, today: same, calendar: utc)["2027-03-10"], 15)
        XCTAssertEqual(PassReach.recording(0, into: h, today: same, calendar: utc), h)
    }

    func testOnlyKeysOutsideDailyTasksGoIntoTheHistory() {
        economy.earn(.eventTokens, 4, source: .level)
        economy.earn(.eventTokens, 3, source: .boss)
        economy.earn(.eventTokens, 6, source: .daily)
        XCTAssertEqual(store.state.passKeyDays.values.reduce(0, +), 7, "task keys are counted separately in the forecast")
        XCTAssertEqual(store.state.eventTokens, 13)
    }

    func testOldSaveWithoutTheHistoryDecodes() throws {
        let old = #"{"coins":500,"maxLevel":12,"eventTokens":7}"#
        var s = try JSONDecoder().decode(PlayerState.self, from: Data(old.utf8))
        XCTAssertEqual(s.passKeyDays, [:])
        XCTAssertEqual(s.eventTokens, 7)
        s.passKeyDays = ["2027-01-09": 9]
        let back = try XCTUnwrap(SaveStore.decode(try XCTUnwrap(SaveStore.encode(s))))
        XCTAssertEqual(back.passKeyDays, ["2027-01-09": 9])
    }

    // MARK: LiveEvents glue (fixed dates)

    /// A 7-day pass Mar 1..8 2027 (20 steps x 6 keys) and the next one from Mar 15.
    private func makeEvents(now: String) throws -> (LiveEvents, LiveEventDef) {
        rc.overrides[RCKey.eventsSchedule.rawValue] = #"""
        [{"id":"pass_a","type":"pass","start":"2027-03-01T00:00:00Z","end":"2027-03-08T00:00:00Z","params":{"steps":20,"tokens_per_step":6}},
         {"id":"pass_b","type":"pass","start":"2027-03-15T00:00:00Z","end":"2027-03-22T00:00:00Z","params":{"steps":20,"tokens_per_step":6}}]
        """#
        // Three daily tasks x 6 keys, whatever today's task list of the app is.
        store.update { s in
            s.daily.tasks = (1...3).map { DailyTaskProgress(id: "t\($0)", kind: "win_levels", target: 1, rewardTokens: 6) }
        }
        let events = LiveEvents(store: store, rc: rc, economy: economy, clock: ServerClock(store: store))
        events.nowOverride = try XCTUnwrap(ISODate.parse(now))
        let pass = try XCTUnwrap(events.event(id: "pass_a"))
        return (events, pass)
    }

    func testGuardIsOnByDefault() {
        XCTAssertEqual(RCFallbacks.values[RCKey.passSaleGuard.rawValue], "true")
        XCTAssertTrue(rc.bool(.passSaleGuard))
    }

    func testOnSaleAtTheStart() throws {
        let (events, pass) = try makeEvents(now: "2027-03-01T01:00:00Z")
        XCTAssertEqual(events.passTaskKeysPerDay, 18)
        XCTAssertEqual(events.passSaleState(pass), .onSale)
        XCTAssertTrue(events.passGoldSaleAllowed)
    }

    func testBlockedOnTheLastDayFromZero() throws {
        let (events, pass) = try makeEvents(now: "2027-03-06T20:00:00Z")   // 28 h left
        let next = try XCTUnwrap(ISODate.parse("2027-03-15T00:00:00Z"))
        XCTAssertEqual(events.passSaleState(pass), .blocked(reachable: 3, total: 20, nextPassStart: next))
        XCTAssertFalse(events.passGoldSaleAllowed)
        XCTAssertEqual(events.passReach(pass).gemsToGrandPrize, 20 * events.passSkipCostGems)

        // The kill switch brings the button back.
        rc.overrides[RCKey.passSaleGuard.rawValue] = "false"
        XCTAssertEqual(events.passSaleState(pass), .onSale)
        XCTAssertTrue(events.passGoldSaleAllowed)
    }

    func testAFastPlayerStillGetsTheOfferOnTheLastDay() throws {
        let (events, pass) = try makeEvents(now: "2027-03-06T20:00:00Z")
        // 100 keys a day of their own over the last three days: 28 h x 118 = 137 keys.
        store.update { s in
            for back in 1...3 {
                let d = Calendar.current.date(byAdding: .day, value: -back, to: events.now)!
                s.passKeyDays[DayKey.key(for: d)] = 100
            }
        }
        XCTAssertEqual(events.passSaleState(pass), .onSale)
    }

    func testMiddleOfThePassFollowsTheKeysCollected() throws {
        let (events, pass) = try makeEvents(now: "2027-03-04T12:00:00Z")   // 3.5 days left
        economy.earn(.eventTokens, 54, source: .daily)   // task keys: the pass moves, the own pace does not
        XCTAssertEqual(events.progressValue(for: pass), 9)
        let next = try XCTUnwrap(ISODate.parse("2027-03-15T00:00:00Z"))
        XCTAssertEqual(events.passSaleState(pass), .blocked(reachable: 19, total: 20, nextPassStart: next))
        economy.earn(.eventTokens, 6, source: .daily)
        XCTAssertEqual(events.passSaleState(pass), .onSale, "60 + 63 = 123 keys")
        XCTAssertEqual(events.passReach(pass).gemsToGrandPrize, 10 * events.passSkipCostGems)
    }

    func testOwnedGoldAndFinishedPassAreNeverBlocked() throws {
        let (events, pass) = try makeEvents(now: "2027-03-07T23:00:00Z")   // 1 h left
        guard case .blocked = events.passSaleState(pass) else { return XCTFail("0 steps, 1 h left") }
        // All 20 steps done by play, no gold yet: buying it now unlocks every gold reward at once.
        economy.earn(.eventTokens, 120, source: .daily)
        XCTAssertEqual(events.passSaleState(pass), .onSale)
        XCTAssertEqual(events.passReach(pass).gemsToGrandPrize, 0)
        XCTAssertTrue(events.activatePassGold())
        XCTAssertEqual(events.passSaleState(pass), .owned)
    }

    func testOwnedGoldWithAnUnreachablePrizeIsOwnedNotBlocked() throws {
        let (events, pass) = try makeEvents(now: "2027-03-06T20:00:00Z")
        XCTAssertTrue(events.activatePassGold())
        XCTAssertEqual(events.passSaleState(pass), .owned)
        XCTAssertTrue(events.passGoldSaleAllowed)
    }

    func testNoLaterPassInTheSchedule() throws {
        let (events, _) = try makeEvents(now: "2027-03-21T00:00:00Z")   // inside pass_b, 24 h left
        let last = try XCTUnwrap(events.event(id: "pass_b"))
        XCTAssertNil(events.nextPassStart(after: last))
        XCTAssertEqual(events.passSaleState(last), .blocked(reachable: 3, total: 20, nextPassStart: nil))
    }

    func testAPassThatIsNotRunningIsNotGuarded() throws {
        let (events, _) = try makeEvents(now: "2027-03-10T00:00:00Z")   // between the two passes
        let next = try XCTUnwrap(events.event(id: "pass_b"))
        XCTAssertEqual(events.passSaleState(next), .onSale)
        XCTAssertTrue(events.passGoldSaleAllowed, "no running pass: the purchase waits for the next one")
    }
}
