//
//  IAPBundleTests.swift
//  BugRestorersTests
//
//  Dec 11 consumables: «Набор садовника» (greenhouse_kit: seeds + nectar, locked-tier seeds swapped for the best
//  open tier) and «Мешок бросков» (board_rolls: rolls into the active board event, gems when none runs).
//  The grant path mirrors StoreService.grant (Economy.grant + the per-product step). In-memory SaveStore.
//

import XCTest
@testable import BugRestorers

@MainActor
final class IAPBundleTests: XCTestCase {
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

    private let boardJSON = #"[{"id":"board_iap","type":"board","start":"2027-02-01T00:00:00Z","end":"2027-02-15T00:00:00Z","params":{"laps":15}}]"#

    private func makeEvents(now: String) -> LiveEvents {
        rc.overrides[RCKey.eventsSchedule.rawValue] = boardJSON
        let events = LiveEvents(store: store, rc: rc, economy: economy, clock: ServerClock(store: store))
        events.nowOverride = ISODate.parse(now) ?? Date()
        return events
    }

    func testProductIdsPricesAndContents() {
        XCTAssertEqual(ProductID.greenhouseKit.storeId, "com.dawnwell.bugrestorers.greenhouse_kit")
        XCTAssertEqual(ProductID.boardRolls.storeId, "com.dawnwell.bugrestorers.board_rolls")
        XCTAssertEqual(ProductID(storeId: "com.dawnwell.bugrestorers.board_rolls"), .boardRolls)
        XCTAssertEqual(ProductID.greenhouseKit.kind, .consumable)
        XCTAssertEqual(ProductID.boardRolls.kind, .consumable)
        XCTAssertEqual(ProductID.greenhouseKit.fallbackPriceUSD, 2.99)
        XCTAssertEqual(ProductID.boardRolls.fallbackPriceUSD, 4.99)

        let kit = ProductID.greenhouseKit.contents
        XCTAssertEqual(kit.seeds.values.reduce(0, +), 5)
        XCTAssertEqual(kit.nectar, 90)
        for id in kit.seeds.keys {
            let p = GreenhouseCatalog.plant(id)
            XCTAssertNotNil(p, "\(id) is a real plant")
            XCTAssertGreaterThanOrEqual(p?.tier ?? 0, 3, "kit seeds are rare (tier 3+)")
        }
        XCTAssertEqual(ProductID.boardRolls.contents.boardRolls, 100)
        XCTAssertFalse(ProductID.greenhouseKit.contents.displayItems.isEmpty)
        XCTAssertFalse(ProductID.boardRolls.contents.displayItems.isEmpty)

        // Better per roll than the gem packs: $4.99 of gems (gems_s) buys ~73 rolls at 10 rolls / 60 gems.
        let gemRolls = ProductID.gemsS.gemsAmount * 10 / 60
        XCTAssertGreaterThan(ProductID.boardRollsAmount, gemRolls)
        XCTAssertEqual(ProductID.boardRollsFallbackGems, ProductID.gemsS.gemsAmount)
    }

    func testRewardBundleNewFieldsRoundTrip() throws {
        let r = ProductID.greenhouseKit.contents + ProductID.boardRolls.contents
        let back = try JSONDecoder().decode(RewardBundle.self, from: JSONEncoder().encode(r))
        XCTAssertEqual(back, r)
        let old = try JSONDecoder().decode(RewardBundle.self, from: Data(#"{"coins":5}"#.utf8))
        XCTAssertTrue(old.seeds.isEmpty)
        XCTAssertEqual(old.nectar, 0)
        XCTAssertEqual(old.boardRolls, 0)
        XCTAssertTrue(r.summary.contains("seeds:5"))
        XCTAssertTrue(r.summary.contains("board_rolls:100"))
    }

    func testGreenhouseKitGrantsSeedsAndNectar() {
        let gh = Greenhouse(store: store, rc: rc, economy: economy)
        store.update { $0.maxLevel = 30; $0.greenhouse.nectar = 4 }
        // Fresh greenhouse: only tier 1 is open, so every kit seed becomes a tier-1 seed (plantable now).
        var reward = ProductID.greenhouseKit.contents
        reward.seeds = gh.kitSeeds(reward.seeds)
        XCTAssertEqual(reward.seeds.values.reduce(0, +), 5)
        XCTAssertTrue(reward.seeds.keys.allSatisfy { GreenhouseCatalog.plant($0)?.tier == 1 })
        economy.grant(reward, source: .iap)
        XCTAssertEqual(store.state.greenhouse.nectar, 94)
        XCTAssertEqual(store.state.greenhouse.seeds.values.reduce(0, +), 5)
        XCTAssertEqual(reward.boardRolls, 0)

        // Tiers 1-2 complete -> tier 3 open: tier-3 seeds stay, tier 4-5 seeds become tier-3 seeds.
        store.update { s in
            for p in GreenhouseCatalog.plants where p.tier <= 2 { s.greenhouse.harvests[p.id] = 10 }
        }
        XCTAssertTrue(gh.isTierOpen(3))
        XCTAssertFalse(gh.isTierOpen(4))
        let seeds = gh.kitSeeds(ProductID.greenhouseKitSeeds)
        XCTAssertEqual(seeds.values.reduce(0, +), 5)
        XCTAssertGreaterThanOrEqual(seeds["hibiscus"] ?? 0, 1)
        XCTAssertGreaterThanOrEqual(seeds["magnolia"] ?? 0, 1)
        XCTAssertTrue(seeds.keys.allSatisfy { GreenhouseCatalog.plant($0)?.tier == 3 })
        XCTAssertEqual(gh.kitSeeds(ProductID.greenhouseKitSeeds), seeds, "deterministic")
    }

    func testBoardRollsGoToTheActiveBoardEvent() {
        let events = makeEvents(now: "2027-02-03T10:00:00Z")
        guard let e = events.activeBoardEvent else { return XCTFail("board event active") }
        events.startTokenEvent(e)
        let before = events.eventTokenCount(e)
        let gemsBefore = economy.gems
        XCTAssertTrue(events.grantPurchasedBoardRolls(ProductID.boardRolls.contents.boardRolls))
        XCTAssertEqual(events.eventTokenCount(e), before + 100)
        // Economy.grant leaves rolls to StoreService / LiveEvents (no double grant, no gems).
        economy.grant(ProductID.boardRolls.contents, source: .iap)
        XCTAssertEqual(events.eventTokenCount(e), before + 100)
        XCTAssertEqual(economy.gems, gemsBefore)
        XCTAssertNotNil(BoardMultiplier.available(rolls: events.eventTokenCount(e)).firstIndex(of: 10), "x10 unlocked")
    }

    func testBoardRollsWithoutAnEventFallBackToGems() {
        let events = makeEvents(now: "2027-03-01T10:00:00Z")
        XCTAssertNil(events.activeBoardEvent)
        XCTAssertFalse(events.grantPurchasedBoardRolls(100), "no board event: StoreService grants gems instead")
        // The StoreService fallback step.
        let gemsBefore = economy.gems
        economy.grant(.gems(ProductID.boardRollsFallbackGems), source: .iap)
        XCTAssertEqual(economy.gems, gemsBefore + 440)
    }

    // MARK: Gem piggy bank (gem_piggy $2.99)

    func testGemPiggyProductAndConfig() {
        XCTAssertEqual(ProductID.gemPiggy.storeId, "com.dawnwell.bugrestorers.gem_piggy")
        XCTAssertEqual(ProductID(storeId: "com.dawnwell.bugrestorers.gem_piggy"), .gemPiggy)
        XCTAssertEqual(ProductID.gemPiggy.kind, .consumable)
        XCTAssertEqual(ProductID.gemPiggy.fallbackPriceUSD, 2.99)
        XCTAssertEqual(ProductID.gemPiggy.contents, .empty, "the gems inside are set at grant time")
        XCTAssertFalse(ProductID.gemPiggy.isGemPack, "no first-purchase x2")
        XCTAssertEqual(economy.gemPiggyConfig, GemPiggyConfig(enabled: true, perWin: 5, threeStarBonus: 2, cap: 360, minOpen: 250))
        // Round 14: a full piggy against the real packs next to it in price ($0.99 / 80 and $4.99 / 440): ~x1.36.
        let neighbours = [ProductID.gemsXS, .gemsS].map { GemPackDeal(gems: $0.gemsAmount, price: $0.fallbackPriceUSD) }
        XCTAssertGreaterThan(GemPiggyValue.ratio(piggyGems: 360, piggyPrice: ProductID.gemPiggy.fallbackPriceUSD, packs: neighbours), 1.3)
        XCTAssertNotNil(RCFallbacks.values[RCKey.gemPiggy.rawValue])
        // Partial / odd RC: missing keys keep defaults, min_open never above the cap.
        rc.overrides[RCKey.gemPiggy.rawValue] = #"{"per_win":5,"cap":30}"#
        XCTAssertEqual(economy.gemPiggyConfig, GemPiggyConfig(enabled: true, perWin: 5, threeStarBonus: 2, cap: 30, minOpen: 30))
    }

    func testGemPiggyAccruesPerWinUpToTheCap() {
        XCTAssertEqual(economy.gemPiggyGems, 0)
        XCTAssertEqual(economy.addWinToGemPiggy(stars: 1), 5)
        XCTAssertEqual(economy.addWinToGemPiggy(stars: 2), 5)
        XCTAssertEqual(economy.addWinToGemPiggy(stars: 3), 7, "+2 for 3 stars")
        XCTAssertEqual(economy.gemPiggyGems, 17)
        XCTAssertFalse(economy.gemPiggyCanOpen)

        store.update { $0.purchases.gemPiggy = 359 }
        XCTAssertFalse(economy.gemPiggyIsFull)
        XCTAssertEqual(economy.addWinToGemPiggy(stars: 3), 1, "capped at 360")
        XCTAssertTrue(economy.gemPiggyIsFull)
        XCTAssertEqual(economy.addWinToGemPiggy(stars: 3), 0, "full: nothing more")
        XCTAssertEqual(economy.gemPiggyGems, 360)

        rc.overrides[RCKey.gemPiggy.rawValue] = #"{"enabled":false}"#
        store.update { $0.purchases.gemPiggy = 50 }
        XCTAssertEqual(economy.addWinToGemPiggy(stars: 3), 0, "disabled: no accrual")
        XCTAssertFalse(economy.gemPiggyCanOpen, "disabled: not for sale")
    }

    func testGemPiggyFillsOnLevelWins() {
        let r1 = economy.completeLevel(level: 1, stars: 2, attempt: 1, durationSec: 60, hardness: 0)
        XCTAssertEqual(r1.piggyGemsAdded, 5)
        let r2 = economy.completeLevel(level: 2, stars: 3, attempt: 1, durationSec: 60, hardness: 0)
        XCTAssertEqual(r2.piggyGemsAdded, 7)
        XCTAssertEqual(economy.gemPiggyGems, 12)
        XCTAssertEqual(r1.reward.gems, 0, "the piggy gems are not paid with the win")
    }

    func testGemPiggyMinimumAndPurchaseReset() {
        store.update { $0.purchases.gemPiggy = 249 }
        XCTAssertFalse(economy.gemPiggyCanOpen, "below min_open 250")
        economy.addWinToGemPiggy(stars: 1)
        XCTAssertEqual(economy.gemPiggyGems, 254)
        XCTAssertTrue(economy.gemPiggyCanOpen)

        // The StoreService.grant steps for gem_piggy: payout = the gems inside, the piggy emptied with the tx id.
        let gemsBefore = economy.gems
        var reward = ProductID.gemPiggy.contents
        reward.gems = economy.gemPiggyPayout
        XCTAssertEqual(reward.gems, 254)
        store.update { s in
            s.purchases.processedTransactionIds.append("piggy_tx_1")
            s.purchases.gemPiggy = 0
        }
        economy.grant(reward, source: .iap)
        XCTAssertEqual(economy.gems, gemsBefore + 254)
        XCTAssertEqual(economy.gemPiggyGems, 0)
        XCTAssertFalse(economy.gemPiggyCanOpen)
        // A late / restored transaction with an empty piggy still pays the minimum it was sold at.
        XCTAssertEqual(economy.gemPiggyPayout, 250)
        // A full piggy pays the cap.
        store.update { $0.purchases.gemPiggy = 500 }
        XCTAssertEqual(economy.gemPiggyPayout, 360)
    }

    func testGemPiggyStateDecodesWithDefault() throws {
        let old = try JSONDecoder().decode(PurchaseState.self, from: Data(#"{"noAds":true}"#.utf8))
        XCTAssertEqual(old.gemPiggy, 0)
        var s = PurchaseState()
        s.gemPiggy = 77
        let back = try JSONDecoder().decode(PurchaseState.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back.gemPiggy, 77)
    }
}
