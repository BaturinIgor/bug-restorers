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

    /// How many times more gems per dollar a full piggy gives than the base (cheapest) gem pack at its list
    /// price, without the first-purchase x2 (round 12: 360 / $2.99 vs 80 / $0.99 = x1.5; the old "best pack"
    /// anchor read x1.1). The shop card shows it as a "x1.5 better value" ribbon when it is above 1.05.
    var valueVsBestPack: Double {
        let piggyRate = Double(cap) / max(0.01, ProductID.gemPiggy.fallbackPriceUSD)
        guard let base = ProductID.gemPacks.min(by: { $0.fallbackPriceUSD < $1.fallbackPriceUSD }) else { return 0 }
        let baseRate = Double(base.gemsAmount) / max(0.01, base.fallbackPriceUSD)
        return baseRate > 0 ? piggyRate / baseRate : 0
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
