//
//  DailyTaskPoolTests.swift
//  BugRestorersTests
//
//  Round 14: daily tasks from a pool (DailyTaskPool.swift). The pick is deterministic by day and player,
//  offers only what the player can do, the video is a bonus task that never gates the chest, and a 1.1.0 save
//  with today's old tasks keeps working. No test depends on the calendar date: the day keys are fixed strings,
//  and the tests that roll the real day over use a context where every possible pick is finished the same way.
//

import XCTest
@testable import BugRestorers

@MainActor
final class DailyTaskPoolTests: XCTestCase {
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

    /// A late-game player: everything is open.
    private var everything: DailyTaskContext {
        var c = DailyTaskContext(maxLevel: 200)
        c.boostersInStock = 5
        c.museumOpen = true
        c.wheelOpen = true
        c.dailyPuzzleOpen = true
        c.greenhouseOpen = true
        c.packAvailable = true
        c.eventPlayable = true
        return c
    }

    private let levelKinds: Set<DailyTaskKind> = [.winLevels, .earnStars, .firstTry, .threeStars, .hardLevel]

    private func object(_ json: String) -> RCObject {
        ((try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? RCObject) ?? [:]
    }

    private func days(_ n: Int) -> [String] {
        (0..<n).map { String(format: "2027-%02d-%02d", 1 + ($0 / 28) % 12, 1 + $0 % 28) }
    }

    // MARK: The pick

    func testPickIsDeterministicByDayAndPlayer() {
        let cfg = DailyTaskPoolConfig()
        let a = DailyTaskPool.pick(config: cfg, context: everything, dayKey: "2027-01-05", playerId: "p1")
        let b = DailyTaskPool.pick(config: cfg, context: everything, dayKey: "2027-01-05", playerId: "p1")
        XCTAssertEqual(a, b, "a relaunch must not change the day's tasks")
        XCTAssertEqual(a.count, 3)
        XCTAssertEqual(Set(a.map(\.kind)).count, 3, "three different kinds")
        XCTAssertEqual(DailyTaskPool.seed(dayKey: "2027-01-05", playerId: "p1"),
                       DailyTaskPool.seed(dayKey: "2027-01-05", playerId: "p1"))
        XCTAssertNotEqual(DailyTaskPool.seed(dayKey: "2027-01-05", playerId: "p1"),
                          DailyTaskPool.seed(dayKey: "2027-01-06", playerId: "p1"))
        // The days differ from each other, and so do the players.
        let byDay = Set(days(56).map { d in
            DailyTaskPool.pick(config: cfg, context: everything, dayKey: d, playerId: "p1").map(\.kind.rawValue).joined(separator: ",")
        })
        XCTAssertGreaterThan(byDay.count, 8, "the sets rotate")
        let byPlayer = Set((0..<40).map { p in
            DailyTaskPool.pick(config: cfg, context: everything, dayKey: "2027-01-05", playerId: "player\(p)")
                .map(\.kind.rawValue).joined(separator: ",")
        })
        XCTAssertGreaterThan(byPlayer.count, 5, "players do not all get the same day")
    }

    func testNewbieOnLevel5GetsOnlyTasksHeCanDo() {
        let cfg = DailyTaskPoolConfig()
        let newbie = DailyTaskContext(maxLevel: 5)
        let allowed: Set<DailyTaskKind> = [.winLevels, .earnStars, .firstTry, .threeStars]
        for d in days(84) {
            for p in ["a", "b", "c"] {
                let picked = DailyTaskPool.pick(config: cfg, context: newbie, dayKey: d, playerId: p)
                XCTAssertEqual(picked.count, 3, "\(d) \(p): always three tasks")
                XCTAssertTrue(Set(picked.map(\.kind)).isSubset(of: allowed), "\(d) \(p): \(picked.map(\.kind.rawValue))")
            }
        }
    }

    func testOnlyAvailableKindsArePicked() {
        let cfg = DailyTaskPoolConfig()
        // The wheel is open, nothing else; one booster in stock is not enough for "use 2 boosters".
        var ctx = DailyTaskContext(maxLevel: 40)
        ctx.wheelOpen = true
        ctx.boostersInStock = 1
        var sawWheel = false
        for d in days(84) {
            let kinds = Set(DailyTaskPool.pick(config: cfg, context: ctx, dayKey: d, playerId: "p").map(\.kind))
            XCTAssertTrue(kinds.isSubset(of: levelKinds.union([.spinWheel])), "\(d): \(kinds.map(\.rawValue))")
            XCTAssertFalse(kinds.contains(.useBoosters))
            sawWheel = sawWheel || kinds.contains(.spinWheel)
        }
        XCTAssertTrue(sawWheel)
        // Level gate of a kind: the hard level task waits for level 16 (the next hard level is at most 5 wins away).
        let hard = cfg.entries.first { $0.kind == .hardLevel }
        XCTAssertEqual(hard?.minLevel, 16)
        XCTAssertFalse(DailyTaskPool.isAvailable(hard!, in: DailyTaskContext(maxLevel: 15)))
        XCTAssertTrue(DailyTaskPool.isAvailable(hard!, in: DailyTaskContext(maxLevel: 16)))
        // The bonus kind is never a chest task.
        XCTAssertFalse(DailyTaskPool.isAvailable(DailyTaskPoolEntry(kind: .watchAd, target: 1, weight: 5), in: everything))
    }

    func testGroupCapAndEveryKindShowsUp() {
        let cfg = DailyTaskPoolConfig()
        XCTAssertGreaterThanOrEqual(cfg.entries.count, 10, "a pool of 10-12 kinds")
        XCTAssertLessThanOrEqual(cfg.entries.count, 12)
        var seen = Set<DailyTaskKind>()
        for d in days(336) {
            let picked = DailyTaskPool.pick(config: cfg, context: everything, dayKey: d, playerId: "p")
            XCTAssertEqual(picked.count, 3)
            XCTAssertLessThanOrEqual(picked.filter { $0.group == "levels" }.count, 2, "\(d): at most 2 level tasks")
            XCTAssertFalse(picked.contains { $0.kind == .watchAd })
            seen.formUnion(picked.map(\.kind))
        }
        XCTAssertEqual(seen, Set(cfg.entries.map(\.kind)), "every kind of the pool is reachable")
    }

    func testYesterdaysKindsComeBackLast() {
        let cfg = DailyTaskPoolConfig()
        var previous: [String] = []
        for d in days(60) {
            let picked = DailyTaskPool.pick(config: cfg, context: everything, dayKey: d, playerId: "p", previous: previous)
            XCTAssertTrue(Set(picked.map(\.kind.rawValue)).isDisjoint(with: previous), "\(d): no repeat of yesterday")
            previous = picked.map(\.kind.rawValue)
        }
        // Nothing else left: yesterday's kinds are used rather than giving fewer tasks.
        let newbie = DailyTaskContext(maxLevel: 5)
        let again = DailyTaskPool.pick(config: cfg, context: newbie, dayKey: "2027-03-01", playerId: "p",
                                       previous: ["win_levels", "earn_stars", "first_try"])
        XCTAssertEqual(again.count, 3)
        XCTAssertTrue(again.contains { $0.kind == .threeStars }, "the one fresh kind is taken first")
    }

    func testTooSmallConfigIsFilledWithAlwaysPossibleKinds() {
        var cfg = DailyTaskPoolConfig()
        cfg.entries = [DailyTaskPoolEntry(kind: .museumTask, target: 1, weight: 1)]
        let picked = DailyTaskPool.pick(config: cfg, context: DailyTaskContext(maxLevel: 2), dayKey: "2027-01-01", playerId: "p")
        XCTAssertEqual(Set(picked.map(\.kind)), [.winLevels, .earnStars, .firstTry])
        XCTAssertEqual(picked.first { $0.kind == .winLevels }?.target, 5)
    }

    // MARK: Remote Config

    func testConfigParsing() {
        let o = object("""
        {"enabled":false,"count":9,"avoid_repeat":false,"max_per_group":1,
         "kinds":[{"id":"spin_wheel","target":2,"weight":3,"min_level":20,"group":"meta"},
                  {"id":"no_such_kind","target":1,"weight":1},
                  {"id":"watch_ad","target":1,"weight":1},
                  {"id":"spin_wheel","target":5,"weight":1},
                  {"id":"open_pack","target":0,"weight":1},
                  {"id":"greenhouse","target":2,"weight":0},
                  {"id":"earn_stars","target":500}],
         "bonus":{"id":"watch_ad","target":2}}
        """)
        let cfg = DailyTaskPoolConfig(o)
        XCTAssertFalse(cfg.enabled)
        XCTAssertEqual(cfg.count, 4, "1...4 tasks a day")
        XCTAssertFalse(cfg.avoidRepeat)
        XCTAssertEqual(cfg.maxPerGroup, 1)
        XCTAssertEqual(cfg.entries, [
            DailyTaskPoolEntry(kind: .spinWheel, target: 2, weight: 3, minLevel: 20, group: "meta"),
            DailyTaskPoolEntry(kind: .earnStars, target: 50, weight: 1)
        ], "unknown / bonus / duplicate / zero entries are skipped, targets are capped")
        XCTAssertEqual(cfg.bonusVideoTarget, 2)

        let empty = DailyTaskPoolConfig([:])
        XCTAssertTrue(empty.enabled)
        XCTAssertEqual(empty.count, 3)
        XCTAssertEqual(empty.entries, DailyTaskPoolConfig.defaultEntries)
        XCTAssertEqual(empty.bonusVideoTarget, 1)
        XCTAssertEqual(DailyTaskPoolConfig(object(#"{"bonus":{"target":0}}"#)).bonusVideoTarget, 0,
                       "the bonus task can be switched off")
    }

    func testRemoteConfigDefaultMatchesTheCodePool() {
        let cfg = DailyTaskPoolConfig(rc.object(.dailyTasksPool))
        XCTAssertTrue(cfg.enabled)
        XCTAssertEqual(cfg.count, 3)
        XCTAssertEqual(cfg.maxPerGroup, 2)
        XCTAssertEqual(cfg.entries, DailyTaskPoolConfig.defaultEntries, "tools/rc_sync.py and DailyTaskPool.swift agree")
        XCTAssertEqual(cfg.bonusVideoTarget, 1)
        // Every kind has a title key and a painted medal.
        for kind in DailyTaskKind.allCases {
            XCTAssertTrue(kind.titleKey.hasPrefix("tasks."), kind.rawValue)
            XCTAssertFalse(kind.art.isEmpty, kind.rawValue)
        }
    }

    // MARK: The bonus video task

    func testBonusVisibilityRule() {
        let open = DailyTaskProgress(id: "watch_ad", kind: "watch_ad", target: 1, rewardTokens: 6, rewardCoins: 30)
        XCTAssertTrue(open.isBonus)
        XCTAssertTrue(DailyTaskPool.bonusVisible(open, isVIP: false, noAds: false, adAvailable: true))
        XCTAssertFalse(DailyTaskPool.bonusVisible(open, isVIP: true, noAds: false, adAvailable: true), "VIP")
        XCTAssertFalse(DailyTaskPool.bonusVisible(open, isVIP: false, noAds: true, adAvailable: true), "no ads")
        XCTAssertFalse(DailyTaskPool.bonusVisible(open, isVIP: false, noAds: false, adAvailable: false), "no video ready")
        var done = open
        done.progress = 1
        XCTAssertTrue(DailyTaskPool.bonusVisible(done, isVIP: true, noAds: true, adAvailable: false),
                      "an earned reward never disappears")
    }

    func testVideoIsABonusAndNeverGatesTheChest() {
        let daily = DailySystems(store: store, rc: rc, economy: economy)
        daily.taskContextOverride = DailyTaskContext(maxLevel: 5)   // a newbie: level tasks only
        daily.rolloverIfNeeded()
        XCTAssertEqual(daily.tasks.count, 3)
        XCTAssertFalse(daily.tasks.contains { $0.isBonus })
        XCTAssertEqual(daily.bonusTask?.kind, DailyTaskKind.watchAd.rawValue)
        XCTAssertFalse(daily.canClaimTasksBonus)

        // Five first-try wins with 3 stars finish any three of: 5 wins, 10 stars, 3 first tries, one 3-star win.
        for level in 1...5 {
            _ = economy.completeLevel(level: level, stars: 3, attempt: 1, durationSec: 30, hardness: 0)
        }
        XCTAssertTrue(daily.tasks.allSatisfy { $0.isDone }, "\(daily.tasks.map { "\($0.kind) \($0.progress)/\($0.target)" })")
        XCTAssertEqual(daily.unclaimedDoneTasks, 3)
        for t in daily.tasks { XCTAssertNotNil(daily.claimTask(t.id)) }
        XCTAssertEqual(daily.claimedTasksCount, 3)
        XCTAssertTrue(daily.canClaimTasksBonus, "the chest opens without a video")
        let gemsBefore = economy.gems
        let chest = DailySystems.tasksBonusReward
        XCTAssertGreaterThan(chest.gems, 0)
        XCTAssertEqual(daily.claimTasksBonus(), chest)
        XCTAssertEqual(economy.gems, gemsBefore + chest.gems)
        XCTAssertNil(daily.claimTasksBonus())

        // The bonus task is still there, with its own reward.
        XCTAssertEqual(daily.bonusTask?.isDone, false)
        XCTAssertEqual(daily.unclaimedDoneTasks, 0)
        daily.registerRewardedView()
        XCTAssertEqual(daily.bonusTask?.isDone, true)
        XCTAssertEqual(daily.unclaimedDoneTasks, 1)
        let reward = daily.claimTask(DailyTaskKind.watchAd.rawValue)
        XCTAssertEqual(reward?.coins, 30)
        XCTAssertEqual(reward?.eventTokens, 6)
        XCTAssertEqual(daily.claimedTasksCount, 3, "the bonus task is not counted for the chest")
    }

    func testBonusIsHiddenWithoutAdsAndWhenNoVideoIsReady() {
        let daily = DailySystems(store: store, rc: rc, economy: economy)
        daily.taskContextOverride = DailyTaskContext(maxLevel: 5)
        daily.rolloverIfNeeded()
        XCTAssertNotNil(daily.bonusTask)
        store.update { $0.purchases.noAds = true }
        XCTAssertNil(daily.bonusTask, "'no ads' players are never asked to watch a video")
        XCTAssertEqual(daily.tasks.count, 3, "and the chest tasks do not change")
        store.update { $0.purchases.noAds = false }
        daily.rewardedAvailable = { false }
        XCTAssertNil(daily.bonusTask, "no video to show: no task that cannot be done")
        daily.rewardedAvailable = { true }
        XCTAssertNotNil(daily.bonusTask)
    }

    // MARK: Saves

    func testTodaysTasksSurviveARelaunch() {
        let daily = DailySystems(store: store, rc: rc, economy: economy)
        daily.taskContextOverride = everything
        daily.rolloverIfNeeded()
        let kinds = daily.tasks.map(\.kind)
        XCTAssertEqual(kinds.count, 3)
        // A new instance on the same save and day, even with another context: the saved tasks stay.
        let again = DailySystems(store: store, rc: rc, economy: economy)
        again.taskContextOverride = DailyTaskContext(maxLevel: 5)
        again.rolloverIfNeeded()
        XCTAssertEqual(again.tasks.map(\.kind), kinds)
        // And the pick itself is stable for a day.
        XCTAssertEqual(daily.makeTasks(for: "2027-03-03").map(\.kind), daily.makeTasks(for: "2027-03-03").map(\.kind))
    }

    func testSaveOf110WithTodaysTasksKeepsWorking() throws {
        // The three tasks of 1.1.0 as that build wrote them (the video was the third chest task).
        let json = """
        [{"id":"win_levels","kind":"win_levels","target":5,"progress":3,"claimed":false,"rewardTokens":6,"rewardCoins":30},
         {"id":"use_boosters","kind":"use_boosters","target":3,"progress":3,"claimed":true,"rewardTokens":6,"rewardCoins":30},
         {"id":"watch_ad","kind":"watch_ad","target":1,"progress":0,"claimed":false,"rewardTokens":6,"rewardCoins":30}]
        """
        let old = try JSONDecoder().decode([DailyTaskProgress].self, from: Data(json.utf8))
        let daily = DailySystems(store: store, rc: rc, economy: economy)
        daily.rolloverIfNeeded()
        store.update { $0.daily.tasks = old }   // the save of today, written by 1.1.0

        XCTAssertEqual(daily.tasks.map(\.id), ["win_levels", "use_boosters"], "progress is kept, nothing is re-rolled")
        XCTAssertEqual(daily.tasks.first?.progress, 3)
        XCTAssertEqual(daily.bonusTask?.id, "watch_ad", "the old video task turns into the bonus task")
        XCTAssertFalse(daily.canClaimTasksBonus)
        for level in 1...2 {
            _ = economy.completeLevel(level: level, stars: 1, attempt: 2, durationSec: 30, hardness: 0)
        }
        XCTAssertNotNil(daily.claimTask("win_levels"))
        XCTAssertTrue(daily.canClaimTasksBonus, "the chest no longer waits for the video")
        XCTAssertNotNil(daily.claimTasksBonus())

        // The whole save round-trips with the new task kinds.
        let data = try JSONEncoder().encode(store.state)
        let back = try JSONDecoder().decode(PlayerState.self, from: data)
        XCTAssertEqual(back.daily.tasks, store.state.daily.tasks)
    }

    func testPoolSwitchedOffGivesThePairOf110() {
        rc.overrides[RCKey.dailyTasksPool.rawValue] = #"{"enabled":false}"#
        let daily = DailySystems(store: store, rc: rc, economy: economy)
        daily.rolloverIfNeeded()
        XCTAssertEqual(daily.tasks.map(\.kind), ["win_levels", "use_boosters"])
        XCTAssertEqual(daily.tasks.map(\.target), [5, 3])
        XCTAssertNotNil(daily.bonusTask)
    }

    // MARK: Progress from the game

    func testHooksAndSignalsAdvanceTheirTasks() {
        rc.overrides[RCKey.dailyTasksPool.rawValue] = """
        {"count":4,"kinds":[{"id":"spin_wheel","target":1,"weight":1},{"id":"greenhouse","target":2,"weight":1},
        {"id":"open_pack","target":1,"weight":1},{"id":"event_play","target":3,"weight":1}]}
        """
        let daily = DailySystems(store: store, rc: rc, economy: economy)
        daily.taskContextOverride = everything
        daily.rolloverIfNeeded()
        XCTAssertEqual(Set(daily.tasks.map(\.kind)), ["spin_wheel", "greenhouse", "open_pack", "event_play"])
        DailyTaskHook.report(.spinWheel)
        DailyTaskHook.report(.greenhouse)
        DailyTaskHook.report(.openPack)
        DailyTaskHook.report(.eventPlay, 2)
        func task(_ k: DailyTaskKind) -> DailyTaskProgress? { daily.tasks.first { $0.kind == k.rawValue } }
        XCTAssertEqual(task(.spinWheel)?.isDone, true)
        XCTAssertEqual(task(.greenhouse)?.progress, 1)
        XCTAssertEqual(task(.openPack)?.isDone, true)
        XCTAssertEqual(task(.eventPlay)?.progress, 2)
        DailyTaskHook.report(.greenhouse)
        DailyTaskHook.report(.eventPlay, 5)
        XCTAssertEqual(task(.greenhouse)?.isDone, true)
        XCTAssertEqual(task(.eventPlay)?.progress, 3, "progress stops at the target")
    }

    func testLevelSignalsCountStarsFirstTriesAndHardLevels() {
        rc.overrides[RCKey.dailyTasksPool.rawValue] = """
        {"count":4,"max_per_group":4,"kinds":[{"id":"earn_stars","target":10,"weight":1},{"id":"first_try","target":3,"weight":1},
        {"id":"three_stars","target":2,"weight":1},{"id":"hard_level","target":1,"weight":1}]}
        """
        let daily = DailySystems(store: store, rc: rc, economy: economy)
        daily.taskContextOverride = everything
        daily.rolloverIfNeeded()
        func task(_ k: DailyTaskKind) -> DailyTaskProgress? { daily.tasks.first { $0.kind == k.rawValue } }
        _ = economy.completeLevel(level: 1, stars: 3, attempt: 1, durationSec: 30, hardness: 0)
        _ = economy.completeLevel(level: 2, stars: 2, attempt: 2, durationSec: 30, hardness: 0)
        XCTAssertEqual(task(.earnStars)?.progress, 5)
        XCTAssertEqual(task(.firstTry)?.progress, 1, "the second win was a retry")
        XCTAssertEqual(task(.threeStars)?.progress, 1)
        XCTAssertEqual(task(.hardLevel)?.progress, 0)
        _ = economy.completeLevel(level: 3, stars: 1, attempt: 1, durationSec: 30, hardness: 1)
        XCTAssertEqual(task(.hardLevel)?.isDone, true)
        XCTAssertEqual(task(.firstTry)?.progress, 2)
        // A replay without a star gain pays nothing and counts for nothing.
        _ = economy.completeLevel(level: 3, stars: 1, attempt: 1, durationSec: 30, hardness: 1)
        XCTAssertEqual(task(.earnStars)?.progress, 6)
        XCTAssertEqual(task(.firstTry)?.progress, 2)
    }
}
