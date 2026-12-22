//
//  StoreHonestyTests.swift
//  BugRestorersTests
//
//  Review round 14, store stream: the double-purchase race, the wheel's config snapshot and odds, the piggy
//  value against real packs, unlimited lives on a full bar, the build version and the localized ATT text.
//

import XCTest
@testable import BugRestorers

@MainActor
final class StoreHonestyTests: XCTestCase {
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

    // MARK: Double purchase

    /// Holds a products load open until the test lets it go.
    private final class HeldLoad {
        var release: CheckedContinuation<Void, Never>?
        var calls = 0
    }

    /// The flag "a purchase is running" used to go up only after `await loadProducts()`: a second tap during
    /// the load passed the guard and reached `product.purchase()` too.
    func testSecondPurchaseIsRefusedWhileProductsAreStillLoading() async {
        let shop = StoreService(store: store, economy: economy)
        let held = HeldLoad()
        let entered = expectation(description: "the first purchase is waiting for the products")
        shop.productsLoader = {
            held.calls += 1
            entered.fulfill()
            await withCheckedContinuation { held.release = $0 }
        }
        XCTAssertNil(shop.purchaseInProgress)

        let first = Task { @MainActor in await shop.purchase(.gemsXS, placement: "test") }
        await fulfillment(of: [entered], timeout: 10)
        XCTAssertEqual(shop.purchaseInProgress, .gemsXS, "the flag is up before the first await")

        let second = await shop.purchase(.gemsXS, placement: "test")
        XCTAssertEqual(second, .failed(StoreService.busyReason))
        let other = await shop.purchase(.coinsS, placement: "test")
        XCTAssertEqual(other, .failed(StoreService.busyReason), "any product: one purchase at a time")
        XCTAssertEqual(held.calls, 1, "the refused taps never got as far as the load")
        XCTAssertNil(shop.lastFailure, "a refused double tap is not an error to report")

        held.release?.resume()
        let outcome = await first.value
        XCTAssertEqual(outcome, .failed("product_unavailable"), "no StoreKit products in unit tests")
        XCTAssertNil(shop.purchaseInProgress, "the flag comes down when the purchase ends")
    }

    // MARK: Lucky wheel

    private func setWheel(_ json: String, _ wheel: LuckyWheel) {
        rc.overrides[RCKey.luckyWheel.rawValue] = json
        wheel.dropConfigCache()
    }

    /// Remote Config changes while the wheel popup is open: the prize comes from the wheel on screen.
    func testSpinUsesTheConfigTheWheelWasDrawnFrom() throws {
        let wheel = LuckyWheel(store: store, rc: rc, economy: economy)
        store.update { $0.maxLevel = 50 }
        setWheel(#"{"min_level":1,"ad_spins":2,"pity":0,"sectors":[{"reward":{"coins":11},"weight":1},{"reward":{"coins":22},"weight":1},{"reward":{"gems":7},"weight":1,"big":true}]}"#, wheel)
        let shown = wheel.config
        XCTAssertEqual(shown.sectors.count, 3)

        // New prizes arrive and the 60 s cache runs out while the popup is still open.
        setWheel(#"{"min_level":1,"ad_spins":2,"pity":0,"sectors":[{"reward":{"coins":999},"weight":1},{"reward":{"coins":888},"weight":1}]}"#, wheel)
        XCTAssertEqual(wheel.config.sectors.count, 2)

        wheel.random = { 0.99 }   // the last sector
        let coins = economy.coins, gems = economy.gems
        let index = try XCTUnwrap(wheel.spin(.free, snapshot: shown))
        XCTAssertEqual(index, 2, "the index of the wheel on screen (the new config has no sector 2)")
        XCTAssertEqual(economy.gems, gems + 7, "the prize the pointer stops on")
        XCTAssertEqual(economy.coins, coins, "not a prize of the new config")

        // Without a snapshot (old call sites) the current config is used, as before.
        wheel.random = { 0 }
        let adIndex = try XCTUnwrap(wheel.spin(.ad))
        XCTAssertEqual(adIndex, 0)
        XCTAssertEqual(economy.coins, coins + 999)
    }

    func testWheelOddsAddUpAndMergeEqualPrizes() throws {
        let wheel = LuckyWheel(store: store, rc: rc, economy: economy)
        wheel.dropConfigCache()
        let rows = wheel.config.oddsRows
        XCTAssertEqual(rows.count, wheel.config.sectors.count, "the shipped wheel has no repeated prize")
        XCTAssertEqual(rows.reduce(0) { $0 + $1.percent }, 100, accuracy: 0.0001)
        XCTAssertEqual(rows.filter(\.big).count, 1)
        let total = wheel.config.sectors.reduce(0) { $0 + $1.weight }
        let big = try XCTUnwrap(wheel.config.sectors.first { $0.big == true })
        XCTAssertEqual(try XCTUnwrap(rows.first(where: \.big)).percent, big.weight / total * 100, accuracy: 0.0001)
        XCTAssertEqual(wheel.config.guaranteedBigEvery, wheel.config.pity)

        let c = LuckyWheelConfig(pity: 0, sectors: [
            WeightedReward(reward: .coins(40), weight: 1),
            WeightedReward(reward: .gems(10), weight: 1, big: true),
            WeightedReward(reward: .coins(40), weight: 1),
            WeightedReward(reward: .coins(500), weight: 0)
        ])
        XCTAssertEqual(c.oddsRows.count, 2, "equal prizes are one line, a zero-weight sector is no line")
        XCTAssertEqual(c.oddsRows[0].reward, .coins(40))
        XCTAssertEqual(c.oddsRows[0].percent, 200.0 / 3, accuracy: 0.0001)
        XCTAssertEqual(c.oddsRows[1].percent, 100.0 / 3, accuracy: 0.0001)
        XCTAssertEqual(c.guaranteedBigEvery, 0, "pity 0: no guarantee")
        XCTAssertEqual(LuckyWheelConfig(pity: 12, sectors: [WeightedReward(reward: .coins(1), weight: 1)]).guaranteedBigEvery, 0,
                       "no big sector: no guarantee")
        XCTAssertTrue(LuckyWheelConfig(sectors: []).oddsRows.isEmpty)
    }

    // MARK: Gem piggy value

    func testPiggyIsComparedWithTheRealPacksNextToItInPrice() {
        let xs = GemPackDeal(gems: 80, price: 0.99), s = GemPackDeal(gems: 440, price: 4.99)
        let m = GemPackDeal(gems: 930, price: 9.99), whale = GemPackDeal(gems: 100_000, price: 99.99)
        // A full piggy: 360 / 2.99 = 120.4 per dollar against the better neighbour, 440 / 4.99 = 88.2.
        XCTAssertEqual(GemPiggyValue.ratio(piggyGems: 360, piggyPrice: 2.99, packs: [xs, s, m]), 1.365, accuracy: 0.01)
        XCTAssertEqual(GemPiggyValue.ratio(piggyGems: 360, piggyPrice: 2.99, packs: [whale, m, s, xs]), 1.365, accuracy: 0.01,
                       "a pack 30 times the price is not what the piggy is compared with")
        // Just openable (250): no better than the $4.99 pack, so no ribbon (the card shows it above 1.05).
        XCTAssertLessThan(GemPiggyValue.ratio(piggyGems: 250, piggyPrice: 2.99, packs: [xs, s]), 1)
        // The packs still give x2 on the first purchase: the piggy is the worse deal.
        let x2 = [GemPackDeal(gems: 160, price: 0.99), GemPackDeal(gems: 880, price: 4.99)]
        XCTAssertLessThan(GemPiggyValue.ratio(piggyGems: 360, piggyPrice: 2.99, packs: x2), 1)
        // One neighbour only; a pack at the same price is a neighbour.
        XCTAssertEqual(GemPiggyValue.ratio(piggyGems: 360, piggyPrice: 2.99, packs: [xs]), 1.49, accuracy: 0.01)
        XCTAssertEqual(GemPiggyValue.ratio(piggyGems: 360, piggyPrice: 2.99, packs: [GemPackDeal(gems: 300, price: 2.99)]), 1.2, accuracy: 0.001)
        // Nothing to compare.
        XCTAssertEqual(GemPiggyValue.ratio(piggyGems: 360, piggyPrice: 2.99, packs: []), 0)
        XCTAssertEqual(GemPiggyValue.ratio(piggyGems: 0, piggyPrice: 2.99, packs: [xs]), 0)
        XCTAssertEqual(GemPiggyValue.ratio(piggyGems: 360, piggyPrice: 0, packs: [xs]), 0)
        XCTAssertEqual(GemPiggyValue.ratio(piggyGems: 360, piggyPrice: 2.99, packs: [GemPackDeal(gems: 0, price: 0.99)]), 0)
    }

    func testPiggyRibbonFollowsWhatThePurchaseGivesNow() {
        let shop = StoreService(store: store, economy: economy)
        XCTAssertEqual(shop.gemPiggyValueRatio, 0, "an empty piggy cannot be opened: no claim")
        let config = economy.gemPiggyConfig
        store.update { $0.purchases.gemPiggy = config.cap }
        XCTAssertTrue(economy.gemPiggyCanOpen)
        XCTAssertTrue(shop.firstPurchaseBonusAvailable(.gemsXS))
        XCTAssertLessThan(shop.gemPiggyValueRatio, 1.05, "first-purchase x2 packs beat the piggy: no ribbon")
        store.update { $0.purchases.gemPackBonusUsed = ProductID.gemPacks.map(\.rawValue) }
        XCTAssertGreaterThan(shop.gemPiggyValueRatio, 1.3, "full piggy vs the $0.99 and $4.99 packs at list prices")
        store.update { $0.purchases.gemPiggy = config.minOpen }
        XCTAssertLessThan(shop.gemPiggyValueRatio, 1.05, "250 gems for $2.99 is no better than a pack")
    }

    // MARK: Unlimited lives on a full bar

    func testUnlimitedLivesAreNotSoldOnAFullBar() {
        let shop = StoreService(store: store, economy: economy)
        let full = economy.maxLives
        store.update { $0.lives = full; $0.lifeRegenAnchor = Date() }
        XCTAssertTrue(rc.bool(.livesFullSaleGuard), "on by default")
        XCTAssertTrue(economy.unlimitedLivesSaleBlocked)
        XCTAssertFalse(shop.canPurchase(.livesUnlimited1h))

        store.update { $0.lives = 1; $0.lifeRegenAnchor = Date() }
        XCTAssertFalse(economy.unlimitedLivesSaleBlocked)
        XCTAssertTrue(shop.canPurchase(.livesUnlimited1h))

        // Kill switch: the old behaviour (always on sale).
        store.update { $0.lives = full; $0.lifeRegenAnchor = Date() }
        rc.overrides[RCKey.livesFullSaleGuard.rawValue] = "false"
        XCTAssertFalse(economy.unlimitedLivesSaleBlocked)
        XCTAssertTrue(shop.canPurchase(.livesUnlimited1h))
    }

    // MARK: Build version and Info.plist strings

    /// 1.1.0 is live. The version comes from BugRestorers/project.yml; the CI default used to be a string in the
    /// workflow, so the build after a release kept the released version.
    func testBuildVersionIsAboveTheReleasedOne() throws {
        let version = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        let parts = version.split(separator: ".").map { Int($0) }
        XCTAssertTrue((2...3).contains(parts.count) && !parts.contains(nil), "x.y or x.y.z, got \(version)")
        let n = parts.compactMap { $0 } + [0, 0, 0]
        XCTAssertTrue((n[0], n[1], n[2]) > (1, 1, 0), "the build version \(version) must be above the released 1.1.0")
    }

    /// InfoPlist.xcstrings must really reach the app bundle: one InfoPlist.strings per language with the text
    /// of the tracking prompt (the Info.plist value alone is English for everyone).
    func testTrackingPromptIsLocalizedInEveryLanguage() throws {
        let key = "NSUserTrackingUsageDescription"
        let english = try XCTUnwrap(Bundle.main.infoDictionary?[key] as? String)
        XCTAssertFalse(english.isEmpty)
        var texts: [String: String] = [:]
        for lang in AppLanguage.supported {
            let code = lang.rawValue
            let path = Bundle.main.path(forResource: "InfoPlist", ofType: "strings", inDirectory: nil, forLocalization: code)
            let table = path.flatMap { NSDictionary(contentsOfFile: $0) as? [String: String] }
            let text = table?[key] ?? ""
            XCTAssertFalse(text.isEmpty, "\(code).lproj/InfoPlist.strings has no \(key)")
            texts[code] = text
        }
        XCTAssertEqual(texts.count, 20)
        XCTAssertEqual(texts["en"], english, "en.lproj equals the base Info.plist")
        XCTAssertEqual(Set(texts.values).count, texts.count, "every language has its own text")
        XCTAssertTrue(texts["ru"]?.contains("реклам") == true)
    }

    /// The new and changed strings of this stream exist in all 20 languages with the same placeholders.
    func testStoreStringsInEveryLanguage() throws {
        let keys = ["wheel.jackpot", "pass.guard.next", "pass.guard.reach", "pass.guard.gems_to_prize", "offer.worth_inside",
                    "lives.unlimited.full_note", "wheel.odds.note", "wheel.odds.pity"]
        func placeholders(_ s: String) -> Int { s.components(separatedBy: "%ld").count + s.components(separatedBy: "%@").count }
        let en = try XCTUnwrap(CoreLocale.lprojBundle(for: "en"))
        for lang in AppLanguage.supported {
            let bundle = try XCTUnwrap(CoreLocale.lprojBundle(for: lang.rawValue), lang.rawValue)
            for key in keys {
                let text = bundle.localizedString(forKey: key, value: nil, table: "Localizable")
                XCTAssertNotEqual(text, key, "\(lang.rawValue): \(key) is missing")
                XCTAssertFalse(text.contains("…"), "\(lang.rawValue): \(key)")
                XCTAssertEqual(placeholders(text), placeholders(en.localizedString(forKey: key, value: nil, table: "Localizable")),
                               "\(lang.rawValue): \(key) placeholders")
            }
            let jackpot = bundle.localizedString(forKey: "wheel.jackpot", value: nil, table: "Localizable").uppercased()
            for word in ["JACKPOT", "ДЖЕКПОТ", "잭팟", "แจ็กพอต", "GORDO", "İKRAMİYE"] {
                XCTAssertFalse(jackpot.contains(word), "\(lang.rawValue): the wheel's big prize is not a jackpot")
            }
        }
    }
}
