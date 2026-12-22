//
//  DoubleClaimTests.swift
//  BugRestorersTests
//
//  A double tap on "Claim": the second call of every reward claim must give nothing and must not touch the save.
//  The UI buttons only call these model functions, so the guarantee lives here (round 14, meeting item 19).
//  Covered: daily reward, daily task, all-tasks chest, ad ladder step, ad goal chest, season pass steps (free /
//  gold / platinum), monthly pass days (free / premium), VIP daily gift, museum cash desk, greenhouse daily seed.
//  (League, Fame and yearly album claims have the same check in their own test files.)
//

import XCTest
@testable import BugRestorers

@MainActor
final class DoubleClaimTests: XCTestCase {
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
        AppSession.shared.startedAt = Date().addingTimeInterval(-3_600)
    }

    // MARK: Helpers

    /// The save without its clock bookkeeping (every write stamps `savedAt`; the clock guard notes the time).
    private func snapshot() -> PlayerState {
        var s = store.state
        s.savedAt = .distantPast
        s.maxSeenDate = .distantPast
        s.clockHighWater = nil
        return s
    }

    /// Top-level save keys whose value differs between two states (readable failure message).
    private func changedKeys(_ a: PlayerState, _ b: PlayerState) -> [String] {
        guard a != b else { return [] }
        func object(_ s: PlayerState) -> [String: NSObject] {
            guard let data = SaveStore.encode(s),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: NSObject] else { return [:] }
            return obj
        }
        let x = object(a), y = object(b)
        let keys = Set(x.keys).union(y.keys).filter { x[$0] != y[$0] }.sorted()
        return keys.isEmpty ? ["(a field that is not encoded)"] : keys
    }

    /// Calls `claim` three times in a row. The first must grant (`granted` tells), the next two must return
    /// nothing and leave the save exactly as the first left it.
    private func assertGrantsOnce<R>(_ what: String, granted: (R) -> Bool, file: StaticString = #filePath, line: UInt = #line,
                                     _ claim: () -> R) {
        let before = snapshot()
        XCTAssertTrue(granted(claim()), "\(what): the first claim grants the reward", file: file, line: line)
        let afterFirst = snapshot()
        XCTAssertNotEqual(afterFirst, before, "\(what): the first claim is written to the save", file: file, line: line)
        for attempt in 2...3 {
            XCTAssertFalse(granted(claim()), "\(what): claim #\(attempt) must give nothing", file: file, line: line)
            XCTAssertEqual(changedKeys(afterFirst, snapshot()), [], "\(what): claim #\(attempt) changed the save", file: file, line: line)
        }
    }

    private func assertGrantsOnce(_ what: String, file: StaticString = #filePath, line: UInt = #line,
                                  _ claim: () -> RewardBundle?) {
        assertGrantsOnce(what, granted: { (r: RewardBundle?) in r != nil }, file: file, line: line, claim)
    }

    private func makeDaily() -> DailySystems {
        let daily = DailySystems(store: store, rc: rc, economy: economy)
        daily.nowOverride = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date()) ?? Date()
        daily.rolloverIfNeeded()
        return daily
    }

    /// A season pass running now (yesterday .. in 13 days), 30 steps, 3 tokens per step.
    private func makePass() throws -> (LiveEvents, LiveEventDef) {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        let now = Date()
        let start = iso.string(from: now.addingTimeInterval(-86_400)), end = iso.string(from: now.addingTimeInterval(13 * 86_400))
        rc.overrides[RCKey.eventsSchedule.rawValue] =
            #"[{"id":"pass_dc","type":"pass","start":"\#(start)","end":"\#(end)","params":{"steps":30,"tokens_per_step":3}}]"#
        let events = LiveEvents(store: store, rc: rc, economy: economy, clock: ServerClock(store: store))
        events.nowOverride = now
        return (events, try XCTUnwrap(events.activePass, "the pass fixture is not active"))
    }

    // MARK: Daily reward

    func testDailyRewardIsGrantedOnce() {
        let daily = makeDaily()
        XCTAssertTrue(daily.canClaimDailyReward)
        let coins = economy.coins, gems = economy.gems
        assertGrantsOnce("daily reward") { daily.claimDailyReward() }
        XCTAssertFalse(daily.canClaimDailyReward)
        XCTAssertEqual(store.state.daily.rewardStreak, 1, "one day of the cycle, not two")
        // exactly one reward of day 1 arrived
        let day1 = daily.rewardCycle[0]
        XCTAssertEqual(economy.coins - coins, day1.coins)
        XCTAssertEqual(economy.gems - gems, day1.gems)
    }

    // MARK: Daily tasks

    func testDailyTaskRewardIsGrantedOnce() throws {
        // The fixed pair of 1.1 (5 wins, 3 boosters): the pool of round 14 may not deal the win task today.
        rc.overrides[RCKey.dailyTasksPool.rawValue] = #"{"enabled":false}"#
        let daily = makeDaily()
        for level in 1...5 {
            _ = economy.completeLevel(level: level, stars: 1, attempt: 2, durationSec: 30, hardness: 0)
        }
        let id = DailyTaskKind.winLevels.rawValue
        let task = try XCTUnwrap(daily.tasks.first { $0.kind == id })
        XCTAssertTrue(task.isDone)
        let tokens = economy.eventTokens, coins = economy.coins
        assertGrantsOnce("daily task") { daily.claimTask(task.id) }
        XCTAssertEqual(economy.eventTokens - tokens, task.rewardTokens, "the task's tokens once")
        XCTAssertEqual(economy.coins - coins, task.rewardCoins, "the task's coins once")
        XCTAssertEqual(daily.tasks.filter(\.claimed).count, 1)
    }

    func testUnfinishedTaskGivesNothingHoweverOftenItIsTapped() throws {
        let daily = makeDaily()
        let task = try XCTUnwrap(daily.tasks.first)
        XCTAssertFalse(task.isDone)
        let before = snapshot()
        for _ in 0..<3 { XCTAssertNil(daily.claimTask(task.id)) }
        XCTAssertEqual(changedKeys(before, snapshot()), [])
    }

    func testAllTasksChestIsGrantedOnce() {
        let daily = makeDaily()
        XCTAssertNil(daily.claimTasksBonus(), "not before every task is claimed")
        store.update { s in
            for i in s.daily.tasks.indices {
                s.daily.tasks[i].progress = s.daily.tasks[i].target
                s.daily.tasks[i].claimed = true
            }
        }
        XCTAssertTrue(daily.canClaimTasksBonus)
        assertGrantsOnce("all-tasks chest") { daily.claimTasksBonus() }
        XCTAssertTrue(store.state.daily.tasksBonusClaimed)
    }

    // MARK: Ad ladder

    func testAdLadderStepAndGoalChestAreGrantedOnce() {
        let daily = makeDaily()
        for _ in 0..<3 { daily.registerRewardedView() }
        let step = daily.claimableLadderSteps.first?.step ?? 1
        assertGrantsOnce("ad ladder step \(step)") { daily.claimLadderStep(step) }
        XCTAssertTrue(daily.isLadderStepClaimed(step))
        assertGrantsOnce("ad goal chest") { daily.claimAdGoal() }
        XCTAssertTrue(daily.adGoal.claimed)
    }

    // MARK: Season pass

    func testPassStepIsGrantedOncePerTrack() throws {
        let (events, pass) = try makePass()
        economy.earn(.eventTokens, 6, source: .level)
        XCTAssertGreaterThanOrEqual(events.progressValue(for: pass), 2)

        assertGrantsOnce("pass free step 1") { events.claimPassStep(pass, step: 1, track: "free") }
        XCTAssertEqual(events.progress(for: pass).claimedTiers, ["free_1"])
        XCTAssertNil(events.claimPassStep(pass, step: 1, track: "gold"), "gold track not bought")

        XCTAssertTrue(events.activatePassPlatinum())
        assertGrantsOnce("pass gold step 1") { events.claimPassStep(pass, step: 1, track: "gold") }
        assertGrantsOnce("pass platinum step 1") { events.claimPassStep(pass, step: 1, track: "platinum") }
        assertGrantsOnce("pass free step 2") { events.claimPassStep(pass, step: 2, track: "free") }
        let claimed = events.progress(for: pass).claimedTiers
        XCTAssertEqual(claimed.count, Set(claimed).count, "no tier is recorded twice: \(claimed)")
        XCTAssertEqual(Set(claimed), ["free_1", "gold_1", "platinum_1", "free_2"])
    }

    func testPassStepNotReachedGivesNothing() throws {
        let (events, pass) = try makePass()
        let before = snapshot()
        for _ in 0..<3 { XCTAssertNil(events.claimPassStep(pass, step: 1, track: "free")) }
        XCTAssertEqual(changedKeys(before, snapshot()), [])
    }

    // MARK: Monthly pass

    func testMonthlyPassDayIsGrantedOncePerTrack() {
        let passes = Passes(store: store, rc: rc, economy: economy)
        let now = Date()
        passes.registerLogin(now: now)
        assertGrantsOnce("monthly pass day 1 (free)") { passes.claimMonthly(day: 1, premium: false) }
        XCTAssertNil(passes.claimMonthly(day: 1, premium: true), "premium not bought")

        passes.activateMonthlyPremium(now: now)
        assertGrantsOnce("monthly pass day 1 (premium)") { passes.claimMonthly(day: 1, premium: true) }
        XCTAssertEqual(passes.monthly.freeClaimed, [1])
        XCTAssertEqual(passes.monthly.premiumClaimed, [1])
    }

    // MARK: VIP daily gift

    func testVIPDailyGiftIsGrantedOnce() {
        store.update { s in
            s.vip.productId = ProductID.vipWeekly.rawValue
            s.vip.expiresAt = Date().addingTimeInterval(5 * 86_400)
            s.vip.startedAt = Date()
        }
        XCTAssertTrue(economy.isVIP)
        let now = Date()
        let gems = economy.gems
        assertGrantsOnce("VIP daily gift") { economy.claimVIPDaily(now: now) }
        XCTAssertEqual(economy.gems - gems, economy.vipDailyGems)
        XCTAssertFalse(economy.canClaimVIPDaily)
    }

    // MARK: Museum cash desk

    func testMuseumCashIsCollectedOnce() {
        let museum = Museum(store: store, rc: rc, economy: economy)
        store.update { s in
            s.maxLevel = 40
            s.museum.introDone = true
            s.museum.cash = 12
            s.museum.cashAnchor = Date()
            s.museum.cashDayKey = DayKey.key(for: Date())
        }
        let coins = economy.coins
        XCTAssertEqual(museum.collectCash(), 12)
        let after = snapshot()
        XCTAssertEqual(museum.collectCash(), 0)
        XCTAssertEqual(museum.collectCash(), 0)
        XCTAssertEqual(changedKeys(after, snapshot()), [])
        XCTAssertEqual(economy.coins - coins, 12)
    }

    // MARK: Greenhouse daily seed

    func testGreenhouseDailySeedIsGrantedOnce() {
        store.update { $0.maxLevel = 30 }
        let gh = Greenhouse(store: store, rc: rc, economy: economy)
        gh.nowOverride = Date()
        gh.random = { 0.99 }
        XCTAssertTrue(gh.dailyGiftAvailable)
        assertGrantsOnce("greenhouse daily seed", granted: { (p: GreenhousePlant?) in p != nil }) { gh.claimDailyGift() }
        XCTAssertEqual(store.state.greenhouse.seeds.values.reduce(0, +), 1, "one seed, not two")
    }
}
