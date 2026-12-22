//
//  ClaimJuiceTests.swift
//  BugRestorersTests
//
//  Round 14 (meta screens): the double-tap guard of the "Claim" buttons, "Claim all" for the daily tasks, the
//  season pass and the monthly pass (one grant per reward, whatever is tapped twice), the pure parts of the
//  claim burst, the real key count of a task reward, the first-time reward toast bookkeeping, the single
//  pulsing hero of the Today hub and the event art rules (own medallion / banner first, the winter theme last).
//  Nothing here reads today's date: every clock is injected.
//

import XCTest
@testable import BugRestorers

@MainActor
final class ClaimJuiceTests: XCTestCase {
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

    // MARK: Double tap guard

    func testGuardRefusesSecondTapWithinCooldown() {
        var g = ClaimGuard(cooldown: 0.6)
        XCTAssertTrue(g.begin("task:win", group: "tasks", now: 100))
        XCTAssertFalse(g.begin("task:win", group: "tasks", now: 100.05), "double tap")
        XCTAssertFalse(g.begin("task:win", group: "tasks", now: 100.59))
        XCTAssertTrue(g.begin("task:win", group: "tasks", now: 100.61), "a new tap after the cooldown")
    }

    func testGuardKeysAndGroupsAreIndependent() {
        var g = ClaimGuard(cooldown: 0.6)
        XCTAssertTrue(g.begin("free_1", group: "pass:a", now: 10))
        XCTAssertTrue(g.begin("free_2", group: "pass:a", now: 10.1), "another tile right away")
        XCTAssertTrue(g.begin("free_1", group: "pass:b", now: 10.1), "the same key of another screen")
        XCTAssertFalse(g.begin("free_2", group: "pass:a", now: 10.2))
    }

    func testClaimAllLocksItsGroup() {
        var g = ClaimGuard(cooldown: 0.6)
        XCTAssertTrue(g.beginAll(group: "tasks", now: 50))
        XCTAssertFalse(g.beginAll(group: "tasks", now: 50.1), "double tap on Claim all")
        XCTAssertFalse(g.begin("task:win", group: "tasks", now: 50.2), "a tile tapped right after Claim all")
        XCTAssertTrue(g.begin("chest", group: "monthly_pass", now: 50.2), "other groups stay open")
        XCTAssertTrue(g.begin("task:win", group: "tasks", now: 50.7))
        XCTAssertTrue(g.beginAll(group: "tasks", now: 51.4))
    }

    func testGuardSurvivesClockGoingBack() {
        var g = ClaimGuard(cooldown: 0.6)
        XCTAssertTrue(g.begin("k", now: 1_000))
        XCTAssertTrue(g.begin("k", now: 5), "an earlier time must not lock the button")
    }

    // MARK: Daily tasks

    private func makeDaily() -> DailySystems {
        let daily = DailySystems(store: store, rc: rc, economy: economy)
        daily.nowOverride = ISODate.parse("2035-03-10T12:00:00Z")
        daily.rolloverIfNeeded()
        return daily
    }

    private func finishTasks(_ count: Int) {
        store.update { s in
            for i in s.daily.tasks.indices.prefix(count) { s.daily.tasks[i].progress = s.daily.tasks[i].target }
        }
    }

    func testDoubleTapOnATaskGrantsOnce() throws {
        let daily = makeDaily()
        finishTasks(1)
        let task = try XCTUnwrap(ClaimAll.readyTasks(daily).first)
        let coinsBefore = economy.coins
        let tokensBefore = economy.eventTokens
        // The two layers of a double tap: the gate, then the model.
        var gate = ClaimGuard()
        var grants = 0
        for tap in 0..<2 {
            guard gate.begin("task:" + task.id, group: "tasks", now: 10 + Double(tap) * 0.05) else { continue }
            if daily.claimTask(task.id) != nil { grants += 1 }
        }
        XCTAssertEqual(grants, 1)
        XCTAssertNil(daily.claimTask(task.id), "the model alone refuses a second grant too")
        XCTAssertEqual(economy.coins - coinsBefore, task.rewardCoins)
        XCTAssertEqual(economy.eventTokens - tokensBefore, task.rewardTokens)
    }

    func testClaimAllTasksGrantsEveryReadyTaskOnce() {
        let daily = makeDaily()
        let total = daily.tasks.count
        XCTAssertGreaterThanOrEqual(total, 2)
        finishTasks(total)
        let ready = ClaimAll.readyTasks(daily)
        XCTAssertEqual(ready.count, total)
        let coinsBefore = economy.coins
        let tokensBefore = economy.eventTokens

        let claimed = ClaimAll.claimTasks(daily)
        XCTAssertEqual(claimed.map(\.key), ready.map(\.id), "one entry per tile, in the order shown")
        let sum = ClaimAll.total(claimed)
        XCTAssertEqual(sum.coins, ready.reduce(0) { $0 + $1.rewardCoins })
        XCTAssertEqual(sum.eventTokens, ready.reduce(0) { $0 + $1.rewardTokens })
        XCTAssertEqual(economy.coins - coinsBefore, sum.coins)
        XCTAssertEqual(economy.eventTokens - tokensBefore, sum.eventTokens)

        XCTAssertTrue(ClaimAll.claimTasks(daily).isEmpty, "a second Claim all grants nothing")
        XCTAssertTrue(ClaimAll.readyTasks(daily).isEmpty)
        XCTAssertEqual(economy.coins - coinsBefore, sum.coins)

        XCTAssertTrue(daily.canClaimTasksBonus)
        XCTAssertNotNil(daily.claimTasksBonus())
        XCTAssertNil(daily.claimTasksBonus(), "the bonus chest opens once")
    }

    func testClaimAllSkipsUnfinishedTasks() {
        let daily = makeDaily()
        finishTasks(1)
        XCTAssertEqual(ClaimAll.readyTasks(daily).count, 1)
        XCTAssertEqual(ClaimAll.claimTasks(daily).count, 1)
        XCTAssertFalse(daily.canClaimTasksBonus)
    }

    func testDailyRewardClaimsOncePerDay() {
        let daily = makeDaily()
        XCTAssertTrue(daily.canClaimDailyReward)
        XCTAssertNotNil(daily.claimDailyReward())
        XCTAssertNil(daily.claimDailyReward(), "double tap")
        XCTAssertFalse(daily.canClaimDailyReward)
    }

    // MARK: Season pass

    private func makePass() -> (LiveEvents, LiveEventDef) {
        let json = #"[{"id":"pass_c","type":"pass","start":"2027-02-01T00:00:00Z","end":"2027-02-15T00:00:00Z","params":{"steps":30,"tokens_per_step":3}}]"#
        rc.overrides[RCKey.eventsSchedule.rawValue] = json
        let events = LiveEvents(store: store, rc: rc, economy: economy, clock: ServerClock(store: store))
        events.nowOverride = ISODate.parse("2027-02-02T10:00:00Z")
        return (events, events.activePass!)
    }

    func testClaimAllPassStepsOncePerStepAndTrack() {
        let (events, pass) = makePass()
        let tracks = ["free", "gold"]
        XCTAssertTrue(ClaimAll.readyPassCells(events, pass, tracks: tracks).isEmpty, "nothing reached yet")
        economy.earn(.eventTokens, 9, source: .level)
        XCTAssertEqual(events.progressValue(for: pass), 3)

        let ready = ClaimAll.readyPassCells(events, pass, tracks: tracks)
        XCTAssertEqual(ready, [1, 2, 3].map { ClaimAll.PassCell(track: "free", step: $0) }, "gold is not bought")
        let claimed = ClaimAll.claimPass(events, pass, tracks: tracks)
        XCTAssertEqual(claimed.map(\.key), ["free_1", "free_2", "free_3"])
        XCTAssertTrue(ClaimAll.claimPass(events, pass, tracks: tracks).isEmpty, "a second Claim all grants nothing")
        XCTAssertNil(events.claimPassStep(pass, step: 2, track: "free"), "a tile tapped after Claim all")

        XCTAssertTrue(events.activatePassGold())
        let gold = ClaimAll.readyPassCells(events, pass, tracks: tracks)
        XCTAssertEqual(gold, [1, 2, 3].map { ClaimAll.PassCell(track: "gold", step: $0) })
        XCTAssertEqual(ClaimAll.readyPassCells(events, pass, tracks: ["free"]), [], "only the tracks shown")
        // One tile by hand, the rest with Claim all.
        XCTAssertNotNil(events.claimPassStep(pass, step: 1, track: "gold"))
        XCTAssertEqual(ClaimAll.claimPass(events, pass, tracks: tracks).map(\.key), ["gold_2", "gold_3"])
        XCTAssertTrue(ClaimAll.readyPassCells(events, pass, tracks: tracks).isEmpty)
    }

    func testClaimAllPassTotalMatchesTheTiers() {
        let (events, pass) = makePass()
        economy.earn(.eventTokens, 6, source: .level)
        let tiers = events.tiers(for: pass)
        let expected = ["free_1", "free_2"].compactMap { id in tiers.first { $0.id == id }?.reward }
            .reduce(RewardBundle.empty, +)
        let claimed = ClaimAll.claimPass(events, pass, tracks: ["free", "gold"])
        XCTAssertEqual(ClaimAll.total(claimed), expected)
    }

    // MARK: Monthly pass

    func testClaimAllMonthlyDaysOnce() {
        let passes = Passes(store: store, rc: rc, economy: economy)
        let d0 = ISODate.parse("2027-03-01T12:00:00Z") ?? Date(timeIntervalSince1970: 1_800_000_000)
        for i in 0..<3 { passes.registerLogin(now: d0.addingTimeInterval(Double(i) * 86_400)) }
        XCTAssertEqual(passes.monthly.loginDays, 3)

        XCTAssertEqual(ClaimAll.readyMonthly(passes), [1, 2, 3].map { ClaimAll.MonthlyCell(day: $0, premium: false) })
        let claimed = ClaimAll.claimMonthly(passes)
        XCTAssertEqual(claimed.map(\.key), ["free_1", "free_2", "free_3"])
        XCTAssertEqual(ClaimAll.total(claimed),
                       (1...3).map { passes.monthlyConfig.reward(day: $0, premium: false) }.reduce(RewardBundle.empty, +))
        XCTAssertTrue(ClaimAll.claimMonthly(passes).isEmpty, "a second Claim all grants nothing")
        XCTAssertNil(passes.claimMonthly(day: 1, premium: false), "double tap on a tile")

        passes.activateMonthlyPremium(now: d0.addingTimeInterval(2 * 86_400))
        XCTAssertEqual(ClaimAll.readyMonthly(passes), [1, 2, 3].map { ClaimAll.MonthlyCell(day: $0, premium: true) })
        XCTAssertEqual(ClaimAll.monthlyKey(day: 2, premium: true), "premium_2")
        XCTAssertEqual(ClaimAll.claimMonthly(passes).count, 3)
        XCTAssertTrue(ClaimAll.readyMonthly(passes).isEmpty)
    }

    // MARK: Claim all: sound and burst (pure)

    func testClaimAllPitchStartsASemitoneUpAndClimbs() {
        XCTAssertEqual(ClaimAllPlan.pitchSteps(count: 0), [])
        XCTAssertEqual(ClaimAllPlan.pitchSteps(count: 2), [2, 3], "step 1 is the usual note: Claim all starts above it")
        XCTAssertEqual(ClaimAllPlan.pitchSteps(count: 3), [2, 3, 4])
        let many = ClaimAllPlan.pitchSteps(count: 40)
        XCTAssertEqual(many.count, 6, "never a long run of pops")
        XCTAssertEqual(many, many.sorted())
        XCTAssertLessThanOrEqual(many.max() ?? 0, 9)
    }

    func testBurstSpritePlan() {
        XCTAssertTrue(ClaimSprites.plan(coins: 0, gems: 0, tokens: 0, tokenArt: nil, others: []).isEmpty)
        let coins = ClaimSprites.plan(coins: 30, gems: 0, tokens: 0, tokenArt: nil, others: [])
        XCTAssertEqual(coins.count, 3)
        XCTAssertTrue(coins.allSatisfy { $0.kind == .coin && $0.art == "it_coin" })
        XCTAssertEqual(ClaimSprites.coinCount(1_000), 5)
        XCTAssertEqual(ClaimSprites.gemCount(5), 2)

        // Keys only with their painted art; never more than three.
        XCTAssertTrue(ClaimSprites.plan(coins: 0, gems: 0, tokens: 6, tokenArt: nil, others: []).isEmpty)
        let keys = ClaimSprites.plan(coins: 30, gems: 0, tokens: 6, tokenArt: "token_snow_1", others: [])
        XCTAssertEqual(keys.filter { $0.kind == .token }.count, 3)
        XCTAssertEqual(keys.filter { $0.kind == .token }.first?.art, "token_snow_1")

        let big = ClaimSprites.plan(coins: 5_000, gems: 500, tokens: 60, tokenArt: "token_snow_1",
                                    others: ["a", "b", "c", "d"])
        XCTAssertEqual(big.filter { $0.kind == .other }.map(\.art), ["a", "b"], "at most two other items")
        XCTAssertLessThanOrEqual(big.count, 14)
    }

    func testBurstMathStartsAtTheTileAndEnds() throws {
        let from = CGPoint(x: 100, y: 400)
        let to = CGPoint(x: 300, y: 40)
        XCTAssertNil(ClaimBurstMath.state(index: 0, count: 4, seed: 1, t: -0.1, from: from, to: to))
        let start = try XCTUnwrap(ClaimBurstMath.state(index: 0, count: 4, seed: 1, t: 0, from: from, to: to))
        XCTAssertEqual(start.point.x, from.x, accuracy: 0.5)
        XCTAssertEqual(start.point.y, from.y, accuracy: 0.5)

        // Flying: just before its landing the sprite is at the target; after it, gone.
        for j in 0..<4 {
            let land = ClaimBurstMath.landing(j)
            let last = try XCTUnwrap(ClaimBurstMath.state(index: j, count: 4, seed: 1, t: land - 0.001, from: from, to: to))
            XCTAssertEqual(last.point.x, to.x, accuracy: 3)
            XCTAssertEqual(last.point.y, to.y, accuracy: 3)
            XCTAssertNil(ClaimBurstMath.state(index: j, count: 4, seed: 1, t: land + 0.001, from: from, to: to))
        }
        XCTAssertEqual(ClaimBurstMath.duration(count: 4, flies: true), ClaimBurstMath.landing(3), accuracy: 0.0001)

        // No target: the sprite pops above the tile and fades there.
        let hang = try XCTUnwrap(ClaimBurstMath.state(index: 1, count: 3, seed: 7, t: ClaimBurstMath.pop + 0.01,
                                                      from: from, to: nil))
        XCTAssertLessThan(hang.point.y, from.y, "the fan opens upwards")
        let end = ClaimBurstMath.duration(count: 3, flies: false)
        XCTAssertNil(ClaimBurstMath.state(index: 1, count: 3, seed: 7, t: end + 0.001, from: from, to: nil))
        XCTAssertLessThan(end, 1.0, "a claim burst is short")
    }

    // MARK: Pass keys: one icon, the real number

    func testTaskRewardShowsTheRealKeyCount() {
        XCTAssertEqual(DailyTaskRewardLabel.keyText(6), "+6", "a task gives 6 keys, not \"+1\" pass step")
        XCTAssertEqual(DailyTaskRewardLabel.keyText(1), "+1")
        XCTAssertEqual(DailyTaskRewardLabel.keyText(-3), "+0")
        XCTAssertEqual(DailyTaskRewardLabel.coinTotal(coins: 30, tokens: 6, passRunning: true, rate: 2), 30)
        XCTAssertEqual(DailyTaskRewardLabel.coinTotal(coins: 30, tokens: 6, passRunning: false, rate: 2), 42,
                       "no pass: the keys are paid out as coins")
        XCTAssertEqual(DailyTaskRewardLabel.coinTotal(coins: 0, tokens: 6, passRunning: false, rate: -1), 0)
    }

    // MARK: First-time reward toast

    func testFirstSeenExplainsEachNewKindOnce() throws {
        let suite = "claim_juice_tests_first_seen"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let seen = RewardFirstSeen(defaults: defaults)

        XCTAssertNil(seen.firstNew(in: ["coins", "gems", "lives"]), "nobody needs coins explained")
        XCTAssertEqual(seen.firstNew(in: ["coins", "pack_gold", "tokens"]), "tokens", "the least obvious kind first")
        XCTAssertEqual(seen.firstNew(in: ["coins", "pack_gold", "tokens"]), "pack", "the other new kind with the next claim")
        XCTAssertNil(seen.firstNew(in: ["coins", "pack_rare", "tokens"]), "every pack is one kind")
        XCTAssertEqual(seen.firstNew(in: ["booster_hammer"]), "booster")
        XCTAssertNil(seen.firstNew(in: ["booster_random"]))
        XCTAssertEqual(seen.seen, ["booster", "pack", "tokens"])
        XCTAssertEqual(RewardInfo.kind(of: "pack_gold"), "pack")
        XCTAssertEqual(RewardInfo.kind(of: "stars"), "stars")
    }

    // MARK: Today hub: one pulse

    func testTodayHeroIsTheFirstReadyThing() {
        XCTAssertNil(TodayHero.pick(reward: false, tasks: false, parcel: false, cash: false, ladder: false,
                                    adGoal: false, adChest: false))
        XCTAssertEqual(TodayHero.pick(reward: true, tasks: true, parcel: true, cash: true, ladder: true,
                                      adGoal: true, adChest: true), .reward)
        XCTAssertEqual(TodayHero.pick(reward: false, tasks: true, parcel: true, cash: false, ladder: true,
                                      adGoal: false, adChest: false), .tasks)
        XCTAssertEqual(TodayHero.pick(reward: false, tasks: false, parcel: false, cash: false, ladder: false,
                                      adGoal: true, adChest: true), .adGoal)
    }

    // MARK: Events tab: own art first

    private func event(_ type: LiveEventType, theme: String? = nil) -> LiveEventDef {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        return LiveEventDef(id: "e_\(type.rawValue)", type: type.rawValue, start: start,
                            end: start.addingTimeInterval(86_400),
                            params: theme.map { ["theme": JSONValue.string($0)] } ?? [:])
    }

    func testWinterThemeKeepsEveryEventsOwnArt() {
        let winter = EventCalendar.winterTheme
        let own: [(LiveEventType, String)] = [(.race, "ev_race"), (.pass, "ev_pass"), (.double, "ev_double"),
                                              (.merge, "ev_merge"), (.dig, "ev_dig"), (.board, "ev_board")]
        for (kind, art) in own {
            let e = event(kind, theme: winter)
            XCTAssertTrue(EventArt.isWinter(e))
            XCTAssertEqual(EventArt.medallionCandidates(e).first, art, "\(kind): its own medallion first")
            XCTAssertEqual(EventArt.medallionCandidates(e).last, "ev_winter", "the theme medallion only as the last resort")
            XCTAssertFalse(EventArt.bannerCandidates(e).contains("banner_winter_tale"), "the theme never lends its banner")
            XCTAssertEqual(EventArt.themeAccentCandidates(e).first, "winter_wreath")
        }
        XCTAssertEqual(EventArt.bannerCandidates(event(.merge, theme: winter)), ["banner_merge"])
        XCTAssertEqual(EventArt.bannerCandidates(event(.race, theme: winter)), [])
        XCTAssertEqual(EventArt.bannerCandidates(event(.pass, theme: winter)), [])

        // No theme: no accent, no winter art at all.
        let plain = event(.race)
        XCTAssertEqual(EventArt.medallionCandidates(plain), ["ev_race"])
        XCTAssertTrue(EventArt.themeAccentCandidates(plain).isEmpty)
        XCTAssertNil(EventArt.themeBackdropName(plain))
        // The Valentine board keeps its heart.
        XCTAssertEqual(EventArt.medallionCandidates(event(.board, theme: BoardRules.valentineTheme)).first, "ev_valentine")
    }

    func testEventArtWithTheShippedPictures() {
        let winter = EventCalendar.winterTheme
        let race = event(.race, theme: winter)
        let merge = event(.merge, theme: winter)
        let double = event(.double, theme: winter)
        // The pictures ship in the app bundle; skip quietly if a test host runs without them.
        guard UIKitArt.has("ev_race"), UIKitArt.has("ev_double"), UIKitArt.has("banner_merge") else { return }
        XCTAssertEqual(EventArt.medallionName(race), "ev_race")
        XCTAssertEqual(EventArt.medallionName(double), "ev_double")
        XCTAssertEqual(EventArt.medallionName(LiveEventType.double), "ev_double")
        XCTAssertNil(EventArt.bannerName(race))
        XCTAssertEqual(EventArt.bannerName(merge), "banner_merge")
        XCTAssertEqual(EventArt.hero(of: [race, double, merge])?.id, merge.id, "the event with its own banner is the hero")
        XCTAssertEqual(EventArt.hero(of: [race, double])?.id, race.id)
        XCTAssertNil(EventArt.hero(of: []))
    }

    func testDoubleCardsCardOpensThePacksTab() {
        XCTAssertEqual(ShopTab.initial(for: EventArt.doublePacksSource), .packs)
        // The older sources keep their tabs.
        XCTAssertEqual(ShopTab.initial(for: "pass_gems"), .gems)
        XCTAssertEqual(ShopTab.initial(for: "lives_empty"), .coins)
        XCTAssertEqual(ShopTab.initial(for: "events_pass"), .passes)
    }
}
