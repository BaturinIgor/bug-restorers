//
//  Lives.swift
//  GameCore
//
//  Life regeneration (1 per `lives_regen_min`, up to `lives_max`) and
//  unlimited lives. Pure math lives in `LivesRegen` (unit-tested), the
//  stateful part is an extension of Economy.
//

import Foundation

/// Pure regeneration math.
enum LivesRegen {
    /// Applies regeneration between `anchor` and `now`.
    /// - Returns: new life count and new anchor. When lives are full the anchor is `now`.
    static func normalize(lives: Int, anchor: Date, now: Date, max maxLives: Int, regenSec: TimeInterval) -> (lives: Int, anchor: Date) {
        guard regenSec > 0 else { return (Swift.max(lives, maxLives), now) }
        if lives >= maxLives { return (lives, now) }
        // Clock moved backwards: no lives, and the anchor is NOT moved back (moving it back and then the clock
        // forward again would grant extra lives). Regeneration resumes once real time passes the anchor.
        if now < anchor { return (lives, anchor) }
        let elapsed = now.timeIntervalSince(anchor)
        let gained = Int(elapsed / regenSec)
        if gained <= 0 { return (lives, anchor) }
        let newLives = Swift.min(maxLives, lives + gained)
        if newLives >= maxLives { return (newLives, now) }
        return (newLives, anchor.addingTimeInterval(Double(gained) * regenSec))
    }

    /// Seconds until the next life, or nil when full.
    static func secondsToNext(lives: Int, anchor: Date, now: Date, max maxLives: Int, regenSec: TimeInterval) -> Int? {
        let n = normalize(lives: lives, anchor: anchor, now: now, max: maxLives, regenSec: regenSec)
        guard n.lives < maxLives else { return nil }
        let next = n.anchor.addingTimeInterval(regenSec)
        return Swift.max(0, Int(ceil(next.timeIntervalSince(now))))
    }
}

/// `method` values of lives_refill.
enum LivesRefillMethod: String {
    case timer, ad, coins, iap, gems
}

extension Economy {
    /// `lives_max`, plus `vip_extra_lives` for VIP members.
    var maxLives: Int {
        Swift.max(1, rc.int(.livesMax)) + (isVIP ? Swift.max(0, rc.int(.vipExtraLives)) : 0)
    }
    /// `lives_regen_min` (VIP: the faster of it and `vip_regen_min`).
    var lifeRegenSeconds: TimeInterval {
        var minutes = Swift.max(1, rc.int(.livesRegenMin))
        if isVIP { minutes = Swift.min(minutes, Swift.max(1, rc.int(.vipRegenMin))) }
        return Double(minutes) * 60
    }
    var livesRefillCostCoins: Int { rc.int(.livesRefillCostCoins) }

    /// Current lives including regeneration that has not been saved yet.
    var lives: Int {
        let s = store.state
        return LivesRegen.normalize(lives: s.lives, anchor: s.lifeRegenAnchor, now: Date(),
                                    max: maxLives, regenSec: lifeRegenSeconds).lives
    }

    var unlimitedLivesUntil: Date? {
        guard let d = store.state.unlimitedLivesUntil, d > Date() else { return nil }
        return d
    }

    var hasUnlimitedLives: Bool { unlimitedLivesUntil != nil }

    /// Round 14 (RC `lives_full_sale_guard`): the hour of unlimited lives is not sold on a full bar, where it
    /// gives next to nothing. The lives popup keeps the button, dimmed, with a note (LevelStartPopup.swift).
    var unlimitedLivesSaleBlocked: Bool {
        rc.bool(.livesFullSaleGuard) && !hasUnlimitedLives && lives >= maxLives
    }

    /// Seconds to the next life (nil when full). For TimerLabel use `nextLifeDate`.
    func secondsToNextLife(now: Date = Date()) -> Int? {
        let s = store.state
        return LivesRegen.secondsToNext(lives: s.lives, anchor: s.lifeRegenAnchor, now: now,
                                        max: maxLives, regenSec: lifeRegenSeconds)
    }

    var nextLifeDate: Date? {
        secondsToNextLife().map { Date().addingTimeInterval(Double($0)) }
    }

    /// When lives will be full (for the "lives full" notification).
    var livesFullDate: Date? {
        guard let first = secondsToNextLife() else { return nil }
        let missing = maxLives - lives
        return Date().addingTimeInterval(Double(first) + Double(Swift.max(0, missing - 1)) * lifeRegenSeconds)
    }

    /// Persists regenerated lives. Called by a 15 s timer, on foreground and before spending.
    func refreshLives(now: Date = Date()) {
        let s = store.state
        let n = LivesRegen.normalize(lives: s.lives, anchor: s.lifeRegenAnchor, now: now,
                                     max: maxLives, regenSec: lifeRegenSeconds)
        guard n.lives != s.lives || n.anchor != s.lifeRegenAnchor else { return }
        let becameFull = s.lives < maxLives && n.lives >= maxLives
        store.update { st in
            st.lives = n.lives
            st.lifeRegenAnchor = n.anchor
        }
        if becameFull { Analytics.log(.livesRefill(method: LivesRefillMethod.timer.rawValue)) }
    }

    /// Takes one life (fail / quit). Does nothing while unlimited lives are active.
    func loseLife() {
        guard !hasUnlimitedLives else { return }
        refreshLives()
        _ = spend(.lives, 1, item: "lives")
    }

    /// Lives a lost paid attempt costs (fail, quit, app killed mid-level): 2 on a boss level when the player
    /// has at least 2 lives, else 1. Under unlimited lives nothing is taken (see `loseLives(forFailOf:)`).
    func failLifeCost(level: Int) -> Int {
        guard isBossLevel(level) else { return 1 }
        return lives >= 2 ? 2 : 1
    }

    /// Takes the lives of a lost attempt (`failLifeCost`). Does nothing while unlimited lives are active.
    func loseLives(forFailOf level: Int) {
        guard !hasUnlimitedLives else { return }
        refreshLives()
        let n = failLifeCost(level: level)
        if !spend(.lives, n, item: "lives") { _ = spend(.lives, 1, item: "lives") }
    }

    /// Adds lives (ad: +1, IAP...) and logs lives_refill.
    func addLives(_ n: Int, method: LivesRefillMethod) {
        let source: EarnSource
        switch method {
        case .ad: source = .ad
        case .iap: source = .iap
        case .gems: source = .exchange
        default: source = .other
        }
        earn(.lives, n, source: source)
        Analytics.log(.livesRefill(method: method.rawValue))
    }

    /// Refills lives to max for coins. Returns false if not enough coins or already full.
    func refillLivesWithCoins() -> Bool {
        refreshLives()
        let missing = maxLives - lives
        guard missing > 0, spend(.coins, livesRefillCostCoins, item: "lives") else { return false }
        earn(.lives, missing, source: .other)
        Analytics.log(.livesRefill(method: LivesRefillMethod.coins.rawValue))
        return true
    }

    /// Extends unlimited lives by `minutes` (stacks with remaining time).
    func addUnlimitedLives(minutes: Int) {
        guard minutes > 0 else { return }
        let base = Swift.max(Date(), store.state.unlimitedLivesUntil ?? Date())
        store.update { $0.unlimitedLivesUntil = base.addingTimeInterval(Double(minutes) * 60) }
        Analytics.log(.earnVirtualCurrency(currency: "unlimited_lives_min", value: minutes, source: "iap"))
    }
}
