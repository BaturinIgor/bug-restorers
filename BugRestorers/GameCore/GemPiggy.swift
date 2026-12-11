//
//  GemPiggy.swift
//  GameCore
//
//  Paid gem piggy bank (classic match-3 mechanic, IAP `gem_piggy` $2.99): every level win drops gems into a
//  glass piggy (`per_win`, + `three_star_bonus` for 3 stars) up to `cap` ("full"). It can be bought once it
//  holds `min_open` gems; the purchase grants what is inside and empties it (StoreService.grant, once per
//  transaction id). All numbers: RC `gem_piggy`
//  ({"enabled":true,"per_win":2,"three_star_bonus":1,"cap":120,"min_open":40}).
//  State: `PurchaseState.gemPiggy` (gems inside, decoded with default 0).
//

import Foundation

/// RC `gem_piggy`.
struct GemPiggyConfig: Equatable {
    var enabled: Bool = true
    var perWin: Int = 2
    var threeStarBonus: Int = 1
    var cap: Int = 120
    var minOpen: Int = 40

    static let standard = GemPiggyConfig()

    init(enabled: Bool = true, perWin: Int = 2, threeStarBonus: Int = 1, cap: Int = 120, minOpen: Int = 40) {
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
