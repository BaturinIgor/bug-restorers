//
//  OnboardingShowcaseTests.swift
//  BugRestorersTests
//
//  docs/10 5.3 "Тесты": OnboardingTests (one beat per win, order of 2.2, time insurances of 2.6, quiet first
//  session for offers) and ShowcaseTests (two prices, Dream ETA, try-on limits, set-rest discount, archive).
//  In-memory SaveStore everywhere.
//

import XCTest
@testable import BugRestorers

@MainActor
final class OnboardingTests: XCTestCase {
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

    func testOneBeatPerWinInTheOrderOfTheScript() {
        let d = OnboardingDirector(store: store, rc: rc, economy: economy)
        let t0 = Date()
        d.nowOverride = t0
        store.update { $0.onboarding.sessionStartedAt = t0; $0.maxLevel = 4 }
        XCTAssertEqual(d.beatAfterWin(level: 3)?.id, .topBar)
        d.markShown(.topBar)
        XCTAssertNil(d.beatAfterWin(level: 3), "a shown beat does not come back")

        store.update { $0.maxLevel = 10 }
        XCTAssertEqual(d.beatAfterWin(level: 9)?.id, .today, "level 9 has two beats: one now, one queued")
        XCTAssertEqual(store.state.onboarding.queuedBeats, [BeatID.nextBug.rawValue])
        d.markShown(.today)
        XCTAssertEqual(d.beatAfterWin(level: 10)?.id, .firstPacks, "queued beats wait behind higher-priority ones")
        d.markShown(.firstPacks)
        XCTAssertEqual(d.beatAfterWin(level: 11)?.id, .nextBug)
        XCTAssertNil(d.beatAfterWin(level: 11))
    }

    func testTimeInsurancesForASlowPlayer() {
        let d = OnboardingDirector(store: store, rc: rc, economy: economy)
        let t0 = Date()
        d.nowOverride = t0
        store.update { $0.onboarding.sessionStartedAt = t0.addingTimeInterval(-27 * 60); $0.maxLevel = 12 }
        XCTAssertTrue(d.isFirstSession)
        let beat = d.beatAfterWin(level: 11)
        XCTAssertEqual(beat?.id, .raceTeaser, "22 min: race teaser by time (docs/10 2.6)")
        XCTAssertEqual(beat?.byTime, true)
        XCTAssertEqual(Set(store.state.onboarding.queuedBeats), [BeatID.goldenDoors.rawValue, BeatID.parcel.rawValue])
    }

    func testFirstSessionEndsAfterMaxMinutes() {
        let d = OnboardingDirector(store: store, rc: rc, economy: economy)
        let t0 = Date()
        d.nowOverride = t0
        store.update { $0.onboarding.sessionStartedAt = t0.addingTimeInterval(-46 * 60); $0.maxLevel = 12 }
        XCTAssertFalse(d.isFirstSession, "session_max_min 45")
        XCTAssertNil(d.beatAfterWin(level: 11), "no time insurances outside the first session")
    }

    func testNoOffersInTheFirstSession() {
        let shop = StoreService(store: store, economy: economy)
        let now = Date()
        store.update { $0.onboarding.sessionNumber = 1; $0.onboarding.firstSessionEnded = false }
        XCTAssertFalse(shop.coolersAllow(.starter, now: now), "offers_global.first_session_quiet")
        store.update { $0.onboarding.sessionNumber = 2; $0.onboarding.firstSessionEnded = true }
        XCTAssertTrue(shop.coolersAllow(.starter, now: now), "starter from the 2nd session (docs/10 change 14)")
    }
}

@MainActor
final class ShowcaseTests: XCTestCase {
    var store: SaveStore!
    var rc: RemoteConfigService!
    var economy: Economy!
    var showcase: Showcase!

    override func setUp() async throws {
        try await super.setUp()
        store = SaveStore(fileURL: nil, cloudSync: false)
        rc = RemoteConfigService(useFirebase: false)
        Analytics.isEnabled = false
        let s = store!
        Analytics.stateProvider = { s.state }
        economy = Economy(store: store, rc: rc)
        showcase = Showcase(store: store, rc: rc, economy: economy)
        showcase.nowOverride = showcase.launchDate.addingTimeInterval(86_400)
    }

    private var legend: ShowcaseItem? {
        showcase.items.first { $0.kind == .skin && $0.rarity == .legendary }
    }

    func testTwoPricesAndTheirLevels() {
        guard let item = legend else { return XCTFail("a legendary is on sale at launch") }
        XCTAssertEqual(item.id, "leg_starry_ant")
        XCTAssertEqual(showcase.hero?.id, item.id, "the newest legendary is the legend of the week")
        XCTAssertEqual(item.priceGems, 900)
        XCTAssertEqual(item.priceBlestki, 1500)
        store.update { $0.maxLevel = 9; $0.collectionStars = 1500 }
        XCTAssertFalse(showcase.buy(item, currency: .blestki), "blestki price from level 10")
        store.update { $0.maxLevel = 10 }
        XCTAssertFalse(showcase.buy(item, currency: .gems), "gems price from level 25")
        XCTAssertTrue(showcase.buy(item, currency: .blestki))
        XCTAssertEqual(economy.blestki, 0)
        XCTAssertTrue(economy.ownsSkin(item.id))
        XCTAssertEqual(showcase.item(item.id)?.isOwned, true)
    }

    func testDreamEtaFollowsTheSevenDayInflow() {
        guard let item = legend else { return XCTFail("a legendary is on sale at launch") }
        store.update { $0.collectionStars = 300 }
        showcase.setDream(item.id)
        XCTAssertEqual(showcase.dream?.id, item.id)
        XCTAssertEqual(showcase.etaDays(item), 1_200, "no inflow yet: at least 1 a day")
        economy.earnBlestki(70, source: "test")
        XCTAssertEqual(showcase.etaDays(item), 113, "(1500 - 370) / (70 / 7) rounded up")
        store.update { $0.collectionStars = 1_500 }
        XCTAssertNil(showcase.etaDays(item), "affordable now")
        XCTAssertTrue(showcase.dreamReached)
    }

    func testTryOnLimits() {
        let ids = ["leg_starry_ant", "set_royal_guard", "set_royal_king", "set_royal_lady"]
        // 10:00 local on a launch-week day: +20 h is the next local day, +25 h is past the per-item 24 h
        let t0 = Calendar.current.startOfDay(for: showcase.launchDate.addingTimeInterval(2 * 86_400)).addingTimeInterval(10 * 3_600)
        showcase.nowOverride = t0
        for id in ids.prefix(3) {
            XCTAssertTrue(showcase.canTryOn(id), id)
            showcase.startTryOn(TryOnPlan(skinId: id, level: 30, isReplay: false), placement: "test")
        }
        XCTAssertFalse(showcase.canTryOn(ids[3]), "tryon_daily_max 3")
        showcase.nowOverride = t0.addingTimeInterval(20 * 3_600)
        XCTAssertTrue(showcase.canTryOn(ids[3]), "a new day")
        XCTAssertFalse(showcase.canTryOn(ids[0]), "tryon_per_item_hours 24")
        showcase.nowOverride = t0.addingTimeInterval(25 * 3_600)
        XCTAssertTrue(showcase.canTryOn(ids[0]))
        economy.unlockSkin(ids[3], source: .exchange)
        XCTAssertFalse(showcase.canTryOn(ids[3]), "owned skins are not tried on")
    }

    func testSetRestDiscountForGemsOnly() {
        XCTAssertNil(showcase.items.first { $0.kind == .setRest }, "nothing of the set owned: no set rest offer")
        economy.unlockSkin("set_royal_guard", source: .exchange)
        XCTAssertEqual(showcase.setRestPriceGems("royal"), 1_280, "4 x 400 gems - 20%")
        XCTAssertEqual(showcase.setRestPriceBlestki("royal"), 2_400, "4 x 600 blestki, no discount")
        XCTAssertNotNil(showcase.items.first { $0.kind == .setRest && $0.setId == "royal" })
        store.update { $0.maxLevel = 25; $0.gems = 1_280 }
        XCTAssertTrue(showcase.buySetRest("royal", currency: .gems))
        XCTAssertEqual(economy.gems, 0)
        XCTAssertTrue(["set_royal_chancellor", "set_royal_empress", "set_royal_lady", "set_royal_king"].allSatisfy { economy.ownsSkin($0) })
        XCTAssertNil(showcase.setRestPriceGems("royal"))
    }

    func testSeasonalItemsAreArchivedAfterSixtyDays() {
        let t0 = showcase.launchDate
        let seasonal = ShowcaseItem(id: "winter_epic", kind: .skin, rarity: .epic, priceGems: 400, priceBlestki: 600,
                                    isOwned: false, releasedAt: t0, setId: "winter")
        let royal = ShowcaseItem(id: "set_royal_king", kind: .skin, rarity: .epic, priceGems: 400, priceBlestki: 600,
                                 isOwned: false, releasedAt: t0, setId: "royal")
        XCTAssertFalse(showcase.isArchived(seasonal, now: t0.addingTimeInterval(59 * 86_400)))
        XCTAssertTrue(showcase.isArchived(seasonal, now: t0.addingTimeInterval(61 * 86_400)))
        XCTAssertFalse(showcase.isArchived(royal, now: t0.addingTimeInterval(400 * 86_400)), "the royal set stays")
    }
}
