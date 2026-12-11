//
//  MonetizationTests.swift
//  BugRestorersTests
//
//  Gems (hard currency) sources and sinks, VIP subscription resolver and perks, season pass
//  platinum track and gem tier skip, monthly pass cycle, yearly album, gem offers, skins and
//  backward-compatible decoding of saves made before these features. In-memory SaveStore.
//

import XCTest
@testable import BugRestorers

@MainActor
final class MonetizationTests: XCTestCase {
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
        AppSession.shared.autoOfferShown = false
    }

    // MARK: Save compatibility

    func testOldSaveWithoutMonetizationFieldsDecodes() throws {
        let old = #"{"coins":500,"maxLevel":12,"purchases":{"noAds":true,"purchaseCount":2},"events":{"p":{"eventId":"p","type":"pass","goldTrack":true}}}"#
        let s = try JSONDecoder().decode(PlayerState.self, from: Data(old.utf8))
        XCTAssertEqual(s.coins, 500)
        XCTAssertEqual(s.gems, 0)
        XCTAssertEqual(s.vip, VIPState())
        XCTAssertFalse(s.vip.isActive(at: Date()))
        XCTAssertEqual(s.monthlyPass, MonthlyPassState())
        XCTAssertEqual(s.yearAlbum, YearAlbumState())
        XCTAssertTrue(s.ownedSkins.isEmpty)
        XCTAssertTrue(s.purchases.noAds)
        XCTAssertTrue(s.purchases.gemPackBonusUsed.isEmpty)
        XCTAssertFalse(s.purchases.pendingPassPlatinum)
        XCTAssertEqual(s.events["p"]?.goldTrack, true)
        XCTAssertEqual(s.events["p"]?.platinumTrack, false)

        // Round trip with the new fields.
        var n = s
        n.gems = 42
        n.vip.productId = "vip_yearly"
        n.vip.expiresAt = Date().addingTimeInterval(86_400)
        let data = try XCTUnwrap(SaveStore.encode(n))
        let back = try XCTUnwrap(SaveStore.decode(data))
        XCTAssertEqual(back.gems, 42)
        XCTAssertEqual(back.vip.productId, "vip_yearly")
        XCTAssertTrue(back.vip.isActive(at: Date()))
    }

    func testRewardBundleGemsAndSkins() throws {
        let r = try JSONDecoder().decode(RewardBundle.self, from: Data(#"{"gems":5,"skins":["vip_2027_02"],"coins":10}"#.utf8))
        XCTAssertEqual(r.gems, 5)
        XCTAssertEqual(r.skins, ["vip_2027_02"])
        XCTAssertEqual((r + .gems(3)).gems, 8)
        XCTAssertEqual((r + r).skins.count, 1, "skins are not duplicated")
        XCTAssertTrue(r.summary.contains("gems:5"))
        let doubled = (RewardBundle.coins(50) + .pack(.single) + .gems(5)).multiplied(by: 2)
        XCTAssertEqual(doubled.coins, 100)
        XCTAssertEqual(doubled.packCount(.single), 2)
        XCTAssertEqual(doubled.gems, 10)
    }

    // MARK: Gems

    func testGemsEarnSpendAndGrant() {
        economy.grant(.gems(100), source: .iap)
        XCTAssertEqual(economy.gems, 100)
        XCTAssertTrue(economy.spend(.gems, 30, item: "lives"))
        XCTAssertEqual(economy.gems, 70)
        XCTAssertFalse(economy.spend(.gems, 71, item: "continue"))
        XCTAssertEqual(economy.gems, 70)
        XCTAssertEqual(store.state.gems, 70, "persisted")
    }

    func testGemContinueEscalatesAndResetsPerAttempt() {
        rc.overrides["gems_continue_prices"] = "[29,59,99]"   // test the ladder logic, not the tuned RC prices
        economy.earn(.gems, 200, source: .other)
        _ = economy.startLevel(30)
        XCTAssertEqual(economy.gemContinuePrice, 29)
        XCTAssertTrue(economy.continueWithGems(level: 30))
        XCTAssertEqual(economy.gemContinuePrice, 59)
        XCTAssertTrue(economy.continueWithGems(level: 30))
        XCTAssertEqual(economy.gemContinuePrice, 99)
        XCTAssertTrue(economy.continueWithGems(level: 30))
        XCTAssertNil(economy.continueOffer(level: 30), "docs/09 1.1: at most 3 continues per attempt")
        XCTAssertFalse(economy.continueWithGems(level: 30))
        XCTAssertEqual(economy.gems, 200 - 29 - 59 - 99)
        _ = economy.startLevel(30)
        XCTAssertEqual(economy.gemContinuePrice, 29, "a new attempt starts the ladder again")
    }

    func testGemSinks() {
        economy.earn(.gems, 1_000, source: .other)
        XCTAssertTrue(economy.buyGoldPack("gold_s"))
        XCTAssertEqual(economy.coins, 800)
        XCTAssertEqual(economy.gems, 940)
        XCTAssertFalse(economy.buyGoldPack("nope"))

        XCTAssertTrue(economy.buyBoosterWithGems(.ladybug, count: 2))
        XCTAssertEqual(economy.boosterCount(.ladybug), 2)
        XCTAssertEqual(economy.gems, 940 - 2 * 29, "ladybug = 29 gems (RC gems_booster_prices)")

        store.update { s in
            s.lives = 1
            s.lifeRegenAnchor = Date()
        }
        XCTAssertTrue(economy.refillLivesWithGems())
        XCTAssertEqual(economy.lives, economy.maxLives)
        XCTAssertFalse(economy.refillLivesWithGems(), "already full")

        let skin = SkinCatalog.shopSkinIds()[0]
        XCTAssertTrue(economy.buySkinWithGems(skin))
        XCTAssertTrue(economy.ownsSkin(skin))
        XCTAssertFalse(economy.buySkinWithGems(skin), "owned")
        XCTAssertFalse(economy.buySkinWithGems("shop_1999w01_0"), "not sold this week")
    }

    func testSkinCatalogIsDeterministic() {
        let a = SkinCatalog.skin("vip_2027_02")
        XCTAssertEqual(a, SkinCatalog.skin("vip_2027_02"))
        XCTAssertEqual(a?.kind, "vip")
        XCTAssertEqual(a?.art.accessory, "crown")
        XCTAssertNil(SkinCatalog.skin("s1_0"), "card ids are not skins")
        XCTAssertTrue(SkinCatalog.species.contains(a?.species ?? ""))
    }

    // MARK: VIP resolver

    private func snap(_ state: SubscriptionSnapshot.State, tx: String, purchase: Date, expires: Date?,
                      product: ProductID = .vipMonthly, autoRenew: Bool = true, intro: Bool = false,
                      grace: Date? = nil) -> SubscriptionSnapshot {
        SubscriptionSnapshot(productId: product, state: state, transactionId: tx, originalTransactionId: "orig",
                             purchaseDate: purchase, expirationDate: expires, gracePeriodExpirationDate: grace,
                             willAutoRenew: autoRenew, isIntroOffer: intro)
    }

    func testVIPResolverLifecycle() {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let day: TimeInterval = 86_400
        // Trial start (yearly, 3 days).
        var (s, ev) = VIPResolver.apply(snap(.subscribed, tx: "1", purchase: t0, expires: t0 + 3 * day, product: .vipYearly, intro: true),
                                        to: VIPState(), now: t0)
        XCTAssertEqual(ev, [.start(.vipYearly, trial: true, resubscribe: false)])
        XCTAssertTrue(s.isActive(at: t0 + day))
        XCTAssertTrue(s.isTrial)
        XCTAssertTrue(s.trialUsed)
        XCTAssertEqual(s.statusLabel(at: t0 + day), "trial")

        // Same status again: no events.
        (s, ev) = VIPResolver.apply(snap(.subscribed, tx: "1", purchase: t0, expires: t0 + 3 * day, product: .vipYearly, intro: true),
                                    to: s, now: t0 + day)
        XCTAssertEqual(ev, [])

        // Trial converts: first paid renewal.
        (s, ev) = VIPResolver.apply(snap(.subscribed, tx: "2", purchase: t0 + 3 * day, expires: t0 + 368 * day, product: .vipYearly),
                                    to: s, now: t0 + 3 * day)
        XCTAssertEqual(ev, [.renew(.vipYearly, fromTrial: true, renewals: 1, planChanged: false)])
        XCTAssertFalse(s.isTrial)

        // Auto-renew turned off: cancel detected once.
        (s, ev) = VIPResolver.apply(snap(.subscribed, tx: "2", purchase: t0 + 3 * day, expires: t0 + 368 * day, product: .vipYearly,
                                         autoRenew: false), to: s, now: t0 + 10 * day)
        XCTAssertEqual(ev, [.cancelDetected(.vipYearly, daysLeft: 358)])
        (s, ev) = VIPResolver.apply(snap(.subscribed, tx: "2", purchase: t0 + 3 * day, expires: t0 + 368 * day, product: .vipYearly,
                                         autoRenew: false), to: s, now: t0 + 11 * day)
        XCTAssertEqual(ev, [], "cancel is logged once per period")

        // Period ends: expired (cancelled).
        (s, ev) = VIPResolver.apply(snap(.expired, tx: "2", purchase: t0 + 3 * day, expires: t0 + 368 * day, product: .vipYearly,
                                         autoRenew: false), to: s, now: t0 + 369 * day)
        XCTAssertEqual(ev, [.expired(.vipYearly, reason: "cancelled")])
        XCTAssertFalse(s.isActive(at: t0 + 369 * day))

        // Resubscribe much later (monthly): a new start, not a renewal, no trial.
        (s, ev) = VIPResolver.apply(snap(.subscribed, tx: "3", purchase: t0 + 500 * day, expires: t0 + 530 * day),
                                    to: s, now: t0 + 500 * day)
        XCTAssertEqual(ev, [.start(.vipMonthly, trial: false, resubscribe: true)])
        XCTAssertEqual(s.renewals, 0)
    }

    func testVIPResolverGracePeriodAndRevocation() {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let day: TimeInterval = 86_400
        var (s, _) = VIPResolver.apply(snap(.subscribed, tx: "1", purchase: t0, expires: t0 + 30 * day), to: VIPState(), now: t0)
        // Billing problem: grace period keeps VIP for 16 more days.
        var ev: [VIPLifecycleEvent]
        (s, ev) = VIPResolver.apply(snap(.inGracePeriod, tx: "1", purchase: t0, expires: t0 + 30 * day, grace: t0 + 46 * day),
                                    to: s, now: t0 + 31 * day)
        XCTAssertEqual(ev, [])
        XCTAssertTrue(s.isActive(at: t0 + 31 * day))
        XCTAssertEqual(s.statusLabel(at: t0 + 31 * day), "grace")
        // Recovered: renewal.
        (s, ev) = VIPResolver.apply(snap(.subscribed, tx: "2", purchase: t0 + 33 * day, expires: t0 + 63 * day), to: s, now: t0 + 33 * day)
        XCTAssertEqual(ev, [.renew(.vipMonthly, fromTrial: false, renewals: 1, planChanged: false)])
        // Refund: revoked.
        (s, ev) = VIPResolver.apply(snap(.revoked, tx: "2", purchase: t0 + 33 * day, expires: t0 + 63 * day), to: s, now: t0 + 40 * day)
        XCTAssertEqual(ev, [.expired(.vipMonthly, reason: "revoked")])
        XCTAssertFalse(s.isActive(at: t0 + 40 * day))
    }

    func testVIPResolverIgnoresHistoricExpiredSubscription() {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let (s, ev) = VIPResolver.apply(snap(.expired, tx: "9", purchase: t0, expires: t0 + 7 * 86_400, product: .vipWeekly),
                                        to: VIPState(), now: t0 + 100 * 86_400)
        XCTAssertEqual(ev, [], "restoring an old expired subscription is not a start")
        XCTAssertFalse(s.isActive(at: t0 + 100 * 86_400))
    }

    func testBestSnapshotPrefersEntitled() {
        let t0 = Date()
        let a = snap(.expired, tx: "a", purchase: t0, expires: t0 + 900)
        let b = snap(.subscribed, tx: "b", purchase: t0, expires: t0 + 100)
        XCTAssertEqual(StoreService.bestSnapshot([a, b])?.transactionId, "b")
        XCTAssertNil(StoreService.bestSnapshot([]))
    }

    // MARK: VIP perks

    private func makeVIP() {
        store.update { s in
            s.vip.productId = ProductID.vipMonthly.rawValue
            s.vip.expiresAt = Date().addingTimeInterval(10 * 86_400)
            s.vip.startedAt = Date()
        }
    }

    func testVIPPerks() {
        rc.overrides["ad_ladder"] = #"[{"step":1,"reward":{"coins":21}}]"#   // coin step to check the VIP x2
        XCTAssertFalse(economy.isVIP)
        XCTAssertEqual(economy.maxLives, 4)
        XCTAssertEqual(economy.lifeRegenSeconds, 30 * 60)
        XCTAssertEqual(economy.vipExtraFreeUndos, 0)
        XCTAssertEqual(economy.adLadderMultiplier, 1)
        makeVIP()
        XCTAssertTrue(economy.isVIP)
        XCTAssertEqual(economy.maxLives, 6)
        XCTAssertEqual(economy.lifeRegenSeconds, 20 * 60)
        // Round 3: "+1 free undo" left the club (a paid puzzle hint for puzzle players); RC can bring it back.
        XCTAssertEqual(economy.vipExtraFreeUndos, 0)
        rc.overrides[RCKey.vipExtraFreeUndos.rawValue] = "1"
        XCTAssertEqual(economy.vipExtraFreeUndos, 1)
        XCTAssertEqual(economy.freeUndosIncludingVIP(forLevel: 100), Economy.freeUndos(forLevel: 100) + 1)
        rc.overrides[RCKey.vipExtraFreeUndos.rawValue] = nil
        XCTAssertEqual(economy.adLadderMultiplier, 2)

        let ads = AdsService(store: store, rc: rc)
        XCTAssertEqual(ads.interstitialBlockReason(level: 30, afterFail: false, now: Date()), "vip")

        let daily = DailySystems(store: store, rc: rc, economy: economy)
        daily.rolloverIfNeeded()
        daily.registerRewardedView()
        XCTAssertEqual(daily.claimLadderStep(1)?.coins, 42, "VIP doubles ladder rewards (21 x 2)")
        XCTAssertEqual(economy.coins, 42)
    }

    func testVIPDailyClaim() {
        XCTAssertNil(economy.claimVIPDaily(), "not VIP")
        makeVIP()
        XCTAssertTrue(economy.canClaimVIPDaily)
        let r = economy.claimVIPDaily()
        XCTAssertEqual(r?.gems, 20)
        XCTAssertEqual(r?.skins, [SkinCatalog.vipSkinId(for: Date())], "first claim of the month grants the VIP skin")
        XCTAssertEqual(economy.gems, 20)
        XCTAssertTrue(economy.ownsSkin(SkinCatalog.vipSkinId(for: Date())))
        XCTAssertFalse(economy.canClaimVIPDaily)
        XCTAssertNil(economy.claimVIPDaily(), "once per day")
        let tomorrow = Date().addingTimeInterval(86_400)
        let sameMonth = SkinCatalog.monthKey(for: tomorrow) == SkinCatalog.monthKey(for: Date())
        XCTAssertEqual(economy.claimVIPDaily(now: tomorrow)?.skins.isEmpty, sameMonth, "skin once per calendar month")
    }

    func testVIPClockRollbackDoesNotExtend() {
        store.update { s in
            s.vip.productId = ProductID.vipWeekly.rawValue
            s.vip.expiresAt = Date().addingTimeInterval(3_600)
            s.maxSeenDate = Date().addingTimeInterval(7_200)
        }
        XCTAssertFalse(economy.isVIP, "the latest trusted time is past the expiration")
    }

    // MARK: Season pass

    private func makePassEvents() -> (LiveEvents, LiveEventDef) {
        let json = #"[{"id":"pass_t","type":"pass","start":"2027-02-01T00:00:00Z","end":"2027-02-15T00:00:00Z","params":{"steps":30,"tokens_per_step":3}}]"#
        rc.overrides[RCKey.eventsSchedule.rawValue] = json
        let events = LiveEvents(store: store, rc: rc, economy: economy, clock: ServerClock(store: store))
        events.nowOverride = ISODate.parse("2027-02-02T10:00:00Z")
        return (events, events.activePass!)
    }

    func testSeasonPassThreeTracksPlatinumSkipAndGemSkip() {
        let (events, pass) = makePassEvents()
        let tiers = events.tiers(for: pass)
        XCTAssertEqual(tiers.filter { $0.track == "platinum" }.count, 30)
        XCTAssertEqual(tiers.first { $0.id == "platinum_30" }?.reward.skins, [SkinCatalog.passSkinId(eventId: "pass_t")])
        XCTAssertEqual(tiers.first { $0.id == "gold_30" }?.reward.skins, [SkinCatalog.passSkinId(eventId: "pass_t") + "_epic"],
                       "docs/10 5.3: epic skin on step 30 of the gold track (pass_tracks.gold.skin_at)")
        XCTAssertEqual(SkinCatalog.skin(SkinCatalog.passSkinId(eventId: "pass_t") + "_epic")?.rarity, .epic)

        economy.earn(.eventTokens, 3, source: .level)
        XCTAssertEqual(events.progressValue(for: pass), 1)
        XCTAssertNotNil(events.claimPassStep(pass, step: 1, track: "free"))
        XCTAssertNil(events.claimPassStep(pass, step: 1, track: "gold"), "gold track not bought")
        XCTAssertNil(events.claimPassStep(pass, step: 1, track: "platinum"), "platinum track not bought")

        XCTAssertTrue(events.activatePassPlatinum())
        XCTAssertTrue(events.hasGoldTrack(pass))
        XCTAssertTrue(events.hasPlatinumTrack(pass))
        XCTAssertEqual(events.progressValue(for: pass), 6, "platinum skips 5 tiers")
        XCTAssertNotNil(events.claimPassStep(pass, step: 1, track: "gold"), "platinum includes gold")
        XCTAssertNotNil(events.claimPassStep(pass, step: 6, track: "platinum"))
        XCTAssertTrue(events.activatePassPlatinum())
        XCTAssertEqual(events.progressValue(for: pass), 6, "the tier skip is applied once")

        XCTAssertFalse(events.skipPassTierWithGems(pass), "no gems")
        economy.earn(.gems, 100, source: .other)
        XCTAssertTrue(events.skipPassTierWithGems(pass))
        XCTAssertEqual(events.progressValue(for: pass), 7)
        XCTAssertEqual(economy.gems, 80, "tier skip = 20 gems")
        XCTAssertEqual(events.progress(for: pass).tiersSkipped, 1)
    }

    func testRaceTopPlacesGiveGems() {
        let (events, _) = makePassEvents()
        let race = LiveEventDef(id: "race_x", type: "race", start: Date(), end: Date().addingTimeInterval(3_600))
        let tiers = events.tiers(for: race)
        XCTAssertEqual(tiers.first { $0.id == "place_1" }?.reward.gems, 30)
        XCTAssertEqual(tiers.first { $0.id == "place_2" }?.reward.gems, 10)
        XCTAssertEqual(tiers.first { $0.id == "place_3" }?.reward.gems, 0)
    }

    func testWinterEventGrandPrizesAreWonByPlay() {
        let (events, _) = makePassEvents()
        let t0 = Date(), t1 = Date().addingTimeInterval(7 * 86_400)
        let winter: JSONValue = .string(EventCalendar.winterTheme)
        let pass = LiveEventDef(id: "winter_pass_x", type: "pass", start: t0, end: t1,
                                params: ["steps": .number(20), "tokens_per_step": .number(6), "theme": winter])
        let passTiers = events.tiers(for: pass)
        XCTAssertTrue(passTiers.first { $0.id == "free_20" }?.reward.skins.contains(EventCalendar.winterPassSkin) == true,
                      "snowflake ant: last step of the FREE track")
        XCTAssertFalse(passTiers.contains { $0.track != "free" && $0.reward.skins.contains(EventCalendar.winterPassSkin) })
        let puzzle = LiveEventDef(id: "winter_puzzle_x", type: "puzzle_event", start: t0, end: t1,
                                  params: ["pieces": .number(25), "theme": winter])
        XCTAssertEqual(events.tiers(for: puzzle).first { $0.id == "done" }?.reward.skins, [EventCalendar.winterEventSkin])
        let stamp = LiveEventDef(id: "winter_stamp_x", type: "stamp", start: t0, end: t1,
                                 params: ["stamps": .number(8), "wins_per_stamp": .number(4), "theme": winter])
        XCTAssertEqual(events.tiers(for: stamp).first { $0.id == "stamp_8" }?.reward.skins, [EventCalendar.winterEventSkin])
        // Not winter: no Winter Tale skins.
        let plain = LiveEventDef(id: "auto_puzzle_x", type: "puzzle_event", start: t0, end: t1, params: ["pieces": .number(25)])
        XCTAssertFalse(events.tiers(for: plain).contains { !$0.reward.skins.isEmpty })
        // The grand prizes are never sold (when the bundled catalog is present).
        for id in [EventCalendar.winterPassSkin, EventCalendar.winterEventSkin] {
            if let def = SkinCatalog.catalogSkin(id) { XCTAssertFalse(def.sellable, id) }
        }
    }

    // MARK: Monthly pass

    func testMonthlyPassCycle() {
        let passes = Passes(store: store, rc: rc, economy: economy)
        let d0 = ISODate.parse("2027-03-01T12:00:00Z") ?? Date()
        passes.registerLogin(now: d0)
        XCTAssertEqual(passes.monthly.cycle, 1)
        XCTAssertEqual(passes.monthly.loginDays, 1)
        passes.registerLogin(now: d0.addingTimeInterval(60))
        XCTAssertEqual(passes.monthly.loginDays, 1, "same day counts once")
        XCTAssertNotNil(passes.claimMonthly(day: 1, premium: false))
        XCTAssertNil(passes.claimMonthly(day: 1, premium: false), "claimed")
        XCTAssertNil(passes.claimMonthly(day: 2, premium: false), "not reached")
        XCTAssertNil(passes.claimMonthly(day: 1, premium: true), "premium not bought")

        passes.activateMonthlyPremium(now: d0)
        XCTAssertTrue(passes.hasMonthlyPremium)
        XCTAssertEqual(passes.claimMonthly(day: 1, premium: true), passes.monthlyConfig.reward(day: 1, premium: true),
                       "premium unlocks reached days retroactively")
        passes.activateMonthlyPremium(now: d0)
        XCTAssertEqual(passes.monthly.premiumCarry, 1, "a second premium carries to the next cycle")

        for i in 1..<30 { passes.registerLogin(now: d0.addingTimeInterval(Double(i) * 86_400)) }
        XCTAssertEqual(passes.monthly.loginDays, 30)
        let gemsBefore = economy.gems
        passes.registerLogin(now: d0.addingTimeInterval(30 * 86_400))
        XCTAssertEqual(passes.monthly.cycle, 2)
        XCTAssertEqual(passes.monthly.loginDays, 1)
        XCTAssertTrue(passes.monthly.premium, "carried premium applied")
        XCTAssertEqual(passes.monthly.premiumCarry, 0)
        XCTAssertGreaterThan(economy.gems, gemsBefore, "unclaimed rewards were granted automatically")
    }

    // MARK: Yearly album

    func testYearAlbumMilestones() {
        let passes = Passes(store: store, rc: rc, economy: economy)
        for i in 0..<12 { passes.recordSetCompleted(seasonId: "spring", setId: "set\(i)") }
        passes.recordSetCompleted(seasonId: "spring", setId: "set0")
        passes.recordSetCompleted(seasonId: "not_in_year", setId: "x")
        XCTAssertEqual(passes.yearSetsDone, 12)
        XCTAssertTrue(passes.canClaimYearMilestone(12))
        XCTAssertFalse(passes.canClaimYearMilestone(24))
        XCTAssertEqual(passes.claimYearMilestone(12)?.gems, 50)
        XCTAssertNil(passes.claimYearMilestone(12))
        XCTAssertFalse(passes.canClaimYearFinal)
        for season in ["summer", "autumn", "winter", "bloom", "harvest"] {
            for i in 0..<12 { passes.recordSetCompleted(seasonId: season, setId: "set\(i)") }
        }
        XCTAssertEqual(passes.yearSetsDone, 72)
        let legendary = passes.claimYearFinal()
        XCTAssertEqual(legendary?.gems, 500)
        XCTAssertTrue(economy.ownsSkin(SkinCatalog.legendSkinId(yearId: "2027")))
        XCTAssertTrue(store.state.album.profileFrames.contains("frame_legend_2027"))
        XCTAssertNil(passes.claimYearFinal())
    }

    // MARK: Offers

    func testGemOfferIsChosenOnlyWhenAffordable() {
        let shop = StoreService(store: store, economy: economy)
        // v2: the gem offer lives on the boss-fail trigger (docs/09 1.8): 99 gems, 2 fails on boss 30, no anthill
        store.update { s in
            s.attempt.level = 30
            s.bossFails[30] = 2
            s.boosters["anthill"] = 0
            s.onboarding.sessionNumber = 3          // offers are quiet in the first session
            s.onboarding.firstSessionEnded = true
        }
        XCTAssertTrue(economy.isBossLevel(30))
        XCTAssertNotEqual(shop.offer(for: .bossFail)?.id, "boss_gems", "without gems the IAP boss offer shows instead")
        economy.earn(.gems, 100, source: .other)
        let offer = shop.offer(for: .bossFail)
        XCTAssertEqual(offer?.id, "boss_gems")
        let reward = offer.flatMap { shop.buyOfferWithGems($0) }
        XCTAssertEqual(reward?.boosterCount(.anthill), 2)
        XCTAssertEqual(economy.gems, 1)
        XCTAssertNil(shop.buyOfferWithGems(OfferDef(id: "x", trigger: "low_coins", product: "coins_s")), "IAP offers are not bought with gems")
    }

    func testGemPackContentsAndAnchor() {
        XCTAssertEqual(ProductID.gemPacks.map { $0.gemsAmount }, [80, 440, 930, 1_950, 5_000, 10_100])
        let best = ProductID.gemsXXL.fallbackPriceUSD / Double(ProductID.gemsXXL.gemsAmount)
        XCTAssertLessThanOrEqual(best, 0.01, "best pack is about $0.01 per gem")
        for (a, b) in zip(ProductID.gemPacks, ProductID.gemPacks.dropFirst()) {
            XCTAssertLessThan(b.fallbackPriceUSD / Double(b.gemsAmount), a.fallbackPriceUSD / Double(a.gemsAmount),
                              "bigger packs are cheaper per gem")
        }
        XCTAssertEqual(ProductID.vipPlans.compactMap { $0.vipPeriod }, [.year, .month, .week])
        XCTAssertTrue(ProductID.vipPlans.allSatisfy { $0.kind == .autoRenewable })
        XCTAssertEqual(ProductID(storeId: ProductID.prefix + "vip_yearly"), .vipYearly)
    }

    // MARK: Round 3: progressive shop, weekly plan, paywall cooldown

    func testShopRevealAndLimits() {
        let reveal = rc.json(.shopRevealLevels, as: ShopReveal.self) ?? ShopReveal(packs: 0, gems: 0, vipPasses: 0)
        XCTAssertEqual(reveal, ShopReveal(packs: 10, gems: 25, vipPasses: 40))
        func tabs(_ level: Int, vip: Bool = false, pass: Bool = false) -> [ShopTab] {
            ShopTab.visible(maxLevel: level, reveal: reveal, vipEnabled: true, isVIP: vip, ownsPassItems: pass)
        }
        XCTAssertEqual(tabs(1), [.coins])
        XCTAssertEqual(tabs(9), [.coins])
        XCTAssertEqual(tabs(10), [.coins, .packs])
        XCTAssertEqual(tabs(25), [.gems, .coins, .packs])
        XCTAssertEqual(tabs(40), [.gems, .coins, .packs, .vip, .passes])
        XCTAssertEqual(tabs(5, vip: true, pass: true), [.coins, .vip, .passes], "owned things stay visible")
        XCTAssertFalse(ShopTab.visible(maxLevel: 60, reveal: reveal, vipEnabled: false, isVIP: false, ownsPassItems: false)
            .contains(.vip))
        // missing keys fall back to the defaults
        let partial = try? JSONDecoder().decode(ShopReveal.self, from: Data(#"{"gems":5}"#.utf8))
        XCTAssertEqual(partial, ShopReveal(packs: 10, gems: 5, vipPasses: 40))

        XCTAssertEqual(rc.int(.shopTabMaxItems), 8)
        XCTAssertEqual(ProductID.shopTabLimit(1), 3)
        var b = ItemBudget(left: 8)
        XCTAssertEqual(b.take(ProductID.gemPacks).count, 6)
        XCTAssertTrue(b.take(true))
        XCTAssertEqual(b.take(["a", "b", "c"]), ["a"])
        XCTAssertFalse(b.take(true))
        XCTAssertEqual(b.hidden, 3)
    }

    func testPaywallPlansAndCooldown() {
        XCTAssertTrue(rc.bool(.vipWeeklyEnabled), "Dec 11: weekly plan on by default (owner)")
        XCTAssertEqual(ProductID.paywallPlans(weeklyEnabled: false), [.vipYearly, .vipMonthly])
        XCTAssertEqual(ProductID.paywallPlans(weeklyEnabled: true), [.vipYearly, .vipMonthly, .vipWeekly])
        XCTAssertEqual(ProductID.paywallPlans(weeklyEnabled: false, currentPlan: .vipWeekly),
                       [.vipYearly, .vipMonthly, .vipWeekly], "a weekly subscriber still sees the plan")
        XCTAssertEqual(rc.int(.vipPaywallMinLevel), 40)
        XCTAssertEqual(rc.int(.vipPaywallCooldownDays), 3)
        XCTAssertEqual(rc.int(.continueCostCoins), 900)
        XCTAssertEqual(rc.int(.vipExtraFreeUndos), 0)
        XCTAssertFalse(rc.bool(.passPlatinumEnabled))
        XCTAssertFalse(rc.bool(.monthlyPassEnabled))
        XCTAssertFalse(rc.bool(.yearAlbumEnabled))
        XCTAssertTrue(rc.bool(.starSlipHintEnabled))
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertTrue(StoreService.autoPaywallCooldownOver(last: nil, now: t0, days: 3))
        XCTAssertFalse(StoreService.autoPaywallCooldownOver(last: t0, now: t0.addingTimeInterval(2 * 86_400), days: 3))
        XCTAssertTrue(StoreService.autoPaywallCooldownOver(last: t0, now: t0.addingTimeInterval(3 * 86_400), days: 3))
        XCTAssertFalse(StoreService.autoPaywallCooldownOver(last: t0, now: t0.addingTimeInterval(-60), days: 3),
                       "clock moved back: wait")
        economy.store.update { $0.maxLevel = 39 }
        XCTAssertFalse(StoreService(store: store, economy: economy).canAutoShowPaywall)
    }

    // MARK: VIP free daily continue (Dec 9)

    func testVIPFirstContinueOfTheDayIsFree() {
        rc.overrides["gems_continue_prices"] = "[29,59,99]"   // test the ladder logic, not the tuned RC prices
        store.update { $0.onboarding.firstRescueFreeUsed = true }
        _ = economy.startLevel(50)
        XCTAssertEqual(economy.continueOffer(level: 50)?.freeGift, false, "non-VIP: no free continue")
        XCTAssertFalse(economy.continueWithGift(level: 50))

        makeVIP()
        XCTAssertTrue(economy.vipFreeContinueAvailable)
        let offer = economy.continueOffer(level: 50)
        XCTAssertEqual(offer?.freeGift, true)
        XCTAssertEqual(offer?.vipFree, true)
        XCTAssertTrue(economy.continueWithGift(level: 50))
        XCTAssertEqual(economy.continuesThisAttempt, 1)
        XCTAssertFalse(economy.vipFreeContinueAvailable, "one a day")
        XCTAssertEqual(economy.continueOffer(level: 50)?.freeGift, false)
        XCTAssertFalse(economy.continueWithGift(level: 50))
        XCTAssertEqual(economy.continueOffer(level: 50)?.gemsPrice, 59, "the 2nd continue is paid as usual")

        // A new day: free again.
        store.update { $0.vip.lastFreeContinueDayKey = "2000-01-01" }
        XCTAssertTrue(economy.vipFreeContinueAvailable)
        XCTAssertEqual(rc.int(.vipDailyGems), 20)
    }

    func testFirstRescueGiftIsUsedBeforeTheVIPFreeContinue() {
        makeVIP()
        _ = economy.startLevel(50)
        XCTAssertEqual(economy.continueOffer(level: 50)?.vipFree, false, "the account gift comes first")
        XCTAssertTrue(economy.continueWithGift(level: 50))
        XCTAssertTrue(store.state.onboarding.firstRescueFreeUsed)
        XCTAssertTrue(economy.vipFreeContinueAvailable, "VIP daily free continue untouched")
        XCTAssertEqual(economy.continueOffer(level: 50)?.vipFree, true)
    }
}
