//
//  LiveOpsR14Tests.swift
//  BugRestorersTests
//
//  Round 14, late-game economy behind Remote Config: level coins and the level chest grow per 100 levels,
//  the luxury decor price has a ceiling, the plain Fame steps grow, the "hall opened" reward (every third hall
//  adds a gold pack) is granted once when its scene closes, wing rooms cost 56 stars, the daily puzzle opens on
//  level 25 with junior tiers. Plus the home badge budget, the pass in seasonal weeks and the New Year "double"
//  through `events_schedule`. Every date here is a fixed ISO string.
//

import XCTest
@testable import BugRestorers

@MainActor
final class LiveOpsR14Tests: XCTestCase {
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

    private func date(_ s: String) -> Date { ISODate.parse(s) ?? Date(timeIntervalSince1970: 0) }

    private func object(_ json: String) -> RCObject {
        ((try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? RCObject) ?? [:]
    }

    // MARK: Level coins and the level chest

    func testSteppedGrowthFormula() {
        XCTAssertEqual(Economy.steppedGrowth(level: 1, per100: 3, cap: 30), 0)
        XCTAssertEqual(Economy.steppedGrowth(level: 99, per100: 3, cap: 30), 0)
        XCTAssertEqual(Economy.steppedGrowth(level: 100, per100: 3, cap: 30), 3)
        XCTAssertEqual(Economy.steppedGrowth(level: 199, per100: 3, cap: 30), 3)
        XCTAssertEqual(Economy.steppedGrowth(level: 250, per100: 3, cap: 30), 6)
        XCTAssertEqual(Economy.steppedGrowth(level: 1000, per100: 3, cap: 30), 30)
        XCTAssertEqual(Economy.steppedGrowth(level: 5000, per100: 3, cap: 30), 30, "never above the cap")
        XCTAssertEqual(Economy.steppedGrowth(level: 500, per100: 0, cap: 30), 0)
        XCTAssertEqual(Economy.steppedGrowth(level: 500, per100: 3, cap: 0), 0, "no cap in the config = no growth")
        XCTAssertEqual(Economy.steppedGrowth(level: 500, per100: -5, cap: 30), 0)
        var last = 0
        for level in stride(from: 1, through: 1500, by: 7) {
            let g = Economy.steppedGrowth(level: level, per100: 3, cap: 30)
            XCTAssertGreaterThanOrEqual(g, last, "never falls with the level")
            last = g
        }
    }

    func testLevelCoinsGrowPer100LevelsAndStayFlatAfterMultipliers() {
        XCTAssertEqual(rc.object(.rewardLevelCoinsGrowth).int("per_100_levels", 0), 3)
        XCTAssertEqual(rc.object(.rewardLevelCoinsGrowth).int("max", 0), 30)
        XCTAssertEqual(economy.levelCoinsGrowth(level: 50), 0)
        XCTAssertEqual(economy.levelCoinsGrowth(level: 310), 9)
        // The first 99 levels pay exactly what they paid in 1.1.
        XCTAssertEqual(economy.completeLevel(level: 7, stars: 3, attempt: 1, durationSec: 30, hardness: 0).levelCoins, 50)
        // Level 310 is neither a boss nor very hard: 20 + 3 x 10 + 9.
        XCTAssertFalse(economy.isBossLevel(310))
        XCTAssertEqual(economy.completeLevel(level: 310, stars: 3, attempt: 1, durationSec: 30, hardness: 0).levelCoins, 59)
        // Very hard x2: the growth is added after the multiplier (100 + 9, not 118).
        XCTAssertEqual(economy.completeLevel(level: 311, stars: 3, attempt: 1, durationSec: 30, hardness: 2).levelCoins, 109)
        // Boss first win: base x boss_coins_mult + the flat growth.
        XCTAssertTrue(economy.isBossLevel(300))
        let mult = max(1, rc.int(.bossCoinsMult))
        XCTAssertEqual(economy.completeLevel(level: 300, stars: 3, attempt: 1, durationSec: 30, hardness: 0).levelCoins,
                       50 * mult + 9)
        // Kill switch.
        rc.overrides[RCKey.rewardLevelCoinsGrowth.rawValue] = #"{"per_100_levels":0,"max":0}"#
        XCTAssertEqual(economy.completeLevel(level: 312, stars: 3, attempt: 1, durationSec: 30, hardness: 0).levelCoins, 50)
    }

    func testLevelChestCoinsGrowPer100Levels() {
        XCTAssertEqual(economy.chestReward(forLevel: 10)?.coins, 50)
        XCTAssertEqual(economy.chestReward(forLevel: 90)?.coins, 50)
        XCTAssertEqual(economy.chestReward(forLevel: 100)?.coins, 60)
        XCTAssertEqual(economy.chestReward(forLevel: 250)?.coins, 70)
        XCTAssertEqual(economy.chestReward(forLevel: 1000)?.coins, 150)
        XCTAssertEqual(economy.chestReward(forLevel: 3000)?.coins, 150, "at most +100")
        XCTAssertNil(economy.chestReward(forLevel: 255))
        XCTAssertEqual(economy.chestReward(forLevel: 250)?.packCount(.common), 1, "the pack does not change")
        // A config without the growth fields (the console value of 1.1.0) keeps the flat 50.
        rc.overrides[RCKey.levelChest.rawValue] = #"{"every":10,"coins":50,"boosters":0,"packs":{"common":1}}"#
        XCTAssertEqual(economy.chestReward(forLevel: 1000)?.coins, 50)
    }

    // MARK: Luxury decor

    func testLuxuryDecorPriceHasACeiling() {
        XCTAssertEqual(Museum.luxuryPrice(base: 600, perLevel: 6, cap: 2400, level: 4), 624)
        XCTAssertEqual(Museum.luxuryPrice(base: 600, perLevel: 6, cap: 2400, level: 299), 2394)
        XCTAssertEqual(Museum.luxuryPrice(base: 600, perLevel: 6, cap: 2400, level: 300), 2400)
        XCTAssertEqual(Museum.luxuryPrice(base: 600, perLevel: 6, cap: 2400, level: 900), 2400)
        XCTAssertEqual(Museum.luxuryPrice(base: 600, perLevel: 6, cap: 0, level: 900), 6000, "0 = no ceiling (1.1)")
        XCTAssertEqual(Museum.luxuryPrice(base: 600, perLevel: 6, cap: 100, level: 50), 600, "a ceiling below the base is the base")
        XCTAssertEqual(Museum.luxuryPrice(base: 600, perLevel: 6, cap: 2400, level: -3), 600)

        let museum = Museum(store: store, rc: rc, economy: economy)
        store.update { $0.maxLevel = 4 }
        XCTAssertEqual(museum.luxuryPrice(), 624, "early prices are the same as in 1.1")
        store.update { $0.maxLevel = 500 }
        XCTAssertEqual(museum.luxuryPrice(), 2400, "was 3 600 on level 500")
        store.update { $0.maxLevel = 999 }
        XCTAssertEqual(museum.luxuryPrice(), 2400)
    }

    // MARK: Fame steps

    func testFameStepsGrowWithTheLevel() {
        // Without the key: the flat rule of 1.1.
        XCTAssertEqual(MuseumFame.reward(for: 2).coins, 60)
        XCTAssertEqual(MuseumFame.reward(for: 22).coins, 160)
        XCTAssertEqual(MuseumFame.reward(for: 11), RewardBundle.gems(5) + .coins(50))
        XCTAssertEqual(FameStepCoins(object("{}")), FameStepCoins())

        let steps = FameStepCoins(rc.object(.fameStepCoins))
        XCTAssertEqual(steps, FameStepCoins(base: 50, perLevel: 10, gemStepPerLevel: 5))
        XCTAssertEqual(MuseumFame.reward(for: 2, steps: steps).coins, 70)
        XCTAssertEqual(MuseumFame.reward(for: 22, steps: steps).coins, 270)
        XCTAssertEqual(MuseumFame.reward(for: 11, steps: steps), RewardBundle.gems(5) + .coins(105),
                       "the step after the big level 10 no longer reads as nothing")
        XCTAssertEqual(MuseumFame.reward(for: 47, steps: steps), RewardBundle.gems(5) + .coins(285))
        // The big steps are untouched.
        XCTAssertEqual(MuseumFame.reward(for: 5, steps: steps), MuseumFame.reward(for: 5))
        XCTAssertEqual(MuseumFame.reward(for: 30, steps: steps), MuseumFame.reward(for: 30))
        XCTAssertEqual(MuseumFame.reward(for: 12, steps: steps), MuseumFame.reward(for: 12), "booster steps too")
        // Every plain coin step is bigger than the one four levels before it.
        for level in stride(from: 6, through: 46, by: 4) where level % 5 != 0 && (level - 4) % 5 != 0 {
            XCTAssertGreaterThan(MuseumFame.reward(for: level, steps: steps).coins,
                                 MuseumFame.reward(for: level - 4, steps: steps).coins, "level \(level)")
        }
        XCTAssertEqual(FameStepCoins(base: -5, perLevel: -1, gemStepPerLevel: -1).coinStep(10), 0, "never negative")
    }

    // MARK: Wing rooms

    func testWingRoomsCost56Stars() {
        XCTAssertEqual(rc.object(.museumWing).int("room_stars", 0), 56)
        XCTAssertEqual(rc.object(.museumWing).int("levels", 0), 50)
        let content = MuseumContent()
        let base = [MuseumRoomDef(id: "last", nameKey: "x", stars: 40, taskCosts: [40], introFree: false,
                                  levels: 551...575, paintingHall: nil)]
        let wings = content.wings(after: base, maxLevel: 600)
        XCTAssertFalse(wings.isEmpty)
        let stars = MuseumContent.wingRoomStars
        let levels = MuseumContent.wingLevels
        XCTAssertLessThanOrEqual(stars, 60, "68 stars a room (2.72 a level) could not be earned on pace")
        for w in wings {
            XCTAssertEqual(w.stars, stars)
            XCTAssertEqual(w.levels.count, levels / 2)
            // The task costs are the room's stars split by the weights (rounding: within one star per task).
            XCTAssertLessThanOrEqual(abs(w.taskCosts.reduce(0, +) - stars), w.taskCosts.count)
        }
        XCTAssertEqual(wings.first?.levels.lowerBound, 576)
        XCTAssertEqual(wings.first?.id, "wing1_a")
    }

    // MARK: "Hall opened" reward

    func testHallRewardConfigAddsTheBonusOnEveryThirdHall() {
        let cfg = HallRewardConfig(base: rc.json(.museumRoomDoneReward, as: RewardBundle.self),
                                   object: rc.object(.museumRoomDoneReward))
        XCTAssertEqual(cfg.base.coins, 300)
        XCTAssertEqual(cfg.base.gems, 10)
        XCTAssertEqual(cfg.base.blestki, 25)
        XCTAssertEqual(cfg.base.packCount(.rare), 1)
        XCTAssertEqual(cfg.bonusEvery, 3)
        for ordinal in [1, 2, 4, 5, 7] {
            XCTAssertEqual(cfg.reward(ordinal: ordinal), cfg.base, "hall \(ordinal)")
        }
        for ordinal in [3, 6, 9, 30] {
            let r = cfg.reward(ordinal: ordinal)
            XCTAssertEqual(r.packCount(.gold), 1, "hall \(ordinal): a gold pack on top")
            XCTAssertEqual(r.packCount(.rare), 1)
            XCTAssertEqual(r.coins, 300)
        }
        XCTAssertEqual(cfg.reward(ordinal: 0), cfg.base)
        // The value of 1.1.0 (no bonus fields) is a plain reward for every hall.
        let old = #"{"blestki":10,"packs":{"common":1}}"#
        let plain = HallRewardConfig(base: try? JSONDecoder().decode(RewardBundle.self, from: Data(old.utf8)), object: object(old))
        XCTAssertEqual(plain.reward(ordinal: 3).packCount(.common), 1)
        XCTAssertEqual(plain.reward(ordinal: 3).packCount(.gold), 0)
        XCTAssertEqual(plain.reward(ordinal: 3).blestki, 10)
        // Unreadable value: the old common pack, never nothing.
        XCTAssertEqual(HallRewardConfig(base: nil, object: [:]).reward(ordinal: 1), RewardBundle.pack(.common))
    }

    /// Finishes the lobby: the intro and its six tasks.
    private func finishLobby(_ museum: Museum) {
        store.update { $0.maxLevel = 4 }
        museum.performIntro()
        economy.earn(.museumStars, 200, source: .level)
        var guardCount = 0
        while let t = museum.currentTask, t.roomId == "lobby", guardCount < 20 {
            XCTAssertTrue(museum.perform(t, variant: .free1))
            guardCount += 1
        }
    }

    func testHallRewardWaitsForTheSceneAndIsGrantedOnce() {
        let museum = Museum(store: store, rc: rc, economy: economy)
        finishLobby(museum)
        XCTAssertTrue(museum.state("lobby").completed)
        XCTAssertEqual(museum.lastRoomDone, "lobby")
        XCTAssertEqual(museum.roomOrdinal("lobby"), 1)
        XCTAssertTrue(museum.isRoomRewardPending("lobby"))
        XCTAssertEqual(economy.coins, 0, "nothing is granted before the scene closes")
        XCTAssertEqual(economy.pendingPackCount(.rare), 0)

        let gems = economy.gems
        let blestki = economy.blestki
        let reward = museum.claimRoomReward("lobby")
        XCTAssertEqual(reward?.coins, 300)
        XCTAssertEqual(economy.coins, 300)
        XCTAssertEqual(economy.gems, gems + 10)
        XCTAssertEqual(economy.blestki, blestki + 25)
        XCTAssertEqual(economy.pendingPackCount(.rare), 1)
        XCTAssertEqual(economy.pendingPackCount(.gold), 0, "the lobby is hall 1: no bonus")
        XCTAssertFalse(museum.isRoomRewardPending("lobby"))

        XCTAssertNil(museum.claimRoomReward("lobby"), "a second close gives nothing")
        museum.settleRoomRewards()
        XCTAssertEqual(economy.coins, 300)
        XCTAssertEqual(economy.pendingPackCount(.rare), 1)
    }

    func testHallRewardIsSettledAtTheNextLaunchAndNeverRetroactive() throws {
        // Killed during the scene: the save still holds the waiting hall, the next launch pays it once.
        store.update { $0.museum.pendingRoomRewards = ["lobby"] }
        let museum = Museum(store: store, rc: rc, economy: economy)
        museum.settleRoomRewards()
        XCTAssertEqual(economy.coins, 300)
        XCTAssertTrue(store.state.museum.pendingRoomRewards.isEmpty)
        museum.settleRoomRewards()
        XCTAssertEqual(economy.coins, 300)

        // A 1.1.0 save: halls finished before round 14 are not in the list and get nothing again.
        let old = #"{"stars":7,"earnedTotal":120,"introDone":true,"rooms":{"lobby":{"id":"lobby","tasksDone":6,"completed":true}}}"#
        let state = try JSONDecoder().decode(MuseumState.self, from: Data(old.utf8))
        XCTAssertEqual(state.pendingRoomRewards, [])
        XCTAssertEqual(state.rooms["lobby"]?.completed, true)
        let oldStore = SaveStore(fileURL: nil, cloudSync: false)
        oldStore.update { $0.museum = state }
        let oldEconomy = Economy(store: oldStore, rc: rc)
        let oldMuseum = Museum(store: oldStore, rc: rc, economy: oldEconomy)
        oldMuseum.settleRoomRewards()
        XCTAssertNil(oldMuseum.claimRoomReward("lobby"))
        XCTAssertEqual(oldEconomy.coins, 0)
        // The new field survives a save round trip.
        var s2 = state
        s2.pendingRoomRewards = ["hall_a"]
        let back = try JSONDecoder().decode(MuseumState.self, from: JSONEncoder().encode(s2))
        XCTAssertEqual(back.pendingRoomRewards, ["hall_a"])
    }

    // MARK: Daily puzzle from level 25

    func testDailyPuzzleOpensOnLevel25WithJuniorTiers() {
        let gate = FeatureGate(store: store, rc: rc)
        XCTAssertEqual(gate.revealLevel(.dailyPuzzle), 25)
        XCTAssertEqual(gate.revealLevel(.masterpiece), 60, "the masterpiece event stays on 60")
        store.update { $0.maxLevel = 24 }
        XCTAssertFalse(gate.isRevealed(.dailyPuzzle))
        store.update { $0.maxLevel = 25 }
        XCTAssertTrue(gate.isRevealed(.dailyPuzzle))

        XCTAssertEqual(DailyPuzzleTier.tier(maxLevel: 25), .threeBugs)
        XCTAssertEqual(DailyPuzzleTier.tier(maxLevel: 31), .threeBugs, "level 31 (the caterpillar's intro) is not passed yet")
        XCTAssertEqual(DailyPuzzleTier.tier(maxLevel: 32), .fourBugs)
        XCTAssertEqual(DailyPuzzleTier.tier(maxLevel: 41), .fourBugs)
        XCTAssertEqual(DailyPuzzleTier.tier(maxLevel: 42), .doubles)
        XCTAssertEqual(DailyPuzzleTier.tier(maxLevel: 61), .doubles)
        XCTAssertEqual(DailyPuzzleTier.tier(maxLevel: 62), .classic)
        XCTAssertEqual(DailyPuzzleTier.tier(maxLevel: 900), .classic)

        // A junior never meets a mechanic he has not been taught.
        XCTAssertEqual(DailyPuzzleTier.threeBugs.params.species, [.ant, .longhorn, .bee])
        XCTAssertEqual(DailyPuzzleTier.threeBugs.params.doublesMax, 0)
        XCTAssertEqual(DailyPuzzleTier.fourBugs.params.species.count, 4)
        XCTAssertEqual(DailyPuzzleTier.fourBugs.params.doublesMax, 0)
        XCTAssertEqual(DailyPuzzleTier.fourBugs.params.sleepersMax, 0)
        XCTAssertGreaterThan(DailyPuzzleTier.doubles.params.doublesMax, 0)
        XCTAssertEqual(DailyPuzzleTier.doubles.params.sleepersMax, 0)
        for tier in DailyPuzzleTier.allCases {
            XCTAssertNil(tier.params.introduce, "\(tier)")
            XCTAssertNil(tier.params.guest, "\(tier)")
            XCTAssertEqual(tier.isRanked, tier == .classic)
        }
        // The classic puzzle is exactly the one of 1.1 (the same for everyone).
        XCTAssertEqual(DailyPuzzleTier.classic.params, Generator.dailyParams())
        let day = date("2027-02-03T12:00:00Z")
        XCTAssertEqual(DailyPuzzleTier.classic.level(date: day, paintingId: "p"), Generator.dailyLevel(date: day, paintingId: "p"))
        // A junior puzzle is generated, deterministic for the day, and smaller.
        XCTAssertEqual(DailyPuzzleTier.threeBugs.params.width, 7)
        XCTAssertEqual(DailyPuzzleTier.doubles.params.slack, 2, "no saw-tooth: the spare moves of a normal level")
        let days = [day, date("2027-02-04T12:00:00Z"), date("2027-02-05T12:00:00Z")]
        let juniors = days.compactMap { DailyPuzzleTier.threeBugs.level(date: $0, paintingId: "p") }
        XCTAssertFalse(juniors.isEmpty)
        if let first = juniors.first, let d = days.first(where: { DailyPuzzleTier.threeBugs.level(date: $0, paintingId: "p") == first }) {
            XCTAssertEqual(first, DailyPuzzleTier.threeBugs.level(date: d, paintingId: "p"))
            XCTAssertEqual(first.width, 7)
            XCTAssertEqual(first.id, 0)
            XCTAssertNil(first.charges[Species.caterpillar.rawValue])
        }
    }

    // MARK: Home badges

    func testHomeBadgeBudgetCountsFameAndGreenhouse() {
        XCTAssertEqual(rc.int(.homeBadgesMax), 2)
        // The screenshot of the review: Today 1, Fame 1, Greenhouse 1, Collections 3 -> two badges, "today" first.
        let home: [(HomeBadgeSlot, BadgeValue)] = [
            (.today, .count(1)), (.fame, .count(1)), (.eventSlot, .none), (.tabCollections, .count(3)),
            (.tabEvents, .none), (.greenhouse, .count(1)), (.museumTask, .dot), (.tabShop, .dot)
        ]
        XCTAssertEqual(HomeBadgeBudget.pick(home, limit: 2), [.today, .fame])
        XCTAssertEqual(HomeBadgeBudget.pick(home, limit: 3), [.today, .fame, .tabCollections])
        XCTAssertEqual(HomeBadgeBudget.pick(home, limit: 4), [.today, .fame, .tabCollections, .greenhouse])
        XCTAssertEqual(HomeBadgeBudget.pick(home, limit: 0), [])
        XCTAssertEqual(HomeBadgeBudget.pick(home, limit: -1), [])
        // Numbers (something to claim) go before dots; the greenhouse gets its badge once the rest is cleared.
        let later: [(HomeBadgeSlot, BadgeValue)] = [
            (.today, .dot), (.fame, .none), (.tabCollections, .none), (.greenhouse, .count(2)), (.tabShop, .dot)
        ]
        XCTAssertEqual(HomeBadgeBudget.pick(later, limit: 2), [.greenhouse, .today])
        XCTAssertEqual(HomeBadgeBudget.pick([], limit: 2), [])
    }

    // MARK: Calendar: the pass in seasonal weeks, the New Year double

    func testPassStaysBesideTheSeasonalEvent() {
        XCTAssertTrue(rc.object(.eventsCalendar).bool("pass_in_seasonal_weeks", false))
        let jan18 = date("2027-01-18T00:00:00Z")
        let jan25 = date("2027-01-25T00:00:00Z")
        // 1.1: the dig replaced the whole rotation, Jan 18 .. Feb 1 had no pass.
        for monday in [jan18, jan25] {
            let old = EventCalendar.events(forWeekStarting: monday)
            XCTAssertTrue(old.contains { $0.kind == .dig })
            XCTAssertFalse(old.contains { $0.kind == .pass })
        }
        // Round 14: the rotation's pass week keeps its pass; other rotation events still give way.
        XCTAssertEqual(EventCalendar.rotationType(EventCalendar.weekIndex(of: jan25)), .pass)
        let week = EventCalendar.events(forWeekStarting: jan25, passInSeasonalWeeks: true)
        let pass = week.first { $0.kind == .pass }
        XCTAssertEqual(pass?.id, "auto_pass_2027w04")
        XCTAssertEqual(pass?.start, jan25)
        XCTAssertEqual(pass?.end, date("2027-02-01T00:00:00Z"))
        XCTAssertEqual(pass?.int("steps", 0), 20)
        XCTAssertEqual(pass?.int("tokens_per_step", 0), 6)
        XCTAssertTrue(week.contains { $0.kind == .dig }, "the dig stays")
        XCTAssertEqual(EventCalendar.rotationType(EventCalendar.weekIndex(of: jan18)), .stamp)
        let stampWeek = EventCalendar.events(forWeekStarting: jan18, passInSeasonalWeeks: true)
        XCTAssertFalse(stampWeek.contains { $0.kind == .stamp || $0.kind == .pass }, "only the pass is added")
        // Weeks without a seasonal event are untouched by the flag.
        let march = date("2027-03-08T00:00:00Z")
        XCTAssertEqual(EventCalendar.events(forWeekStarting: march, passInSeasonalWeeks: true),
                       EventCalendar.events(forWeekStarting: march))
        // An RC pass of the same week replaces the generated one (no two passes).
        let rcPass = LiveEventDef(id: "pass_rc", type: "pass", start: jan25, end: date("2027-02-01T00:00:00Z"))
        let t = date("2027-01-27T12:00:00Z")
        let active = EventCalendar.merged(rc: [rcPass], now: t, passInSeasonalWeeks: true).filter { $0.isActive(at: t) }
        XCTAssertEqual(active.filter { $0.kind == .pass }.map(\.id), ["pass_rc"])
        XCTAssertTrue(active.contains { $0.kind == .dig })
        let generated = EventCalendar.merged(rc: [], now: t, passInSeasonalWeeks: true).filter { $0.isActive(at: t) }
        XCTAssertEqual(generated.filter { $0.kind == .pass }.map(\.id), ["auto_pass_2027w04"])
    }

    func testPassInSeasonalWeeksReachesTheLiveSchedule() {
        rc.overrides[RCKey.eventsSchedule.rawValue] = "[]"
        let events = LiveEvents(store: store, rc: rc, economy: economy, clock: ServerClock(store: store))
        events.nowOverride = date("2027-01-27T12:00:00Z")
        events.autoCalendar = true
        events.reloadSchedule()
        XCTAssertEqual(events.activePass?.id, "auto_pass_2027w04", "task keys fill a pass again on Jan 25 .. Feb 1")
        rc.overrides[RCKey.eventsCalendar.rawValue] = #"{"pass_in_seasonal_weeks":false}"#
        events.reloadSchedule()
        XCTAssertNil(events.activePass, "the switch restores the calendar of 1.1")
    }

    func testNewYearDoubleFromRemoteConfig() {
        // The console value described in the round 14 report: one "double" entry, Dec 31 .. Jan 4 (UTC).
        rc.overrides[RCKey.eventsSchedule.rawValue] = """
        [{"id":"newyear_double_2027","type":"double","start":"2026-12-31T00:00:00Z","end":"2027-01-04T00:00:00Z",
          "params":{"theme":"winter","name_key":"event.theme.winter"}}]
        """
        let events = LiveEvents(store: store, rc: rc, economy: economy, clock: ServerClock(store: store))
        events.autoCalendar = true
        func doubles(_ iso: String) -> [String] {
            events.nowOverride = date(iso)
            events.reloadSchedule()
            return events.activeEvents(of: .double).map(\.id)
        }
        XCTAssertEqual(doubles("2026-12-30T23:00:00Z"), [], "not yet")
        XCTAssertEqual(doubles("2026-12-31T12:00:00Z"), ["newyear_double_2027"], "the gift day the calendar did not have")
        XCTAssertTrue(events.isDoubleCardsActive)
        XCTAssertEqual(doubles("2027-01-02T12:00:00Z"), ["newyear_double_2027"],
                       "the generated weekend double is replaced, never doubled twice")
        XCTAssertEqual(doubles("2027-01-03T23:00:00Z"), ["newyear_double_2027"])
        XCTAssertEqual(doubles("2027-01-04T00:00:01Z"), [])
        XCTAssertEqual(events.event(id: "newyear_double_2027")?.theme, "winter")
        // Without the RC entry the calendar's own double runs Fri Jan 1 .. Mon Jan 4 only.
        rc.overrides[RCKey.eventsSchedule.rawValue] = "[]"
        XCTAssertEqual(doubles("2026-12-31T12:00:00Z"), [])
        XCTAssertEqual(doubles("2027-01-02T12:00:00Z"), ["winter_double_2026w53"])
    }

    /// App Store In-App Event deep links (store/event/*.json `deepLink`).
    func testEventLinks() {
        XCTAssertEqual(AppRouter.eventLinkKey(URL(string: "bugrestorers://events")!), "")
        XCTAssertEqual(AppRouter.eventLinkKey(URL(string: "bugrestorers://event/dig")!), "dig")
        XCTAssertEqual(AppRouter.eventLinkKey(URL(string: "BugRestorers://event/Pass_2027_01")!), "pass_2027_01")
        XCTAssertNil(AppRouter.eventLinkKey(URL(string: "bugrestorers://shop")!))
        XCTAssertNil(AppRouter.eventLinkKey(URL(string: "https://bugrestorers.app/r/#abc")!))
    }

    /// A restart after a move is one more attempt: no "first try" win after scouting the level.
    func testRestartCountsAsAttempt() {
        XCTAssertEqual(GameSessionBridge.attempt(launch: 1, restartsAfterMoves: 0), 1)
        XCTAssertEqual(GameSessionBridge.attempt(launch: 1, restartsAfterMoves: 2), 3)
        XCTAssertEqual(GameSessionBridge.attempt(launch: 4, restartsAfterMoves: -1), 4)
    }
}
