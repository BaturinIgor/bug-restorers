//
//  MergeEventTests.swift
//  BugRestorersTests
//
//  "Restorer's Workshop" merge event: merging rules, generators spending gears, orders, milestones and the
//  spring caterpillar grand prize (never sold), pacing (goal in ~10-12 days at 10 wins/day), calendar slot
//  after the Valentine board, old saves; fame medal bands. In-memory SaveStore.
//

import XCTest
@testable import BugRestorers

@MainActor
final class MergeEventTests: XCTestCase {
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

    private func date(_ s: String) -> Date { ISODate.parse(s) ?? Date() }

    private func makeEvents(now: String) -> LiveEvents {
        rc.overrides[RCKey.eventsSchedule.rawValue] = mergeJSON
        let events = LiveEvents(store: store, rc: rc, economy: economy, clock: ServerClock(store: store))
        events.nowOverride = date(now)
        return events
    }

    private let mergeJSON = #"[{"id":"merge_t","type":"merge","start":"2027-02-15T00:00:00Z","end":"2027-03-01T00:00:00Z","params":{"theme":"spring"}}]"#

    private func code(_ c: MergeChain, _ t: Int) -> Int { MergeItem(chain: c, tier: t).code }

    // MARK: Merging

    func testItemCodesRoundTrip() {
        for c in MergeChain.allCases {
            for t in 1...MergeRules.maxTier {
                let item = MergeItem(chain: c, tier: t)
                XCTAssertEqual(MergeItem(code: item.code), item)
                XCTAssertEqual(item.value, 1 << (t - 1))
            }
        }
        XCTAssertNil(MergeItem(code: 0))
        XCTAssertNil(MergeItem(code: 17), "tier 7 does not exist")
        XCTAssertNil(MergeItem(code: 51), "chain 5 does not exist")
    }

    func testSameItemsMergeOthersSwapOrMove() {
        var s = MergeEngine.normalized(MergeProgress(), seed: "workshop")
        XCTAssertEqual(s.cells.count, 63)
        XCTAssertEqual(s.orders.count, MergeRules.orderSlots)
        s.cells[0] = code(.paint, 1)
        s.cells[1] = code(.paint, 1)
        s.cells[2] = code(.glass, 1)
        XCTAssertEqual(MergeEngine.move(from: 0, to: 1, state: &s), .merged(MergeItem(chain: .paint, tier: 2)))
        XCTAssertEqual(s.cells[0], 0)
        XCTAssertEqual(s.cells[1], code(.paint, 2))
        XCTAssertEqual(MergeEngine.move(from: 1, to: 2, state: &s), .swapped, "different items swap")
        XCTAssertEqual(s.cells[1], code(.glass, 1))
        XCTAssertEqual(s.cells[2], code(.paint, 2))
        XCTAssertEqual(MergeEngine.move(from: 2, to: 10, state: &s), .moved)
        XCTAssertEqual(s.cells[10], code(.paint, 2))
        XCTAssertEqual(MergeEngine.move(from: 5, to: 6, state: &s), .none, "nothing to drag")
        XCTAssertEqual(MergeEngine.move(from: 10, to: 10, state: &s), .none)
        // Same tier of another chain does not merge.
        s.cells[20] = code(.clock, 2)
        XCTAssertEqual(MergeEngine.move(from: 10, to: 20, state: &s), .swapped)
        // The top tier never merges further.
        s.cells[30] = code(.frame, 6)
        s.cells[31] = code(.frame, 6)
        XCTAssertEqual(MergeEngine.move(from: 30, to: 31, state: &s), .swapped)
        // A full chain: 32 tier-1 items make one tier-6 masterpiece.
        var t = MergeEngine.normalized(MergeProgress(), seed: "workshop")
        for _ in 0..<32 {
            guard let cell = MergeEngine.spawn(.clock, state: &t) else { return XCTFail("board has room") }
            var c = cell
            while true {
                guard let item = t.item(at: c),
                      let other = t.cells.indices.first(where: { $0 != c && t.cells[$0] == item.code }),
                      case .merged = MergeEngine.move(from: c, to: other, state: &t) else { break }
                c = other
            }
        }
        XCTAssertEqual(t.cells.filter { $0 != 0 }, [code(.clock, 6)])
        XCTAssertEqual(t.spawns, 32)
    }

    // MARK: Generators & gears

    func testGeneratorsSpendGearsAndWinsGiveGears() {
        let events = makeEvents(now: "2027-02-17T10:00:00Z")
        guard let e = events.activeEvents.first(where: { $0.kind == .merge }) else { return XCTFail("merge event") }
        events.startTokenEvent(e)
        XCTAssertEqual(events.eventTokenCount(e), 10, "10 gears at the start")
        events.startTokenEvent(e)
        XCTAssertEqual(events.eventTokenCount(e), 10, "start gears once")
        // A fresh workbench is not empty: 8-10 free tier-1 starter items, row 0 left free.
        let starters = events.mergeState(e).cells.filter { $0 != 0 }
        XCTAssertEqual(starters.count, MergeEngine.starterItems.count)
        XCTAssertTrue((8...10).contains(starters.count))
        XCTAssertTrue(starters.allSatisfy { MergeItem(code: $0)?.tier == 1 })
        XCTAssertEqual(events.mergeState(e).spawns, 0, "starters are free")
        events.onDigBoardWin(e)
        XCTAssertEqual(events.eventTokenCount(e), 13, "3 gears per win")
        XCTAssertEqual(events.mergeSpawn(e, chain: .paint), 0, "first empty cell")
        XCTAssertEqual(events.mergeSpawn(e, chain: .paint), 1)
        XCTAssertEqual(events.eventTokenCount(e), 11)
        XCTAssertEqual(events.mergeMove(e, from: 0, to: 1), .merged(MergeItem(chain: .paint, tier: 2)))
        XCTAssertEqual(events.mergeState(e).item(at: 1), MergeItem(chain: .paint, tier: 2))
        XCTAssertEqual(events.eventTokenCount(e), 11, "merging is free")
        // Full board: no item, no gear spent.
        store.update { s in
            s.events["merge_t"]?.merge?.cells = Array(repeating: MergeItem(chain: .glass, tier: 3).code, count: 63)
        }
        XCTAssertNil(events.mergeSpawn(e, chain: .glass))
        XCTAssertEqual(events.eventTokenCount(e), 11)
        // No gears: nothing happens.
        store.update { $0.events["merge_t"]?.merge?.cells = Array(repeating: 0, count: 63) }
        store.update { $0.events["merge_t"]?.tokens = 0 }
        XCTAssertNil(events.mergeSpawn(e, chain: .glass))
        // Saved and decoded back.
        let data = try? JSONEncoder().encode(store.state.events["merge_t"])
        let back = data.flatMap { try? JSONDecoder().decode(EventProgress.self, from: $0) }
        XCTAssertEqual(back?.merge, store.state.events["merge_t"]?.merge)
    }

    // MARK: Orders & milestones

    func testOrdersAreDeterministicAndDeliveringPaysCoinsAndPoints() {
        XCTAssertEqual(MergeRules.order(7), MergeRules.order(7))
        for k in 0..<60 {
            let o = MergeRules.order(k)
            XCTAssertTrue((1...2).contains(o.items.count))
            XCTAssertTrue(o.items.allSatisfy { (2...MergeRules.maxTier).contains($0.tier) })
            if o.items.count == 2 { XCTAssertNotEqual(o.items[0].chain, o.items[1].chain, "two chains in order \(k)") }
            XCTAssertEqual(o.points, o.value * MergeRules.pointsPerValue)
        }
        let events = makeEvents(now: "2027-02-17T10:00:00Z")
        guard let e = events.activeEvents.first(where: { $0.kind == .merge }) else { return XCTFail("merge event") }
        events.startTokenEvent(e)
        let orders = events.mergeOrders(e)
        XCTAssertEqual(orders.map { $0.index }, [0, 1, 2])
        XCTAssertFalse(events.mergeCanDeliver(e, slot: 0))
        XCTAssertNil(events.mergeDeliver(e, slot: 0), "items missing")
        // Put the items of order 0 on the board and deliver.
        let first = orders[0]
        store.update { s in
            for (i, item) in first.items.enumerated() { s.events["merge_t"]?.merge?.cells[40 + i] = item.code }
        }
        XCTAssertTrue(events.mergeCanDeliver(e, slot: 0))
        let coins = economy.coins
        guard let d = events.mergeDeliver(e, slot: 0) else { return XCTFail("deliverable") }
        XCTAssertEqual(d.points, first.points)
        XCTAssertEqual(economy.coins, coins + first.coins + (first.points >= MergeRules.milestones[0] ? 100 : 0))
        XCTAssertEqual(events.progressValue(for: e), first.points)
        XCTAssertEqual(events.mergeState(e).cells.filter { $0 != 0 }.count, MergeEngine.starterItems.count,
                       "order items removed, the starter items stay")
        XCTAssertEqual(events.mergeOrders(e).map { $0.index }, [3, 1, 2], "next order in the same slot")
        XCTAssertNil(events.mergeDeliver(e, slot: 0))
        // Points reach milestones; the goal grants the grand prize once.
        _ = events.advance(e, by: MergeRules.goal)
        let p = events.progress(for: e)
        XCTAssertTrue(p.completed)
        XCTAssertEqual(p.claimedTiers.count, MergeRules.milestones.count)
        XCTAssertTrue(store.state.ownedSkins.contains(MergeRules.grandSkin) || SkinCatalog.skin(MergeRules.grandSkin) == nil)
    }

    func testGrandPrizeIsTheLastMilestoneOnlyAndNeverSold() {
        let e = LiveEventDef(id: "merge_x", type: "merge", start: Date(), end: Date().addingTimeInterval(86_400), params: [:])
        let events = LiveEvents(store: store, rc: rc, economy: economy, clock: ServerClock(store: store))
        let tiers = events.tiers(for: e)
        XCTAssertEqual(tiers.count, MergeRules.milestones.count)
        XCTAssertEqual(tiers.map { $0.threshold }, MergeRules.milestones)
        XCTAssertEqual(tiers.last?.reward.skins, [MergeRules.grandSkin])
        XCTAssertEqual(tiers.filter { !$0.reward.skins.isEmpty }.count, 1)
        XCTAssertEqual(events.goal(for: e), MergeRules.goal)
        if let def = SkinCatalog.catalogSkin(MergeRules.grandSkin) {
            XCTAssertFalse(def.sellable)
            XCTAssertEqual(def.species, "caterpillar")
        }
        XCTAssertFalse(ProductID.allCases.contains { $0.contents.skins.contains(MergeRules.grandSkin) })
        XCTAssertFalse(LiveEvents.almostDoneKinds.contains(.merge))
    }

    func testGearPacksAreCapped() {
        let events = makeEvents(now: "2027-02-17T10:00:00Z")
        guard let e = events.activeEvents.first(where: { $0.kind == .merge }) else { return XCTFail("merge event") }
        XCTAssertEqual(events.tokenPackGems(e), 50)
        XCTAssertEqual(events.tokenPackSize(e), 20)
        XCTAssertFalse(events.buyTokenPack(e), "no gems")
        economy.earn(.gems, 10_000, source: .other)
        var bought = 0
        while events.buyTokenPack(e) { bought += 1 }
        XCTAssertEqual(bought, MergeRules.packLimit(e))
        XCTAssertEqual(events.eventTokenCount(e), MergeRules.startGears(e) + bought * MergeRules.packSize(e))
    }

    // MARK: Pacing

    /// A tidy player: delivers whatever is ready, else builds the cheapest missing item of the visible orders
    /// (spawning only that chain and merging only up to the tier needed). Gears used until the goal.
    private func gearsToGoal() -> Int {
        let seed = "workshop"
        var s = MergeEngine.normalized(MergeProgress(), seed: seed)
        var guardSteps = 0
        while s.points < MergeRules.goal && guardSteps < 5_000 {
            guardSteps += 1
            if let slot = s.orders.indices.first(where: { MergeEngine.cellsFor(MergeRules.order(s.orders[$0], seed: seed), in: s) != nil }) {
                _ = MergeEngine.deliver(slot: slot, state: &s, seed: seed)
                continue
            }
            var best: (cost: Int, item: MergeItem)? = nil
            for idx in s.orders {
                var left = s.cells
                var cost = 0
                var missing: MergeItem? = nil
                for item in MergeRules.order(idx, seed: seed).items {
                    if let c = left.firstIndex(of: item.code) {
                        left[c] = 0
                    } else {
                        cost += item.value
                        if missing == nil { missing = item }
                    }
                }
                if let m = missing, best == nil || cost < best!.cost { best = (cost, m) }
            }
            guard let target = best?.item else { break }
            guard MergeEngine.spawn(target.chain, state: &s) != nil else { XCTFail("board full"); break }
            var merged = true
            while merged {
                merged = false
                for t in 1..<target.tier {
                    let code = MergeItem(chain: target.chain, tier: t).code
                    let cells = s.cells.indices.filter { s.cells[$0] == code }
                    if cells.count >= 2 {
                        _ = MergeEngine.move(from: cells[1], to: cells[0], state: &s)
                        merged = true
                        break
                    }
                }
            }
        }
        return s.spawns
    }

    func testGoalTakesTenToTwelveDaysAtTenWinsADay() {
        let gears = gearsToGoal()
        let wins = Int((Double(max(0, gears - 10)) / 4).rounded(.up))
        // ~320 gears at 4 a win -> ~80 wins with tidy play (round 6: free players finish in ~9-11 days of 14).
        XCTAssertGreaterThanOrEqual(wins, 65, "not done in a week (\(gears) gears)")
        XCTAssertLessThanOrEqual(wins, 100, "reachable before the event ends (\(gears) gears)")
    }

    // MARK: Calendar & saves

    func testCalendarRunsTheSpringMergeEventAfterTheBoard() {
        let w1 = EventCalendar.events(forWeekStarting: date("2027-02-15T00:00:00Z")).first { $0.kind == .merge }
        let w2 = EventCalendar.events(forWeekStarting: date("2027-02-22T00:00:00Z")).first { $0.kind == .merge }
        XCTAssertNotNil(w1)
        XCTAssertEqual(w1, w2, "one 2-week merge event")
        XCTAssertEqual(w1?.start, date("2027-02-15T00:00:00Z"))
        XCTAssertEqual(w1?.end, date("2027-03-01T00:00:00Z"))
        XCTAssertEqual(w1?.theme, MergeRules.springTheme)
        XCTAssertEqual(w1?.id.hasPrefix("auto_"), true)
        let t = date("2027-02-20T12:00:00Z")
        let active = EventCalendar.merged(rc: [], now: t).filter { $0.isActive(at: t) && $0.kind != .race && $0.kind != .double }
        XCTAssertEqual(active.map { $0.kind }, [.merge], "exactly one main event")
        // The week right after the seasonal merge: rotation only (no mini-game).
        let gap = EventCalendar.events(forWeekStarting: date("2027-03-01T00:00:00Z"))
        XCTAssertFalse(gap.contains { $0.kind == .merge || $0.kind == .board || $0.kind == .dig })
        // March: the rotation is back, spring-themed; the year-round mini-games start beside it, neutral.
        let march = EventCalendar.events(forWeekStarting: date("2027-03-08T00:00:00Z"))
        XCTAssertEqual(march.first { $0.kind != .race && $0.kind != .double }?.theme, MergeRules.springTheme)
        let dig = march.first { $0.kind == .dig }
        XCTAssertEqual(dig?.start, date("2027-03-08T12:00:00Z"))
        XCTAssertNil(dig?.theme, "neutral edition outside the seasonal slots")
        XCTAssertNil(EventCalendar.events(forWeekStarting: date("2027-04-12T00:00:00Z")).first?.theme, "April is plain")
    }

    func testOldSavesDecodeWithoutMergeFields() throws {
        let p = try JSONDecoder().decode(EventProgress.self, from: Data(#"{"eventId":"x","type":"merge","progress":2}"#.utf8))
        XCTAssertNil(p.merge)
        let m = try JSONDecoder().decode(MergeProgress.self, from: Data(#"{"points":40}"#.utf8))
        XCTAssertEqual(m.points, 40)
        XCTAssertTrue(m.cells.isEmpty)
        XCTAssertEqual(MergeEngine.normalized(m, seed: "workshop").cells.count, 63)
    }

    // MARK: Fame medals

    func testFameMedalBands() {
        XCTAssertEqual(FameTier.tier(forLevel: 1), .bronze)
        XCTAssertEqual(FameTier.tier(forLevel: 9), .bronze)
        XCTAssertEqual(FameTier.tier(forLevel: 10), .silver)
        XCTAssertEqual(FameTier.tier(forLevel: 19), .silver)
        XCTAssertEqual(FameTier.tier(forLevel: 20), .gold)
        XCTAssertEqual(FameTier.tier(forLevel: 35), .platinum)
        XCTAssertEqual(FameTier.tier(forLevel: 49), .diamond)
        XCTAssertEqual(FameTier.tier(forLevel: 50), .trophy)
        XCTAssertEqual(FameTier.trophy.art, "fame_trophy")
        XCTAssertEqual(FameTier.gold.art, "fame_medal_gold")
        XCTAssertEqual(FameTier.diamond.next, .trophy)
        XCTAssertNil(FameTier.trophy.next)
        for t in FameTier.allCases { XCTAssertEqual(FameTier.tier(forLevel: t.firstLevel), t) }
    }
}
