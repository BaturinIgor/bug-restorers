//
//  GreenhouseTests.swift
//  BugRestorersTests
//
//  «Теплица» (Greenhouse.swift, docs/16): growth timing on an injected clock (stages, watering, ad skip,
//  gems, the clock guard), idempotent harvest, plot / tier unlocks, herbarium milestones granted once,
//  daily seed, petals and nectar, old saves. In-memory SaveStore.
//

import XCTest
@testable import BugRestorers

@MainActor
final class GreenhouseTests: XCTestCase {
    var store: SaveStore!
    var rc: RemoteConfigService!
    var economy: Economy!
    var gh: Greenhouse!
    let t0 = Date(timeIntervalSince1970: 1_900_000_000)

    override func setUp() async throws {
        try await super.setUp()
        store = SaveStore(fileURL: nil, cloudSync: false)
        rc = RemoteConfigService(useFirebase: false)
        Analytics.isEnabled = false
        let s = store!
        Analytics.stateProvider = { s.state }
        economy = Economy(store: store, rc: rc)
        gh = Greenhouse(store: store, rc: rc, economy: economy)
        gh.nowOverride = t0
        gh.random = { 0.99 }   // no visitors unless a test asks for one
        store.update { $0.maxLevel = 30; $0.coins = 10_000 }
    }

    private func advance(minutes: Double) { gh.nowOverride = (gh.nowOverride ?? t0).addingTimeInterval(minutes * 60) }

    // MARK: Config

    func testBundledConfigMatchesTheDoc() {
        let c = gh.config
        XCTAssertEqual(c.minLevel, 18)
        XCTAssertEqual(c.startPlots, 3)
        XCTAssertEqual(c.maxPlots, 9)
        XCTAssertEqual(c.tiers.count, 5)
        XCTAssertEqual(GreenhouseCatalog.plants.count, 40)
        XCTAssertEqual(Set(GreenhouseCatalog.plants.map(\.id)).count, 40, "plant ids are unique")
        for t in 1...5 { XCTAssertEqual(GreenhouseCatalog.plants(tier: t).count, 8) }
        XCTAssertEqual(c.ladder.last?.pages, 40)
        XCTAssertEqual(c.ladder.last?.reward.skins, [Greenhouse.grandSkin])
    }

    func testLockedBelowMinLevel() {
        store.update { $0.maxLevel = 10 }
        XCTAssertFalse(gh.isUnlocked)
        XCTAssertFalse(gh.plant("daisy", in: 0))
        store.update { $0.maxLevel = 18 }
        XCTAssertTrue(gh.isUnlocked)
    }

    // MARK: Growth

    func testGrowthStagesFollowTheClock() {
        XCTAssertTrue(gh.plant("buttercup", in: 0))            // 60 min, 30 coins
        XCTAssertEqual(economy.coins, 10_000 - 30)
        XCTAssertEqual(gh.stage(0), 1)
        XCTAssertFalse(gh.isReady(0))
        advance(minutes: 25)
        XCTAssertEqual(gh.stage(0), 2)
        advance(minutes: 20)
        XCTAssertEqual(gh.stage(0), 3)
        advance(minutes: 14)
        XCTAssertFalse(gh.isReady(0))
        advance(minutes: 1.01)
        XCTAssertTrue(gh.isReady(0))
        XCTAssertEqual(gh.stage(0), 4)
    }

    func testWateringOncePerPlantCutsTwentyPercent() {
        XCTAssertTrue(gh.plant("buttercup", in: 0))
        XCTAssertTrue(gh.water(0))
        XCTAssertFalse(gh.water(0), "one watering per plant")
        XCTAssertEqual(gh.secondsLeft(0), 48 * 60, accuracy: 1)
    }

    func testAdSkipIsCappedPerDay() {
        XCTAssertTrue(gh.plant("buttercup", in: 0))
        XCTAssertTrue(gh.plant("dandelion", in: 1))
        let cap = gh.config.adDailyCap
        XCTAssertTrue(gh.adSkip(0))                            // 60 -> 15 min
        XCTAssertEqual(gh.secondsLeft(0), 15 * 60, accuracy: 1)
        for _ in 1..<cap { XCTAssertTrue(gh.adSkip(1) || gh.adSkip(0)) }
        XCTAssertEqual(gh.adSkipsLeft, 0)
        XCTAssertFalse(gh.adSkip(1))
        advance(minutes: 24 * 60)
        gh.rollover()
        XCTAssertEqual(gh.adSkipsLeft, cap, "a new day gives the skips back")
    }

    func testGemsFinishNow() {
        store.update { $0.gems = 100 }
        XCTAssertTrue(gh.plant("buttercup", in: 0))
        XCTAssertEqual(gh.gemCost(0), 8)                        // 60 min / 8 per gem
        XCTAssertTrue(gh.finishWithGems(0))
        XCTAssertEqual(economy.gems, 92)
        XCTAssertTrue(gh.isReady(0))
        XCTAssertEqual(gh.gemCost(0), 0)
        XCTAssertEqual(GreenhouseRules.gemCost(secondsLeft: 30, minutesPerGem: 8), 1)
    }

    func testClockMovedBackBlocksHarvest() {
        XCTAssertTrue(gh.plant("daisy", in: 0))
        advance(minutes: 11)
        gh.rollover()                                          // high-water mark = now
        XCTAssertTrue(gh.isReady(0))
        gh.nowOverride = t0.addingTimeInterval(-5 * 3_600)    // clock moved back past the tolerance
        XCTAssertFalse(gh.isReady(0))
        XCTAssertNil(gh.harvest(0))
    }

    // MARK: Harvest

    func testHarvestIsIdempotent() {
        XCTAssertTrue(gh.plant("daisy", in: 0))
        XCTAssertNil(gh.harvest(0), "not ready yet")
        advance(minutes: 10)
        let h = gh.harvest(0)
        XCTAssertNotNil(h)
        XCTAssertEqual(h?.nectar, 1)
        XCTAssertEqual(h?.petals, 2)
        XCTAssertNil(gh.harvest(0), "a second tap grants nothing")
        XCTAssertEqual(gh.harvests("daisy"), 1)
        XCTAssertEqual(gh.state.nectar, 1)
        XCTAssertEqual(gh.state.petals, 2)
        XCTAssertTrue(gh.plots[0].isEmpty)
        // after a relaunch (state re-decoded) the plot stays empty
        let data = SaveStore.encode(store.state)
        let back = data.flatMap { SaveStore.decode($0) }
        XCTAssertEqual(back?.greenhouse.harvests["daisy"], 1)
        XCTAssertNil(back?.greenhouse.plots.first?.plant)
    }

    func testFreeSeedIsUsedBeforeCoins() {
        store.update { $0.greenhouse.seeds["daisy"] = 1 }
        XCTAssertTrue(gh.plant("daisy", in: 0))
        XCTAssertEqual(economy.coins, 10_000)
        XCTAssertEqual(gh.freeSeeds("daisy"), 0)
        XCTAssertTrue(gh.plant("daisy", in: 1))
        XCTAssertEqual(economy.coins, 10_000 - 30)
        XCTAssertFalse(gh.plant("daisy", in: 1), "plot is busy")
        XCTAssertFalse(gh.plant("daisy", in: 3), "only 3 plots at the start")
    }

    func testNoCoinsNoSeed() {
        store.update { $0.coins = 10 }
        XCTAssertFalse(gh.plant("daisy", in: 0))
        XCTAssertTrue(gh.plots[0].isEmpty)
        XCTAssertEqual(economy.coins, 10)
    }

    func testVisitorGrantsItsReward() {
        rc.overrides["greenhouse"] = #"{"min_level":1,"tiers":[{"seed":1,"need":1,"nectar":0,"petals":0,"visitor":1,"unlock_pages":0}],"visitor_pool":[{"reward":{"gems":5},"weight":1}]}"#
        gh.invalidateConfig()
        gh.random = { 0.0 }
        XCTAssertTrue(gh.plant("daisy", in: 0))
        advance(minutes: 11)
        let h = gh.harvest(0)
        XCTAssertEqual(h?.visitor?.reward.gems, 5)
        XCTAssertEqual(economy.gems, 5)
    }

    // MARK: Unlocks

    func testPlotsUnlockForCoinsAndLevel() {
        store.update { $0.maxLevel = 19 }
        XCTAssertEqual(gh.plotCount, 3)
        XCTAssertFalse(gh.buyPlot(), "the 4th plot needs level 20")
        store.update { $0.maxLevel = 20 }
        XCTAssertTrue(gh.buyPlot())
        XCTAssertEqual(gh.plotCount, 4)
        XCTAssertEqual(economy.coins, 10_000 - 500)
        XCTAssertTrue(gh.plant("daisy", in: 3))
    }

    func testTiersOpenAfterPagesOfThePreviousTier() {
        XCTAssertTrue(gh.isTierOpen(1))
        XCTAssertFalse(gh.isTierOpen(2))
        XCTAssertFalse(gh.plant("tulip", in: 0))
        let need = gh.config.tier(1).need
        let open2 = gh.config.tier(2).unlockPages
        store.update { s in
            for p in GreenhouseCatalog.plants(tier: 1).prefix(open2 - 1) { s.greenhouse.harvests[p.id] = need }
        }
        XCTAssertFalse(gh.isTierOpen(2))
        store.update { s in s.greenhouse.harvests[GreenhouseCatalog.plants(tier: 1)[open2 - 1].id] = need }
        XCTAssertTrue(gh.isTierOpen(2))
        XCTAssertFalse(gh.isTierOpen(3))
        XCTAssertTrue(gh.plant("tulip", in: 0))
    }

    // MARK: Herbarium

    func testMilestonesAreGrantedOnce() {
        let first = gh.config.ladder[0]
        store.update { s in
            for p in GreenhouseCatalog.plants(tier: 1).prefix(first.pages - 1) { s.greenhouse.harvests[p.id] = 2 }
            s.greenhouse.harvests["poppy"] = 1
        }
        let gems0 = economy.gems
        XCTAssertTrue(gh.grantMilestones().isEmpty)
        XCTAssertTrue(gh.plant("poppy", in: 0))
        advance(minutes: 31)
        let h = gh.harvest(0)
        XCTAssertEqual(h?.pageCompleted, true)
        XCTAssertEqual(h?.milestones.map(\.pages), [first.pages])
        XCTAssertEqual(economy.gems, gems0 + first.reward.gems)
        XCTAssertTrue(gh.grantMilestones().isEmpty, "never twice")
        XCTAssertEqual(economy.gems, gems0 + first.reward.gems)
        XCTAssertEqual(gh.pagesDone, first.pages)
    }

    func testFullHerbariumGivesTheGrandSkin() {
        store.update { s in for p in GreenhouseCatalog.plants { s.greenhouse.harvests[p.id] = 9 } }
        let got = gh.grantMilestones()
        XCTAssertEqual(got.count, gh.config.ladder.count)
        XCTAssertEqual(gh.pagesDone, 40)
        XCTAssertTrue(store.state.greenhouse.milestones.contains(40))
    }

    // MARK: Daily gift, petals, nectar

    func testDailySeedOncePerDay() {
        XCTAssertTrue(gh.dailyGiftAvailable)
        let p = gh.claimDailyGift()
        XCTAssertNotNil(p)
        XCTAssertEqual(p?.tier, 1)
        XCTAssertFalse(gh.dailyGiftAvailable)
        XCTAssertNil(gh.claimDailyGift())
        advance(minutes: 24 * 60)
        XCTAssertTrue(gh.dailyGiftAvailable)
    }

    func testPetalsBuyPacksAndNectarBuysLives() {
        store.update { $0.greenhouse.petals = 45; $0.greenhouse.nectar = 20; $0.lives = 1; $0.lifeRegenAnchor = Date() }
        let offer = gh.config.petalPacks[0]
        XCTAssertTrue(gh.exchangePetals(offer))
        XCTAssertEqual(gh.state.petals, 45 - offer.petals)
        XCTAssertEqual(economy.pendingPackCount(PackType(rawValue: offer.pack) ?? .common), 1)
        XCTAssertFalse(gh.exchangePetals(offer))
        XCTAssertTrue(gh.nectarToLife())
        XCTAssertEqual(gh.state.nectar, 20 - gh.config.nectarPerLife)
    }

    func testOldSaveDecodesWithEmptyGreenhouse() throws {
        var s = store.state
        s.greenhouse = GreenhouseState()
        let data = try XCTUnwrap(SaveStore.encode(s))
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        obj.removeValue(forKey: "greenhouse")
        let old = try JSONSerialization.data(withJSONObject: obj)
        let back = try XCTUnwrap(SaveStore.decode(old))
        XCTAssertEqual(back.greenhouse, GreenhouseState())
    }
}
