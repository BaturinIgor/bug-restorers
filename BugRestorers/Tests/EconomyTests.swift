//
//  EconomyTests.swift
//  BugRestorersTests
//
//  Economy, lives, level rewards, interstitial rules, daily systems, save decoding,
//  race bots and the events schedule. Every test uses an in-memory SaveStore.
//

import XCTest
@testable import BugRestorers

@MainActor
final class EconomyTests: XCTestCase {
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

    // MARK: Start & balances

    func testBootstrapGrantsEconomyStartOnce() {
        economy.bootstrapIfNeeded()
        XCTAssertEqual(economy.coins, 200, "docs/09 9.1 economy_start")
        XCTAssertEqual(economy.lives, 4, "round 9: economy_start lives = lives_max 4")
        for b in BoosterID.legacy { XCTAssertEqual(economy.boosterCount(b), 1) }
        for b in BoosterID.allCases where !BoosterID.legacy.contains(b) { XCTAssertEqual(economy.boosterCount(b), 0) }
        XCTAssertEqual(economy.pendingPackCount(.common), 1)

        economy.bootstrapIfNeeded()
        XCTAssertEqual(economy.coins, 200, "economy_start must be granted only once")
    }

    func testEarnAndSpend() {
        economy.earn(.coins, 100, source: .level)
        XCTAssertTrue(economy.spend(.coins, 60, item: "booster_undo"))
        XCTAssertEqual(economy.coins, 40)
        XCTAssertFalse(economy.spend(.coins, 41, item: "continue"))
        XCTAssertEqual(economy.coins, 40, "failed spend must not change the balance")

        economy.earn(.booster(.magnifier), 2, source: .chest)
        XCTAssertTrue(economy.useBooster(.magnifier, level: 3, moveIndex: 1))
        XCTAssertEqual(economy.boosterCount(.magnifier), 1)

        economy.earn(.stars, 5, source: .album)
        economy.earn(.eventTokens, 3, source: .daily)
        XCTAssertEqual(economy.collectionStars, 5)
        XCTAssertEqual(economy.eventTokens, 3)
    }

    func testChangesArePersistedInState() {
        economy.earn(.coins, 77, source: .other)
        XCTAssertEqual(store.state.coins, 77)
        let data = SaveStore.encode(store.state)
        XCTAssertNotNil(data)
        let decoded = data.flatMap { SaveStore.decode($0) }
        XCTAssertEqual(decoded?.coins, 77)
    }

    func testGrantRewardBundleGoesToPendingPacks() {
        var r = RewardBundle.coins(10) + .pack(.rare, 2) + .booster(.undo, 3)
        r.eventTokens = 4
        economy.grant(r, source: .event)
        XCTAssertEqual(economy.coins, 10)
        XCTAssertEqual(economy.pendingPackCount(.rare), 2)
        XCTAssertEqual(economy.boosterCount(.undo), 3)
        XCTAssertEqual(economy.eventTokens, 4)
        XCTAssertTrue(economy.takePendingPack(.rare))
        XCTAssertEqual(economy.pendingPackCount(.rare), 1)
    }

    func testRewardBundleDecodesSnakeCaseAndMissingKeys() throws {
        let json = #"{"coins":50,"packs":{"single":1},"exclusive_card":true,"unlimited_lives_min":30}"#
        let r = try JSONDecoder().decode(RewardBundle.self, from: Data(json.utf8))
        XCTAssertEqual(r.coins, 50)
        XCTAssertEqual(r.packCount(.single), 1)
        XCTAssertTrue(r.exclusiveCard)
        XCTAssertEqual(r.unlimitedLivesMinutes, 30)
        XCTAssertEqual(r.lives, 0)
        XCTAssertEqual(r.summary, "coins:50,unlimited_min:30,pack_single:1,exclusive_card")
    }

    func testBoosterPricesFromRemoteConfig() {
        // Round 12: every coin price x0.6 (a Net was 12 wins, now ~4 three-star wins).
        XCTAssertEqual(economy.boosterPrice(.ladybug), 270)
        XCTAssertEqual(economy.boosterPrice(.magnifier), 180)
        XCTAssertEqual(economy.boosterPrice(.undo), 180)
        XCTAssertEqual(economy.boosterPrice(.net), 180)
        XCTAssertEqual(economy.boosterPrice(.anthill), 420)
        XCTAssertEqual(economy.boosterPrice(.xray), 300)
        XCTAssertEqual(economy.boosterPrice(.vacuum), 0, "docs/09 2.1: gems only")
        XCTAssertEqual(economy.boosterPrice(.rainbow), 0, "docs/09 2.1: gems only")
        rc.overrides[RCKey.boosterPriceUndo.rawValue] = "150"
        XCTAssertEqual(economy.boosterPrice(.undo), 150)

        economy.earn(.coins, 420, source: .other)
        XCTAssertTrue(economy.buyAndUseBooster(.ladybug, level: 4, moveIndex: 2))
        XCTAssertEqual(economy.coins, 150)
        XCTAssertFalse(economy.buyAndUseBooster(.ladybug, level: 4, moveIndex: 3), "not enough coins")
        XCTAssertFalse(economy.buyAndUseBooster(.rainbow, level: 4, moveIndex: 3), "never for coins")
        XCTAssertTrue(economy.buyAndUseBooster(.undo, level: 4, moveIndex: 3))
        XCTAssertEqual(economy.coins, 0)
        XCTAssertEqual(economy.boosterCount(.ladybug), 0, "bought boosters are used at once, not stocked")
    }

    // MARK: Levels

    func testLevelRewardCoins() {
        // Round 12: 20 + 10 per star (was 10 + 5).
        XCTAssertEqual(economy.levelRewardCoins(stars: 1, hardness: 0), 30)
        XCTAssertEqual(economy.levelRewardCoins(stars: 3, hardness: 0), 50)
        XCTAssertEqual(economy.levelRewardCoins(stars: 3, hardness: 1), 50)
        XCTAssertEqual(economy.levelRewardCoins(stars: 3, hardness: 2), 100, "very hard levels pay x2")
    }

    func testCompleteLevelUpdatesProgressAndGrantsChestOnce() {
        guard let attempt = economy.startLevel(10) else { return XCTFail("needs lives") }
        let r = economy.completeLevel(level: 10, stars: 2, attempt: attempt, durationSec: 90, hardness: 0)
        XCTAssertEqual(economy.maxLevel, 11)
        XCTAssertEqual(economy.stars(forLevel: 10), 2)
        XCTAssertTrue(r.isFirstCompletion)
        XCTAssertNotNil(r.chest)
        XCTAssertEqual(r.levelCoins, 40)
        XCTAssertEqual(economy.coins, 40 + 50, "level_chest: 50 coins + 1 common pack (round 8: no booster)")
        XCTAssertEqual(economy.pendingPackCount(.common), 1)
        XCTAssertEqual(economy.eventTokens, 1)

        let again = economy.completeLevel(level: 10, stars: 3, attempt: 2, durationSec: 80, hardness: 0)
        XCTAssertNil(again.chest, "the chest is granted on the first completion only")
        XCTAssertTrue(again.isNewBestStars)
        XCTAssertEqual(economy.stars(forLevel: 10), 3)
        XCTAssertEqual(economy.maxLevel, 11)
    }

    func testFirstTryStreakAndFailStreak() {
        for level in 1...3 {
            _ = economy.completeLevel(level: level, stars: 3, attempt: 1, durationSec: 60, hardness: 0)
        }
        XCTAssertTrue(economy.streakNetActive)
        economy.earn(.lives, 1, source: .other)
        economy.failLevel(level: 4)
        XCTAssertFalse(economy.streakNetActive)
        XCTAssertEqual(store.state.failStreak, 1)
    }

    func testContinueWithCoins() {
        economy.earn(.coins, 1_000, source: .other)
        XCTAssertTrue(economy.continueWithCoins(level: 5))
        XCTAssertEqual(economy.coins, 100, "continue_cost_coins 900")
        XCTAssertFalse(economy.continueWithCoins(level: 5))
    }

    func testFreeUndosPerLevel() {
        // Same rule as GameSession.defaultFreeUndos: 3 up to level 60, then 1; daily / event (0): 1.
        XCTAssertEqual(Economy.freeUndos(forLevel: 1), 3)
        XCTAssertEqual(Economy.freeUndos(forLevel: 60), 3)
        XCTAssertEqual(Economy.freeUndos(forLevel: 61), 1)
        XCTAssertEqual(Economy.freeUndos(forLevel: 0), 1)
        _ = economy.startLevel(15)
        for _ in 0..<3 { XCTAssertTrue(economy.consumeFreeUndo(level: 15)) }
        XCTAssertFalse(economy.consumeFreeUndo(level: 15))
        _ = economy.startLevel(61)   // a new attempt resets the counter
        XCTAssertTrue(economy.consumeFreeUndo(level: 61))
        XCTAssertFalse(economy.consumeFreeUndo(level: 61))
    }

    // MARK: Lives

    func testLivesRegenMath() {
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        let regen: TimeInterval = 1_800
        var n = LivesRegen.normalize(lives: 2, anchor: t0, now: t0.addingTimeInterval(1_799), max: 5, regenSec: regen)
        XCTAssertEqual(n.lives, 2)
        n = LivesRegen.normalize(lives: 2, anchor: t0, now: t0.addingTimeInterval(3_700), max: 5, regenSec: regen)
        XCTAssertEqual(n.lives, 4)
        XCTAssertEqual(n.anchor, t0.addingTimeInterval(3_600))
        n = LivesRegen.normalize(lives: 2, anchor: t0, now: t0.addingTimeInterval(100_000), max: 5, regenSec: regen)
        XCTAssertEqual(n.lives, 5)
        XCTAssertEqual(LivesRegen.secondsToNext(lives: 4, anchor: t0, now: t0.addingTimeInterval(600), max: 5, regenSec: regen), 1_200)
        XCTAssertNil(LivesRegen.secondsToNext(lives: 5, anchor: t0, now: t0, max: 5, regenSec: regen))
        // Clock moved backwards: no lives gained, and the anchor is not moved back (no extra lives when the
        // clock is restored).
        n = LivesRegen.normalize(lives: 1, anchor: t0, now: t0.addingTimeInterval(-5_000), max: 5, regenSec: regen)
        XCTAssertEqual(n.lives, 1)
        XCTAssertEqual(n.anchor, t0)
    }

    func testLoseLifeAndUnlimitedLives() {
        economy.bootstrapIfNeeded()
        economy.loseLife()
        XCTAssertEqual(economy.lives, 3)
        XCTAssertNotNil(economy.secondsToNextLife())
        economy.addUnlimitedLives(minutes: 60)
        XCTAssertTrue(economy.hasUnlimitedLives)
        economy.loseLife()
        XCTAssertEqual(economy.lives, 3, "no life is lost while unlimited lives are active")
    }

    func testStartLevelWithoutLivesFails() {
        store.update { s in
            s.lives = 0
            s.lifeRegenAnchor = Date()
        }
        XCTAssertNil(economy.startLevel(20))
        economy.addLives(1, method: .ad)
        XCTAssertNotNil(economy.startLevel(20))
    }

    // MARK: Interstitial rules

    func testInterstitialRules() {
        rc.overrides["ads_inter_daily_cap"] = "3"   // off at launch (RC 0); rules tested with a cap
        let ads = AdsService(store: store, rc: rc)
        let now = Date()
        // docs/09 4.3: never in the first session, only after 2 wins in the session.
        store.update { $0.onboarding.sessionNumber = 2 }
        AppSession.shared.winsThisSession = 2
        XCTAssertEqual(ads.interstitialBlockReason(level: 10, afterFail: false, now: now), "min_level")
        XCTAssertEqual(ads.interstitialBlockReason(level: 39, afterFail: false, now: now), "min_level")  // RC default 40
        XCTAssertEqual(ads.interstitialBlockReason(level: 45, afterFail: true, now: now), "after_fail")
        XCTAssertNil(ads.interstitialBlockReason(level: 45, afterFail: false, now: now))

        AppSession.shared.startedAt = now.addingTimeInterval(-30)
        XCTAssertEqual(ads.interstitialBlockReason(level: 45, afterFail: false, now: now), "session_start")
        AppSession.shared.startedAt = now.addingTimeInterval(-3_600)

        store.update { $0.lastInterstitialAt = now.addingTimeInterval(-100) }
        XCTAssertEqual(ads.interstitialBlockReason(level: 45, afterFail: false, now: now), "cooldown")
        store.update { $0.lastInterstitialAt = now.addingTimeInterval(-280) }
        XCTAssertEqual(ads.interstitialBlockReason(level: 45, afterFail: false, now: now), "cooldown")  // RC default 300 s
        store.update { $0.lastInterstitialAt = now.addingTimeInterval(-301) }
        XCTAssertNil(ads.interstitialBlockReason(level: 45, afterFail: false, now: now))

        store.update { $0.purchases.lastPurchaseDate = now.addingTimeInterval(-6 * 86_400) }
        XCTAssertEqual(ads.interstitialBlockReason(level: 45, afterFail: false, now: now), "recent_purchase")
        store.update { $0.purchases.lastPurchaseDate = now.addingTimeInterval(-8 * 86_400) }
        XCTAssertNil(ads.interstitialBlockReason(level: 45, afterFail: false, now: now))

        store.update { $0.purchases.noAds = true }
        XCTAssertEqual(ads.interstitialBlockReason(level: 45, afterFail: false, now: now), "no_ads")
    }

    func testInterstitialRulesV2() {
        rc.overrides["ads_inter_daily_cap"] = "3"   // off at launch (RC 0); rules tested with a cap
        let ads = AdsService(store: store, rc: rc)
        let now = Date()
        store.update { $0.onboarding.sessionNumber = 1 }
        AppSession.shared.winsThisSession = 5
        XCTAssertEqual(ads.interstitialBlockReason(level: 45, afterFail: false, afterBoss: false, now: now), "first_session")
        store.update { $0.onboarding.sessionNumber = 2 }
        XCTAssertNil(ads.interstitialBlockReason(level: 45, afterFail: false, afterBoss: false, now: now))
        XCTAssertEqual(ads.interstitialBlockReason(level: 45, afterFail: false, afterBoss: true, now: now), "after_boss")
        AppSession.shared.winsThisSession = 1
        XCTAssertEqual(ads.interstitialBlockReason(level: 45, afterFail: false, afterBoss: false, now: now), "min_wins")
        AppSession.shared.winsThisSession = 2
        store.update { $0.lastRewardedAt = now.addingTimeInterval(-100) }
        XCTAssertEqual(ads.interstitialBlockReason(level: 45, afterFail: false, afterBoss: false, now: now), "after_rewarded")
        store.update { $0.lastRewardedAt = now.addingTimeInterval(-400) }
        store.update { s in
            s.daily.dayKey = DayKey.key(for: now)
            s.daily.interstitialsToday = 3
        }
        XCTAssertEqual(ads.interstitialBlockReason(level: 45, afterFail: false, afterBoss: false, now: now), "daily_cap")
        // Dec 9: 3+ rewarded videos today -> no interstitials for the rest of the day.
        store.update { s in
            s.daily.interstitialsToday = 0
            s.daily.adsWatchedToday = 2
        }
        XCTAssertNil(ads.interstitialBlockReason(level: 45, afterFail: false, afterBoss: false, now: now))
        store.update { $0.daily.adsWatchedToday = 3 }
        XCTAssertEqual(ads.interstitialBlockReason(level: 45, afterFail: false, afterBoss: false, now: now), "rewarded_viewer")
        AppSession.shared.winsThisSession = 0
    }

    // MARK: Daily systems

    func testDailyRewardCycleAndReset() {
        let daily = DailySystems(store: store, rc: rc, economy: economy)
        let cal = Calendar.current
        let day1 = cal.date(bySettingHour: 12, minute: 0, second: 0, of: Date()) ?? Date()
        daily.nowOverride = day1
        XCTAssertTrue(daily.canClaimDailyReward)
        XCTAssertEqual(daily.claimDailyReward(), daily.rewardCycle[0])
        XCTAssertNil(daily.claimDailyReward(), "only once per day")

        daily.nowOverride = cal.date(byAdding: .day, value: 1, to: day1)
        XCTAssertEqual(daily.rewardCycleDay, 1)
        XCTAssertEqual(daily.claimDailyReward(), daily.rewardCycle[1])

        // Missing a day restarts the cycle.
        daily.nowOverride = cal.date(byAdding: .day, value: 3, to: day1)
        XCTAssertEqual(daily.rewardCycleDay, 0)
    }

    func testDailyRewardStreakMilestones() {
        let daily = DailySystems(store: store, rc: rc, economy: economy)
        let cal = Calendar.current
        let day1 = cal.date(bySettingHour: 12, minute: 0, second: 0, of: Date()) ?? Date()
        XCTAssertEqual(daily.rewardCycle.first?.coins, 100, "daily_reward_cycle coins 100 / 150 / 200 / day-7 chest 300")
        for i in 0..<28 {
            daily.nowOverride = cal.date(byAdding: .day, value: i, to: day1)
            guard let r = daily.claimDailyReward() else { return XCTFail("claim on day \(i + 1)") }
            let base = daily.rewardCycle[i % 7]
            switch i + 1 {
            case 14:
                XCTAssertEqual(r, base + .gems(20) + .pack(.rare), "day 14: +20 gems + rare pack")
                XCTAssertEqual(daily.lastStreakMilestone?.day, 14)
            case 28:
                XCTAssertEqual(r, base + .gems(50) + .pack(.gold), "day 28: +50 gems + gold pack")
                XCTAssertEqual(daily.lastStreakMilestone?.day, 28)
            default:
                XCTAssertEqual(r, base)
                XCTAssertNil(daily.lastStreakMilestone)
            }
        }
    }

    func testReplayCrumbsPayOnlyOnStarGain() {
        guard let a1 = economy.startLevel(7) else { return XCTFail("needs lives") }
        economy.addCrumbCoins(20)
        XCTAssertEqual(economy.coins, 20, "first play: crumbs paid at once")
        _ = economy.completeLevel(level: 7, stars: 2, attempt: a1, durationSec: 60, hardness: 0)

        // Replay that fails: banked crumbs are lost.
        var before = economy.coins
        guard economy.startLevel(7) != nil else { return XCTFail("needs lives") }
        economy.addCrumbCoins(20)
        XCTAssertEqual(economy.coins, before, "replay crumbs are banked")
        economy.failLevel(level: 7)
        XCTAssertEqual(economy.coins, before)

        // Replay without a star gain: nothing.
        guard let a3 = economy.startLevel(7) else { return XCTFail("needs lives") }
        economy.addCrumbCoins(20)
        let same = economy.completeLevel(level: 7, stars: 2, attempt: a3, durationSec: 60, hardness: 0)
        XCTAssertTrue(same.isReplayNoGain)
        XCTAssertEqual(economy.coins, before)

        // Replay that raises the stars: level coins + the banked crumbs.
        guard let a4 = economy.startLevel(7) else { return XCTFail("needs lives") }
        economy.addCrumbCoins(15)
        economy.addCrumbCoins(5)
        let up = economy.completeLevel(level: 7, stars: 3, attempt: a4, durationSec: 60, hardness: 0)
        XCTAssertEqual(economy.coins, before + up.levelCoins + 20)

        // 3 stars: crumbs pay nothing.
        before = economy.coins
        guard economy.startLevel(7) != nil else { return XCTFail("needs lives") }
        economy.addCrumbCoins(20)
        XCTAssertEqual(economy.coins, before, "no crumbs on a 3-star replay")
    }

    func testEventTokensConvertToCoinsWithoutPass() {
        rc.overrides[RCKey.eventsSchedule.rawValue] = "[]"
        let events = LiveEvents(store: store, rc: rc, economy: economy, clock: ServerClock(store: store))
        withExtendedLifetime(events) {
            XCTAssertNil(events.activePass)
            economy.earn(.eventTokens, 3, source: .level)
            XCTAssertEqual(economy.coins, 6, "event_tokens_to_coins 2 per token")
        }
    }

    func testDailyTasksProgressFromSignals() {
        // Round 14: the day's tasks come from a pool (DailyTaskPoolTests); the fixed pair of 1.1 is behind the switch.
        rc.overrides[RCKey.dailyTasksPool.rawValue] = #"{"enabled":false}"#
        let daily = DailySystems(store: store, rc: rc, economy: economy)
        daily.rolloverIfNeeded()
        for level in 1...5 {
            _ = economy.completeLevel(level: level, stars: 1, attempt: 2, durationSec: 30, hardness: 0)
        }
        let win = daily.tasks.first { $0.kind == DailyTaskKind.winLevels.rawValue }
        XCTAssertEqual(win?.isDone, true)
        let tokensBefore = economy.eventTokens
        XCTAssertNotNil(daily.claimTask(DailyTaskKind.winLevels.rawValue))
        XCTAssertEqual(economy.eventTokens, tokensBefore + 6, "RC round 8: 6 tokens + 30 coins per task")
        XCTAssertNil(daily.claimTask(DailyTaskKind.winLevels.rawValue))
    }

    func testAdLadderCountersAndClaims() {
        let daily = DailySystems(store: store, rc: rc, economy: economy)
        daily.rolloverIfNeeded()
        for _ in 0..<3 { daily.registerRewardedView() }
        XCTAssertEqual(daily.adsWatchedToday, 3)
        XCTAssertEqual(daily.claimableLadderSteps.map { $0.step }, [1, 3])
        XCTAssertEqual(daily.claimLadderStep(1)?.coins, 50, "ad ladder step 1: 50 coins (round 10: 30 was not worth a video)")
        XCTAssertEqual(economy.coins, 50)
        XCTAssertNil(daily.claimLadderStep(1))
        XCTAssertNil(daily.claimLadderStep(5), "step 5 is not reached yet")
        // Step 3 is the daily goal chest (docs/09 4.2): 60 coins + a single pack (+50% a booster).
        XCTAssertEqual(daily.adGoal.watched, 3)
        let goal = daily.claimAdGoal()
        XCTAssertEqual(goal?.coins, 21)
        XCTAssertEqual(goal?.packCount(.single), 1)
        XCTAssertNil(goal?.chest)
        XCTAssertTrue(daily.adGoal.claimed)
        XCTAssertNil(daily.claimLadderStep(3))
        XCTAssertEqual(economy.coins, 50 + 21)
        XCTAssertEqual(economy.pendingPackCount(.single), 1)
        XCTAssertEqual(daily.adChestSeals, 3, "every rewarded view adds a seal")
    }

    func testDailyPuzzleSeedIsSameForTheDate() {
        let d = ISODate.parse("2027-02-03T10:00:00Z") ?? Date()
        XCTAssertEqual(DailySystems.dailyPuzzleSeed(for: d), 20_270_203)
    }

    // MARK: Save compatibility

    func testPlayerStateDecodesOldOrPartialSaves() throws {
        let empty = try JSONDecoder().decode(PlayerState.self, from: Data("{}".utf8))
        XCTAssertEqual(empty.coins, 0)
        XCTAssertEqual(empty.maxLevel, 1)
        XCTAssertEqual(empty.settings, PlayerSettings())

        let partial = #"{"coins":123,"maxLevel":7,"settings":{"soundOn":false}}"#
        let s = try JSONDecoder().decode(PlayerState.self, from: Data(partial.utf8))
        XCTAssertEqual(s.coins, 123)
        XCTAssertEqual(s.maxLevel, 7)
        XCTAssertFalse(s.settings.soundOn)
        XCTAssertTrue(s.settings.musicOn)
    }

    // MARK: Remote Config defaults

    func testRemoteConfigFallbacksParse() {
        XCTAssertEqual(rc.int(.livesMax), 4, "round 9: 5 -> 4")
        XCTAssertEqual(rc.int(.livesRegenMin), 30, "round 9: 40 -> 30")
        XCTAssertTrue(rc.bool(.adsContinueFirstAttemptOnly))
        XCTAssertEqual(rc.int(.adsInterMinLevel), 40)
        XCTAssertEqual(rc.int(.adsInterCooldownSec), 300)
        XCTAssertTrue(rc.bool(.speciesBonusEnabled))
        XCTAssertNotNil(rc.date(.albumSeasonEnd))
        XCTAssertNotNil(rc.json(.economyStart, as: RewardBundle.self))
        XCTAssertEqual(rc.json(.adLadder, as: [AdLadderStep].self)?.count, 5)
        XCTAssertEqual(rc.json(.packOdds, as: PackOdds.self)?.rule(.gold).minRarity, 4)
        XCTAssertEqual(rc.json(.offers, as: [OfferDef].self)?.count, 12)
        XCTAssertEqual(rc.json(.offers, as: [OfferDef].self)?.filter { $0.isGemOffer }.count, 2)
        XCTAssertEqual(rc.json(.gemsContinuePrices, as: [Int].self), [45, 89, 139])
        XCTAssertEqual(rc.int(.vipDailyGems), 20)
        XCTAssertEqual(rc.string(.vipDefaultPlan), "vip_yearly")
        XCTAssertEqual(rc.json(.monthlyPassRewards, as: MonthlyPassConfig.self), MonthlyPassConfig.makeDefault(),
                       "RC default table must equal the in-code table")
        XCTAssertEqual(rc.json(.yearAlbum, as: YearAlbumConfig.self), YearAlbumConfig.makeDefault())
        XCTAssertFalse(rc.bool(.analyticsManualAdImpression), "AdMob linked to Firebase logs ad_impression itself")
        XCTAssertEqual(rc.int(.boosterPriceLadybug), 270)
        rc.overrides[RCKey.livesMax.rawValue] = "7"
        XCTAssertEqual(rc.int(.livesMax), 7)
    }

    // MARK: Events & race bots

    func testEventsScheduleParsingAndActivity() {
        let json = #"[{"id":"race_t","type":"race","start":"2027-01-08T00:00:00Z","end":"2027-01-08T06:00:00Z","params":{"goal":20,"players":5,"bot_skill":[0.6,0.8,1.0,1.2]}},{"id":"x","type":"unknown_type","start":"2027-01-08T00:00:00Z","end":"2027-01-09T00:00:00Z"}]"#
        rc.overrides[RCKey.eventsSchedule.rawValue] = json
        let events = LiveEvents(store: store, rc: rc, economy: economy, clock: ServerClock(store: store))
        XCTAssertEqual(events.schedule.count, 1, "unknown event types are ignored")
        events.nowOverride = ISODate.parse("2027-01-08T01:00:00Z")
        XCTAssertEqual(events.activeEvents.map { $0.id }, ["race_t"])
        guard let race = events.activeEvents.first else { return XCTFail("race missing") }
        XCTAssertEqual(race.doubles("bot_skill"), [0.6, 0.8, 1.0, 1.2])
        events.join(race)
        XCTAssertEqual(store.state.race?.bots.count, 4)
        XCTAssertEqual(store.state.race?.goal, 20)
        events.nowOverride = ISODate.parse("2027-01-09T00:00:00Z")
        XCTAssertTrue(events.activeEvents.isEmpty)
    }

    func testRaceBotsAreDeterministic() {
        let a = RaceBots.makeBots(eventId: "race_2027w05", count: 4, skills: [0.6, 0.8, 1.0, 1.2], basePaceSec: 120, goal: 20)
        let b = RaceBots.makeBots(eventId: "race_2027w05", count: 4, skills: [0.6, 0.8, 1.0, 1.2], basePaceSec: 120, goal: 20)
        XCTAssertEqual(a, b)
        XCTAssertEqual(Set(a.map { $0.name }).count, 4, "bot names are unique")
        XCTAssertEqual(RaceBots.names.count, 200)
        XCTAssertEqual(Set(RaceBots.names).count, 200)
        for bot in a {
            for interval in bot.intervals.dropFirst() {
                let base = 120 / bot.skill
                XCTAssertGreaterThanOrEqual(interval, base * 0.7 - 0.001)
                XCTAssertLessThanOrEqual(interval, base * 1.3 + 0.001)
            }
        }
        let start = Date(timeIntervalSince1970: 0)
        let p0 = RaceBots.progress(of: a[0], joinedAt: start, at: start, goal: 20)
        XCTAssertEqual(p0.levels, 0)
        let pEnd = RaceBots.progress(of: a[0], joinedAt: start, at: start.addingTimeInterval(1_000_000), goal: 20)
        XCTAssertEqual(pEnd.levels, 20)
        XCTAssertNotNil(pEnd.finishedAt)
    }

    func testAveragePace() {
        XCTAssertEqual(RaceBots.averagePace(durations: []), 150)
        XCTAssertEqual(RaceBots.averagePace(durations: [60, 60, 60]), 90)
        XCTAssertEqual(RaceBots.averagePace(durations: [5]), 60, "clamped to 60 s minimum")
    }

    func testAnalyticsBuckets() {
        XCTAssertEqual(Analytics.payerType(totalSpent: 0, count: 0), "non_payer")
        XCTAssertEqual(Analytics.payerType(totalSpent: 1.99, count: 1), "minnow")
        XCTAssertEqual(Analytics.payerType(totalSpent: 20, count: 3), "dolphin")
        XCTAssertEqual(Analytics.payerType(totalSpent: 60, count: 9), "whale")
        XCTAssertEqual(Analytics.levelBand(10), "1-10")
        XCTAssertEqual(Analytics.levelBand(150), "101-200")
        XCTAssertEqual(Analytics.levelBand(201), "200+")
        let d = ISODate.parse("2027-02-01T12:00:00Z") ?? Date()
        XCTAssertEqual(Analytics.cohortWeek(d), "2027-W05")
        XCTAssertEqual(AnalyticsEvent.levelComplete(level: 1, attempt: 1, stars: 3, moves: 4, par: 4, durationSec: 30,
                                                    chargesLeft: 1, boostersUsed: 0, continuesUsed: 0, coinsEarned: 50).name,
                       "level_complete")
        let paid = AnalyticsEvent.adRevenuePaid(adSource: "admob", adFormat: "rewarded", adUnitName: "unit",
                                                value: 0.01, currency: "USD", precision: "precise")
        XCTAssertEqual(paid.name, "ad_revenue_paid")
        XCTAssertEqual(paid.params["value"] as? Double, 0.01)
    }

    // MARK: Dec 9 economy pass: boss fail lives, login streak repeat + freeze

    func testBossFailCostsTwoLivesWhenPlayerHasTwo() {
        store.update { $0.lives = 5; $0.lifeRegenAnchor = Date() }
        XCTAssertTrue(economy.isBossLevel(45))
        XCTAssertFalse(economy.isBossLevel(44))
        XCTAssertNotNil(economy.startLevel(45))
        XCTAssertEqual(economy.failLifeCost(level: 45), 2)
        economy.failLevel(level: 45)
        XCTAssertEqual(economy.lives, 3, "boss fail: -2")
        XCTAssertNil(store.state.pendingAttemptLevel)

        XCTAssertNotNil(economy.startLevel(44))
        XCTAssertEqual(economy.failLifeCost(level: 44), 1)
        economy.failLevel(level: 44)
        XCTAssertEqual(economy.lives, 2, "regular fail: -1")

        store.update { $0.lives = 1; $0.lifeRegenAnchor = Date() }
        XCTAssertEqual(economy.failLifeCost(level: 45), 1, "only 1 life: a boss fail takes 1")
        XCTAssertNotNil(economy.startLevel(45))
        economy.failLevel(level: 45)
        XCTAssertEqual(economy.lives, 0)
    }

    func testKilledBossAttemptIsChargedLikeAFail() {
        store.update { $0.lives = 4; $0.lifeRegenAnchor = Date() }
        XCTAssertNotNil(economy.startLevel(45))
        XCTAssertEqual(store.state.pendingAttemptLevel, 45)
        economy.settlePendingAttemptOnLaunch()
        XCTAssertEqual(economy.lives, 2, "force-quit mid-boss never costs less than a boss fail")
        XCTAssertNil(store.state.pendingAttemptLevel)
        economy.settlePendingAttemptOnLaunch()
        XCTAssertEqual(economy.lives, 2, "settled once")

        XCTAssertNotNil(economy.startLevel(7))
        economy.settlePendingAttemptOnLaunch()
        XCTAssertEqual(economy.lives, 1, "regular level: -1")
    }

    func testBossFailUnderUnlimitedLivesTakesNothing() {
        store.update { $0.lives = 5; $0.lifeRegenAnchor = Date() }
        economy.addUnlimitedLives(minutes: 30)
        XCTAssertNotNil(economy.startLevel(45))
        economy.failLevel(level: 45)
        XCTAssertEqual(economy.lives, 5)
    }

    func testStreakMilestonesRepeatEvery28Days() {
        XCTAssertNil(DailySystems.streakMilestone(forDay: 0))
        XCTAssertNil(DailySystems.streakMilestone(forDay: 13))
        XCTAssertEqual(DailySystems.streakMilestone(forDay: 14), RewardBundle.gems(20) + .pack(.rare))
        XCTAssertEqual(DailySystems.streakMilestone(forDay: 28), RewardBundle.gems(50) + .pack(.gold))
        XCTAssertEqual(DailySystems.streakMilestone(forDay: 42), DailySystems.streakMilestone(forDay: 14))
        XCTAssertEqual(DailySystems.streakMilestone(forDay: 56), DailySystems.streakMilestone(forDay: 28))
        XCTAssertEqual(DailySystems.streakMilestone(forDay: 70), DailySystems.streakMilestone(forDay: 14))
        XCTAssertNil(DailySystems.streakMilestone(forDay: 29))
        XCTAssertNil(DailySystems.streakMilestone(forDay: 43))

        let daily = DailySystems(store: store, rc: rc, economy: economy)
        let cal = Calendar.current
        let day1 = cal.date(bySettingHour: 12, minute: 0, second: 0, of: Date()) ?? Date()
        var milestoneDays: [Int] = []
        for i in 0..<56 {
            daily.nowOverride = cal.date(byAdding: .day, value: i, to: day1)
            guard daily.claimDailyReward() != nil else { return XCTFail("claim on day \(i + 1)") }
            if let m = daily.lastStreakMilestone { milestoneDays.append(m.day) }
        }
        XCTAssertEqual(milestoneDays, [14, 28, 42, 56])
    }

    func testStreakFreezeKeepsTheStreakForGems() {
        let daily = DailySystems(store: store, rc: rc, economy: economy)
        let cal = Calendar.current
        let day1 = cal.date(bySettingHour: 12, minute: 0, second: 0, of: Date()) ?? Date()
        for i in 0..<5 {
            daily.nowOverride = cal.date(byAdding: .day, value: i, to: day1)
            XCTAssertNotNil(daily.claimDailyReward())
        }
        XCTAssertEqual(store.state.daily.rewardStreak, 5)
        // Day 6 missed; day 7 without gems: no freeze.
        daily.nowOverride = cal.date(byAdding: .day, value: 6, to: day1)
        store.update { $0.gems = 19 }
        XCTAssertFalse(daily.canFreezeStreak)
        XCTAssertFalse(daily.freezeStreak())
        store.update { $0.gems = 25 }
        XCTAssertTrue(daily.canFreezeStreak)
        XCTAssertTrue(daily.freezeStreak())
        XCTAssertEqual(economy.gems, 5, "costs 20 gems")
        XCTAssertFalse(daily.canFreezeStreak, "once")
        XCTAssertEqual(daily.rewardCycleDay, 5, "the cycle continues")
        XCTAssertNotNil(daily.claimDailyReward())
        XCTAssertEqual(store.state.daily.rewardStreak, 6, "streak kept")
        XCTAssertFalse(daily.canFreezeStreak, "already claimed today")

        // Two days missed: no freeze.
        daily.nowOverride = cal.date(byAdding: .day, value: 9, to: day1)
        store.update { $0.gems = 100 }
        XCTAssertFalse(daily.canFreezeStreak)
        XCTAssertNotNil(daily.claimDailyReward())
        XCTAssertEqual(store.state.daily.rewardStreak, 1)
    }
}
