//
//  LeagueTests.swift
//  BugRestorersTests
//
//  Weekly bot league (GameCore/LeagueModel.swift): deterministic bots per week, monotonic bot progress that
//  ends on the bot's total, ranking and zones, promotion / relegation with the Bronze / Diamond limits,
//  difficulty bands (a usual week vs. an extra effort), rewards granted once, the ClockGuard week clock, a
//  0-star week, late joining and old saves. In-memory SaveStore, injected clock.
//

import XCTest
@testable import BugRestorers

@MainActor
final class LeagueTests: XCTestCase {
    var store: SaveStore!
    var rc: RemoteConfigService!
    var economy: Economy!
    var league: League!
    /// Monday of an ISO week, 00:05 local.
    var monday: Date!

    override func setUp() async throws {
        try await super.setUp()
        store = SaveStore(fileURL: nil, cloudSync: false)
        rc = RemoteConfigService(useFirebase: false)
        Analytics.isEnabled = false
        let s = store!
        Analytics.stateProvider = { s.state }
        economy = Economy(store: store, rc: rc)
        league = League(store: store, rc: rc, economy: economy)
        monday = League.weekStart(for: Date(timeIntervalSince1970: 1_900_000_000)).addingTimeInterval(300)
        league.nowOverride = monday
    }

    private func at(days: Double) -> Date { monday.addingTimeInterval(days * 86_400) }

    private func addStars(_ n: Int) {
        league.ensureWeek()
        store.update { $0.league.weekStars += n }
    }

    // MARK: Config

    func testBundledConfigHasFiveLeagues() {
        let c = league.config
        XCTAssertTrue(c.enabled)
        XCTAssertEqual(c.groupSize, 30)
        XCTAssertEqual(c.tiers.map(\.id), League.tierIds)
        XCTAssertEqual(c.tiers.first?.demote, 0, "nobody drops out of Bronze")
        XCTAssertEqual(c.tiers.last?.promote, 0, "nobody goes above Diamond")
        for t in c.tiers {
            XCTAssertEqual(t.top.count, 3)
            XCTAssertLessThan(t.promote + t.demote, c.groupSize)
            XCTAssertGreaterThan(t.hi, 1.05)
            // modest: never more than 50 gems for a week
            XCTAssertLessThanOrEqual(t.top.map(\.gems).max() ?? 0, 50)
        }
        XCTAssertEqual(c, LeagueConfig(), "RC default equals the code copy")
    }

    // MARK: Bots

    func testBotsAreDeterministicPerWeekAndTier() {
        let c = league.config
        let a = LeagueBots.make(weekKey: "2030w10", tier: 1, playerId: "p", ref: 60, scale: 1, config: c)
        let b = LeagueBots.make(weekKey: "2030w10", tier: 1, playerId: "p", ref: 60, scale: 1, config: c)
        let other = LeagueBots.make(weekKey: "2030w11", tier: 1, playerId: "p", ref: 60, scale: 1, config: c)
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.count, 29)
        XCTAssertNotEqual(a.map(\.name), other.map(\.name))
        XCTAssertEqual(Set(a.map(\.name)).count, 29, "no duplicate names in a group")
    }

    func testBotScoreGrowsThroughTheWeekAndEndsOnItsTotal() {
        let bots = LeagueBots.make(weekKey: "2030w10", tier: 2, playerId: "p", ref: 80, scale: 1, config: league.config)
        let ws = League.weekStart(for: monday)
        for bot in bots {
            var last = -1
            for h in stride(from: 0.0, through: 7 * 24, by: 3) {
                let s = LeagueBots.score(bot, weekStart: ws, joinedAt: ws, now: ws.addingTimeInterval(h * 3_600))
                XCTAssertGreaterThanOrEqual(s, last, "a bot never loses stars")
                last = s
            }
            XCTAssertEqual(LeagueBots.score(bot, weekStart: ws, joinedAt: ws, now: ws.addingTimeInterval(7 * 86_400)), bot.total)
            XCTAssertLessThanOrEqual(LeagueBots.score(bot, weekStart: ws, joinedAt: ws, now: ws), Int(Double(bot.total) * 0.06) + 1,
                                     "only a small head start on Monday")
        }
    }

    func testLeagueIsAliveOnTheFirstOpen() {
        league.nowOverride = at(days: 2.5)
        league.ensureWeek()
        let list = league.standings()
        XCTAssertEqual(list.count, 30)
        XCTAssertEqual(list.map(\.place), Array(1...30))
        XCTAssertTrue(list.contains { $0.isPlayer })
        league.nowOverride = at(days: 6.9)
        XCTAssertGreaterThan(league.standings().filter { !$0.isPlayer && $0.score > 0 }.count, 10, "bots play during the week")
    }

    // MARK: Difficulty bands (ref = 45 for a newcomer)

    private func finalPlace(tier: Int, stars: Int) -> Int {
        store.update { $0.league = LeagueState(); $0.league.tier = tier }
        league.nowOverride = monday
        league.ensureWeek()
        store.update { $0.league.weekStars = stars }
        return league.standings(at: league.currentWeekEnd).first { $0.isPlayer }?.place ?? 99
    }

    func testUsualWeekPromotesFromBronzeButNotFromGold() {
        let ref = 45
        XCTAssertLessThanOrEqual(finalPlace(tier: 0, stars: ref), 10, "Bronze: a usual week goes up")
        XCTAssertGreaterThan(finalPlace(tier: 2, stars: ref), 5, "Gold: a usual week is not enough")
        XCTAssertLessThanOrEqual(finalPlace(tier: 2, stars: Int(Double(ref) * 1.5)), 5, "Gold: 1.5x goes up")
    }

    func testFirstPlaceIsNeverImpossible() {
        for tier in 0..<5 {
            XCTAssertEqual(finalPlace(tier: tier, stars: 45 * 3), 1, "3x a usual week wins tier \(tier)")
        }
    }

    func testOnlyAVeryWeakWeekIsRelegated() {
        XCTAssertLessThanOrEqual(finalPlace(tier: 2, stars: 23), 25, "half a usual week stays in Gold")
        XCTAssertGreaterThan(finalPlace(tier: 2, stars: 2), 25, "2 stars drops")
    }

    // MARK: Settlement

    private func playWeek(stars: Int) {
        league.ensureWeek()
        store.update { $0.league.weekStars = stars }
        league.nowOverride = (league.nowOverride ?? monday).addingTimeInterval(7 * 86_400)
        league.ensureWeek()
    }

    func testPromotionGivesTopRewardOnce() {
        league.ensureWeek()
        playWeek(stars: 500)
        XCTAssertEqual(league.state.tier, 1)
        let r = try? XCTUnwrap(league.pendingResult)
        XCTAssertEqual(r?.place, 1)
        XCTAssertEqual(r?.newTier, 1)
        XCTAssertEqual(r?.reward, league.config.tiers[0].top[0])
        let gems = economy.gems
        if let r { league.claim(r) }
        XCTAssertEqual(economy.gems, gems + league.config.tiers[0].top[0].gems)
        if let r { XCTAssertTrue(league.claim(r).isEmpty, "claimed once") }
        XCTAssertEqual(economy.gems, gems + league.config.tiers[0].top[0].gems)
        XCTAssertNil(league.pendingResult)
        XCTAssertEqual(league.state.weekStars, 0, "the new week starts at 0")
        XCTAssertEqual(league.state.ref, league.config.refMax, "the usual week follows the player (clamped to ref_max)")
    }

    func testDiamondNeverPromotesAndBronzeNeverRelegates() {
        store.update { $0.league.tier = 4 }
        league.ensureWeek()
        playWeek(stars: 2_000)
        XCTAssertEqual(league.state.tier, 4)
        XCTAssertEqual(league.pendingResult?.place, 1)
        store.update { $0.league = LeagueState() }
        league.nowOverride = monday
        league.ensureWeek()
        playWeek(stars: 1)
        XCTAssertEqual(league.state.tier, 0)
        XCTAssertEqual(league.pendingResult?.newTier, 0)
    }

    func testRelegation() {
        store.update { $0.league.tier = 3; $0.league.recentScores = [60, 60, 60] }
        league.ensureWeek()
        playWeek(stars: 1)
        XCTAssertEqual(league.state.tier, 2)
        XCTAssertTrue(league.pendingResult?.reward.isEmpty ?? false)
    }

    func testZeroStarWeekIsNotPlayed() {
        store.update { $0.league.tier = 2 }
        league.ensureWeek()
        playWeek(stars: 0)
        XCTAssertEqual(league.state.tier, 2)
        XCTAssertNil(league.pendingResult)
    }

    func testLevelWinCountsOnlyTheStarGain() {
        league.ensureWeek()
        _ = economy.completeLevel(level: 1, stars: 2, attempt: 1, durationSec: 60, hardness: 0)
        XCTAssertEqual(league.state.weekStars, 2)
        _ = economy.completeLevel(level: 1, stars: 3, attempt: 2, durationSec: 60, hardness: 0)
        XCTAssertEqual(league.state.weekStars, 3, "a better replay adds the new star only")
        _ = economy.completeLevel(level: 1, stars: 3, attempt: 3, durationSec: 60, hardness: 0)
        XCTAssertEqual(league.state.weekStars, 3, "a plain replay adds nothing")
    }

    // MARK: Clock

    func testClockBackNeverResettlesOrReopensAWeek() {
        league.ensureWeek()
        playWeek(stars: 300)
        let key = league.state.weekKey
        let pending = league.state.pending.count
        league.nowOverride = monday.addingTimeInterval(-3 * 86_400)
        league.ensureWeek()
        XCTAssertEqual(league.state.weekKey, key, "the week never goes back")
        XCTAssertEqual(league.state.pending.count, pending)
    }

    func testClockForwardSettlesWithFullWeekBots() {
        league.ensureWeek()
        store.update { $0.league.weekStars = 30 }
        let fair = league.standings(at: league.currentWeekEnd).first { $0.isPlayer }?.place
        league.nowOverride = at(days: 0.5)
        let early = league.standings().first { $0.isPlayer }?.place
        league.nowOverride = at(days: 8)
        league.ensureWeek()
        XCTAssertEqual(league.state.pending.first?.place, fair, "settled against the bots' whole week")
        XCTAssertLessThanOrEqual(early ?? 99, fair ?? 0)
    }

    func testLateJoinShrinksBots() {
        league.nowOverride = at(days: 5)
        league.ensureWeek()
        XCTAssertLessThan(league.botScale, 0.35)
        XCTAssertGreaterThanOrEqual(league.botScale, league.config.lateJoinMin)
        let full = LeagueBots.make(weekKey: league.state.weekKey, tier: 0, playerId: store.state.playerId, ref: 45, scale: 1,
                                   config: league.config).map(\.total).reduce(0, +)
        XCTAssertLessThan(league.bots.map(\.total).reduce(0, +), full)
    }

    // MARK: Save

    func testOldSaveDecodesAsNewcomer() throws {
        let data = try JSONEncoder().encode(store.state)
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        obj.removeValue(forKey: "league")
        let old = try JSONSerialization.data(withJSONObject: obj)
        let decoded = try JSONDecoder().decode(PlayerState.self, from: old)
        XCTAssertEqual(decoded.league, LeagueState())
    }
}
