//
//  Products.swift
//  GameCore
//
//  In-app product ids and what each one grants.
//  IMPORTANT: replace `ProductID.prefix` with your real bundle prefix
//  (e.g. "com.yourname.bugrestorers.") and create the same ids in App Store Connect
//  (docs/06-app-store-connect.md, section 8).
//
//  Kinds:
//  - consumable: coins, gems, packs, lives, starter pack, season pass tracks (one season),
//    monthly pass premium (one 30-day cycle);
//  - non-consumable: no_ads;
//  - auto-renewable subscriptions: vip_weekly / vip_monthly / vip_yearly in ONE subscription
//    group "Restorers Club" (`ProductID.vipSubscriptionGroup`).
//

import Foundation

enum ProductKind {
    case consumable, nonConsumable, autoRenewable
}

/// Billing period of a VIP plan.
enum VIPPeriod: String, Codable, CaseIterable {
    case week, month, year

    /// Nominal length in days (fallback when StoreKit gives no expiration date).
    var days: Int {
        switch self {
        case .week: return 7
        case .month: return 30
        case .year: return 365
        }
    }
}

enum ProductID: String, CaseIterable, Codable, Identifiable {
    // Coins & bundles
    case starterPack = "starter_pack"
    case coinsS = "coins_s"
    case coinsM = "coins_m"
    case coinsL = "coins_l"
    case coinsXL = "coins_xl"
    case packRare = "pack_rare"
    case noAds = "no_ads"
    case livesUnlimited1h = "lives_unlimited_1h"
    // Gems (hard currency), ascending price
    case gemsXS = "gems_xs"
    case gemsS = "gems_s"
    case gemsM = "gems_m"
    case gemsL = "gems_l"
    case gemsXL = "gems_xl"
    case gemsXXL = "gems_xxl"
    // Season pass (14-day event pass): gold track, platinum track (incl. gold), gold -> platinum upgrade
    case eventPass = "event_pass"
    case eventPassPlatinum = "event_pass_platinum"
    case eventPassUpgrade = "event_pass_upgrade"
    // Monthly pass premium track (current 30-day cycle)
    case monthlyPass = "monthly_pass"
    // VIP "Restorers Club" auto-renewable subscriptions (one group)
    case vipWeekly = "vip_weekly"
    case vipMonthly = "vip_monthly"
    case vipYearly = "vip_yearly"
    // docs/09 1.8 / 6: new consumables (soft launch: offer_boss_s + joker_bundle only, RC products_v2_enabled)
    case offerBossS = "offer_boss_s"
    case offerBossM = "offer_boss_m"
    case offerBossL = "offer_boss_l"
    case jokerBundle = "joker_bundle"
    case photoPack = "photo_pack"
    case collectorMonthly = "collector_monthly"
    /// Treats.swift: $0.99 near-miss rescue (rescue package + 1 ladybug), max 1/day.
    case nearMiss = "near_miss"
    /// $1.99 "almost done": finishes the pass / stamp / puzzle event the offer was shown for (LiveEvents).
    /// Needs the App Store Connect product + "event_finish" in RC `products_v2_enabled` before it is sold.
    case eventFinish = "event_finish"
    /// $2.99 «Набор садовника»: rare greenhouse seeds + nectar (seeds of still-locked tiers are swapped for the
    /// best open tier at grant time, Greenhouse.kitSeeds). Sold only once the greenhouse is unlocked.
    case greenhouseKit = "greenhouse_kit"
    /// $4.99 «Мешок бросков»: `boardRollsAmount` dice rolls for the active board event. Sold only while one runs;
    /// bought / restored with no board event active, it grants `boardRollsFallbackGems` gems instead.
    case boardRolls = "board_rolls"
    /// $2.99 «Копилка кристаллов»: the gems level wins dropped into the piggy (GemPiggy.swift, RC gem_piggy).
    /// Buyable once it holds `min_open`; StoreService.grant pays `Economy.gemPiggyPayout` and empties it.
    case gemPiggy = "gem_piggy"

    /// The SKUs added by docs/09 (+ event_finish), gated by RC `products_v2_enabled`.
    static let v2Products: [ProductID] = [.offerBossS, .offerBossM, .offerBossL, .jokerBundle, .photoPack, .collectorMonthly,
                                          .eventFinish]

    /// App Store Connect product id prefix: the real app's bundle id (com.dawnwell.bugrestorers) + ".".
    /// The products in ASC are named with it (e.g. com.dawnwell.bugrestorers.gems_s); do not change after release.
    static let prefix = "com.dawnwell.bugrestorers."

    /// Reference name of the App Store Connect subscription group (all VIP plans live in it).
    static let vipSubscriptionGroup = "Restorers Club"

    var id: String { rawValue }

    /// Full App Store product identifier.
    var storeId: String { ProductID.prefix + rawValue }

    init?(storeId: String) {
        guard storeId.hasPrefix(ProductID.prefix) else { return nil }
        self.init(rawValue: String(storeId.dropFirst(ProductID.prefix.count)))
    }

    var kind: ProductKind {
        switch self {
        case .noAds: return .nonConsumable
        case .vipWeekly, .vipMonthly, .vipYearly: return .autoRenewable
        default: return .consumable
        }
    }

    var isSubscription: Bool { kind == .autoRenewable }

    /// VIP plan period (nil for other products).
    var vipPeriod: VIPPeriod? {
        switch self {
        case .vipWeekly: return .week
        case .vipMonthly: return .month
        case .vipYearly: return .year
        default: return nil
        }
    }

    /// Gems in a gem pack (before the first-purchase bonus). 0 for other products.
    /// Anchor: base rate 80 gems per $0.99; the best pack is ~ $0.0099 per gem.
    var gemsAmount: Int {
        switch self {
        case .gemsXS: return 80
        case .gemsS: return 440
        case .gemsM: return 930
        case .gemsL: return 1_950
        case .gemsXL: return 5_000
        case .gemsXXL: return 10_100
        default: return 0
        }
    }

    /// Bonus over the base rate shown on the tile ("+25%").
    var gemsBonusPercent: Int {
        switch self {
        case .gemsS: return 10
        case .gemsM: return 15
        case .gemsL: return 20
        case .gemsXL: return 24
        case .gemsXXL: return 25
        default: return 0
        }
    }

    var isGemPack: Bool { gemsAmount > 0 }

    /// Rolls in the board_rolls bag. Gem rate: 10 rolls / 60 gems (RC board_milestones), so $4.99 of gems (gems_s,
    /// 440) buys ~73 rolls; the bag gives 100 (+37%) and unlocks the x10 multiplier (50 in hand) at once.
    static let boardRollsAmount = 100

    /// board_rolls bought with no board event active: the same money in gems (gems_s is the $4.99 gem pack).
    static var boardRollsFallbackGems: Int { ProductID.gemsS.gemsAmount }

    /// Seeds of the greenhouse kit (tier 3-5 plants; `Greenhouse.kitSeeds` swaps locked tiers for open ones).
    static let greenhouseKitSeeds: [String: Int] = ["hibiscus": 1, "magnolia": 1, "orchid": 1, "lotus": 1, "moonflower": 1]

    /// What the purchase grants (no_ads, passes and VIP also set flags, see StoreService).
    var contents: RewardBundle {
        switch self {
        case .starterPack:
            var r = RewardBundle.coins(2_000) + .pack(.rare) + .gems(50)
            for b in BoosterID.legacy { r.boosters[b.rawValue] = 3 }
            r.unlimitedLivesMinutes = 120
            return r
        case .offerBossS:
            var r = RewardBundle.booster(.anthill, 2) + .booster(.vacuum, 1)
            r.unlimitedLivesMinutes = 30
            return r
        case .offerBossM:
            var r = RewardBundle.booster(.anthill, 5) + .booster(.vacuum, 2) + .booster(.rainbow, 1)
            r.unlimitedLivesMinutes = 60
            return r
        case .offerBossL:
            var r = RewardBundle.booster(.anthill, 12) + .booster(.vacuum, 4) + .booster(.rainbow, 3)
            r.unlimitedLivesMinutes = 120
            return r
        case .jokerBundle:
            var r = RewardBundle.pack(.gold)
            r.jokers = [JokerKind.gold.rawValue: 1]
            return r
        case .photoPack:
            var r = RewardBundle()
            r.photos = 3
            r.frames = ["frame_golden_family"]
            return r
        case .collectorMonthly:
            // The legendary skin of the week is added by StoreService (it depends on the showcase hero).
            var r = RewardBundle.gems(2_000)
            r.jokers = [JokerKind.gold.rawValue: 1]
            return r
        case .nearMiss:
            // The rescue package itself is applied to the attempt by GameSessionBridge.rescueWithNearMiss.
            return .booster(.ladybug, 1)
        case .eventFinish:
            // The event progress itself is applied by StoreService (LiveEvents.finishAlmostDoneEvent).
            return .empty
        case .greenhouseKit:
            // ~ $2.99 of value: 5 seeds (tiers 3-5: 160-600 coins each) + 90 nectar (15 one-hour skips = 15 h of
            // growth, ~110 gems at gem_minutes_per_gem 8).
            var r = RewardBundle()
            r.seeds = ProductID.greenhouseKitSeeds
            r.nectar = 90
            return r
        case .boardRolls:
            // Added to the active board event by StoreService (LiveEvents.grantPurchasedBoardRolls), not by Economy.
            var r = RewardBundle()
            r.boardRolls = ProductID.boardRollsAmount
            return r
        case .gemPiggy:
            // The gems inside depend on the player's piggy: StoreService.grant sets them (Economy.gemPiggyPayout).
            return .empty
        case .coinsS: return .coins(1_000)
        case .coinsM: return .coins(6_000)
        case .coinsL: return .coins(14_000)
        case .coinsXL: return .coins(32_000)
        case .packRare: return .pack(.rare, 3)
        case .noAds: return .empty
        case .livesUnlimited1h:
            var r = RewardBundle()
            r.unlimitedLivesMinutes = 60
            return r
        case .gemsXS, .gemsS, .gemsM, .gemsL, .gemsXL, .gemsXXL:
            return .gems(gemsAmount)
        case .eventPass, .eventPassPlatinum, .eventPassUpgrade, .monthlyPass:
            // Track unlocks are applied by LiveEvents / Passes (platinum also gets tier skips).
            return .empty
        case .vipWeekly, .vipMonthly, .vipYearly:
            return .empty
        }
    }

    /// USD price from the spec (used before StoreKit products load and for analytics fallback).
    var fallbackPriceUSD: Double {
        switch self {
        case .starterPack: return 1.99
        case .coinsS: return 0.99
        case .coinsM: return 4.99
        case .coinsL: return 9.99
        case .coinsXL: return 19.99
        case .packRare: return 2.99
        case .noAds: return 4.99
        case .livesUnlimited1h: return 0.99
        case .gemsXS: return 0.99
        case .gemsS: return 4.99
        case .gemsM: return 9.99
        case .gemsL: return 19.99
        case .gemsXL: return 49.99
        case .gemsXXL: return 99.99
        case .eventPass: return 4.99
        case .eventPassPlatinum: return 9.99
        case .eventPassUpgrade: return 4.99
        case .monthlyPass: return 4.99
        case .vipWeekly: return 2.99
        case .vipMonthly: return 7.99
        case .vipYearly: return 49.99
        case .nearMiss: return 0.99
        case .eventFinish: return 1.99
        case .greenhouseKit: return 2.99
        case .boardRolls: return 4.99
        case .gemPiggy: return 2.99
        case .offerBossS: return 1.99
        case .offerBossM: return 4.99
        case .offerBossL: return 9.99
        case .jokerBundle: return 4.99
        case .photoPack: return 2.99
        case .collectorMonthly: return 19.99
        }
    }

    /// SF Symbol for shop tiles.
    var symbolName: String {
        switch self {
        case .starterPack: return "gift.fill"
        case .coinsS, .coinsM, .coinsL, .coinsXL: return "dollarsign.circle.fill"
        case .packRare: return "rectangle.stack.fill"
        case .noAds: return "nosign"
        case .livesUnlimited1h: return "heart.circle.fill"
        case .gemsXS, .gemsS: return "diamond.fill"
        case .gemsM, .gemsL: return "suit.diamond.fill"
        case .gemsXL, .gemsXXL: return "sparkles"
        case .eventPass, .eventPassUpgrade: return "crown.fill"
        case .eventPassPlatinum: return "crown"
        case .monthlyPass: return "calendar"
        case .vipWeekly, .vipMonthly, .vipYearly: return "star.circle.fill"
        case .offerBossS, .offerBossM, .offerBossL: return "flame.fill"
        case .jokerBundle: return "suit.club.fill"
        case .photoPack: return "photo.on.rectangle.angled"
        case .collectorMonthly: return "crown.fill"
        case .nearMiss: return "bolt.heart.fill"
        case .eventFinish: return "flag.checkered"
        case .greenhouseKit: return "leaf.fill"
        case .boardRolls: return "die.face.5.fill"
        case .gemPiggy: return "diamond.fill"
        }
    }

    /// Products listed in the "Coins" tab (starter pack is offer-only).
    /// No Ads only while interstitials can run at all (audit 9.2: RC ads_inter_daily_cap 0 at launch).
    @MainActor static var shopItems: [ProductID] {
        [.coinsS, .coinsM, .coinsL, .coinsXL, .packRare, .livesUnlimited1h, .noAds]
            .filter { $0 != .noAds || AdsService.interstitialsEnabled }
    }

    /// Gem packs, ascending price ("Gems" tab).
    static var gemPacks: [ProductID] { [.gemsXS, .gemsS, .gemsM, .gemsL, .gemsXL, .gemsXXL] }

    /// VIP plans in paywall order (default selection: RC `vip_default_plan`).
    static var vipPlans: [ProductID] { [.vipYearly, .vipMonthly, .vipWeekly] }

    /// Season pass products.
    static var seasonPassProducts: [ProductID] { [.eventPass, .eventPassPlatinum, .eventPassUpgrade] }
}

// MARK: - Progressive shop (round-3 playtest: "everything is for sale" at the start)

/// First level (max level reached) of each shop tab, RC `shop_reveal_levels`
/// (`{"packs":10,"gems":25,"vip_passes":40}`). Coins and the starter offer are always there.
/// Tabs with something the player already owns stay visible (VIP subscriber, bought pass, claimable rewards).
struct ShopReveal: Codable, Equatable {
    var packs: Int
    var gems: Int
    var vipPasses: Int

    enum CodingKeys: String, CodingKey {
        case packs, gems
        case vipPasses = "vip_passes"
    }

    init(packs: Int = 10, gems: Int = 25, vipPasses: Int = 40) {
        self.packs = packs
        self.gems = gems
        self.vipPasses = vipPasses
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ShopReveal()
        packs = try c.decodeIfPresent(Int.self, forKey: .packs) ?? d.packs
        gems = try c.decodeIfPresent(Int.self, forKey: .gems) ?? d.gems
        vipPasses = try c.decodeIfPresent(Int.self, forKey: .vipPasses) ?? d.vipPasses
    }

    func packsOpen(maxLevel: Int) -> Bool { maxLevel >= packs }
    func gemsOpen(maxLevel: Int) -> Bool { maxLevel >= gems }
    func vipPassesOpen(maxLevel: Int) -> Bool { maxLevel >= vipPasses }
}

extension ProductID {
    /// VIP plans on the paywall. Round 3: the weekly plan ($13 a month, read as a trap) only with RC
    /// `vip_weekly_enabled`; a current weekly subscriber still sees it (to keep / change the plan).
    static func paywallPlans(weeklyEnabled: Bool, currentPlan: ProductID? = nil) -> [ProductID] {
        vipPlans.filter { $0 != .vipWeekly || weeklyEnabled || currentPlan == .vipWeekly }
    }

    /// Products shown per shop tab before "More" (RC `shop_tab_max_items`, at least 3).
    static func shopTabLimit(_ rcValue: Int) -> Int { max(3, rcValue) }
}
