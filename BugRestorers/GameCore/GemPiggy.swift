//
//  GemPiggy.swift
//  GameCore
//
//  Paid gem piggy bank (classic match-3 mechanic, IAP `gem_piggy` $2.99): every level win drops gems into a
//  glass piggy (`per_win`, + `three_star_bonus` for 3 stars) up to `cap` ("full"). It can be bought once it
//  holds `min_open` gems; the purchase grants what is inside and empties it (StoreService.grant, once per
//  transaction id). All numbers: RC `gem_piggy`
//  ({"enabled":true,"per_win":5,"three_star_bonus":2,"cap":360,"min_open":250}).
//  State: `PurchaseState.gemPiggy` (gems inside, decoded with default 0).
//

import Foundation
import StoreKit

/// RC `gem_piggy`.
struct GemPiggyConfig: Equatable {
    var enabled: Bool = true
    var perWin: Int = 5
    var threeStarBonus: Int = 2
    var cap: Int = 360
    var minOpen: Int = 250

    static let standard = GemPiggyConfig()

    init(enabled: Bool = true, perWin: Int = 5, threeStarBonus: Int = 2, cap: Int = 360, minOpen: Int = 250) {
        self.enabled = enabled
        self.perWin = perWin
        self.threeStarBonus = threeStarBonus
        self.cap = cap
        self.minOpen = minOpen
    }

    /// Missing keys keep the defaults; cap >= 1, 1 <= min_open <= cap.
    init(_ o: RCObject) {
        let d = GemPiggyConfig.standard
        enabled = o.bool("enabled", d.enabled)
        perWin = max(0, o.int("per_win", d.perWin))
        threeStarBonus = max(0, o.int("three_star_bonus", d.threeStarBonus))
        cap = max(1, o.int("cap", d.cap))
        minOpen = min(cap, max(1, o.int("min_open", d.minOpen)))
    }

    /// Gems one win adds (before the cap).
    func gemsPerWin(stars: Int) -> Int {
        perWin + (stars >= 3 ? threeStarBonus : 0)
    }
}

/// A real gem pack of the shop as it would be bought now: `gems` include the first-purchase bonus when the
/// player still has it, `price` is in the same currency as the piggy's price.
struct GemPackDeal: Equatable {
    var gems: Int
    var price: Double
}

/// The "xN better value" ribbon of the piggy card (review round 14). It used to compare a FULL piggy with
/// the cheapest pack at list prices, whatever the piggy held and whatever the packs really gave (a first
/// purchase gives x2), so the ribbon could promise more than the purchase delivered. Now: the gems inside
/// the piggy now, against the real shop packs next to it in price (the nearest one not dearer than the piggy
/// and the nearest dearer one), whichever of the two gives more gems per unit of money.
enum GemPiggyValue {
    /// Piggy gems per unit of money divided by the better neighbour pack's; 0 when there is nothing to compare.
    static func ratio(piggyGems: Int, piggyPrice: Double, packs: [GemPackDeal]) -> Double {
        guard piggyGems > 0, piggyPrice > 0 else { return 0 }
        let real = packs.filter { $0.gems > 0 && $0.price > 0 }
        let below = real.filter { $0.price <= piggyPrice }.max { $0.price < $1.price }
        let above = real.filter { $0.price > piggyPrice }.min { $0.price < $1.price }
        let rates = [below, above].compactMap { $0 }.map { Double($0.gems) / $0.price }
        guard let best = rates.max(), best > 0 else { return 0 }
        return (Double(piggyGems) / piggyPrice) / best
    }
}

extension StoreService {
    /// Value of opening the piggy now against the real gem packs on sale (`GemPiggyValue`); 0 while it cannot
    /// be opened (nothing to buy yet). App Store prices when all of them are loaded, list prices otherwise.
    var gemPiggyValueRatio: Double {
        guard economy.gemPiggyCanOpen else { return 0 }
        let packs = ProductID.gemPacks.filter { isProductEnabled($0) }
        let live = products[.gemPiggy] != nil && packs.allSatisfy { products[$0] != nil }
        func price(_ id: ProductID) -> Double { live ? priceValue(id) : id.fallbackPriceUSD }
        let bonus = gemsFirstPurchaseMultiplier
        let deals = packs.map {
            GemPackDeal(gems: $0.gemsAmount * (firstPurchaseBonusAvailable($0) ? bonus : 1), price: price($0))
        }
        return GemPiggyValue.ratio(piggyGems: economy.gemPiggyGems, piggyPrice: price(.gemPiggy), packs: deals)
    }
}

extension Economy {
    var gemPiggyConfig: GemPiggyConfig { GemPiggyConfig(rc.object(.gemPiggy)) }

    /// Gems inside the piggy now.
    var gemPiggyGems: Int { store.state.purchases.gemPiggy }

    /// At the cap: further wins add nothing until it is bought.
    var gemPiggyIsFull: Bool { gemPiggyGems >= gemPiggyConfig.cap }

    /// Enabled and holding at least `min_open` gems: the purchase button is live.
    var gemPiggyCanOpen: Bool {
        let c = gemPiggyConfig
        return c.enabled && gemPiggyGems >= c.minOpen
    }

    /// Adds one win's gems (capped). Returns the gems actually added (0 when disabled or full).
    @discardableResult
    func addWinToGemPiggy(stars: Int) -> Int {
        let c = gemPiggyConfig
        guard c.enabled else { return 0 }
        let before = store.state.purchases.gemPiggy
        let after = min(c.cap, before + c.gemsPerWin(stars: stars))
        let added = max(0, after - before)
        if added > 0 { store.update { $0.purchases.gemPiggy = after } }
        return added
    }

    /// Gems a `gem_piggy` transaction grants: what is inside, at least `min_open` (a late / restored transaction
    /// after the piggy was already emptied still pays the minimum it was sold at), at most `cap`.
    var gemPiggyPayout: Int {
        let c = gemPiggyConfig
        return min(c.cap, max(c.minOpen, gemPiggyGems))
    }
}
