//
//  VIP.swift
//  GameCore
//
//  "Клуб реставраторов" (Restorers Club) VIP subscription: the saved entitlement
//  (VIPState, works offline), the pure resolver that turns a StoreKit subscription
//  status into a new VIPState plus lifecycle events (start / trial / renew / cancel /
//  expire, unit-tested without StoreKit), and the VIP perks on Economy.
//
//  Perks (numbers in Remote Config): no interstitials; daily gems claim (`vip_daily_gems`);
//  the first continue (rescue) of each day is free (`vipFreeContinueAvailable`, Rescue.swift);
//  +`vip_extra_lives` max lives and `vip_regen_min` regeneration; +`vip_extra_free_undos`
//  free undo per level; one exclusive bug skin per calendar month; VIP frame in the top bar;
//  ad-ladder rewards x`vip_ad_ladder_multiplier`.
//

import Foundation

// MARK: - Saved state

/// Mirror of the VIP subscription. StoreService refreshes it from StoreKit at launch,
/// on foreground and on every transaction update; between refreshes it is trusted until
/// `expiresAt` (or `graceUntil` during a billing grace period).
struct VIPState: Codable, Equatable {
    /// ProductID raw value of the current plan ("vip_monthly"), nil = never subscribed.
    var productId: String? = nil
    /// End of the paid (or trial) period of the latest transaction.
    var expiresAt: Date? = nil
    /// Billing grace period end (App Store Connect "Billing Grace Period" on): still entitled.
    var graceUntil: Date? = nil
    /// The current period is an introductory free trial.
    var isTrial: Bool = false
    /// From RenewalInfo: false = the player turned auto-renew off (cancel detected).
    var willAutoRenew: Bool = true
    var originalTransactionId: String? = nil
    var lastTransactionId: String? = nil
    /// Start of the current subscription run (first purchase or resubscribe).
    var startedAt: Date? = nil
    /// Paid renewals in the current run.
    var renewals: Int = 0
    /// The player has used the introductory offer (Apple tracks eligibility; this is for analytics/UI).
    var trialUsed: Bool = false
    /// Expiration date for which subscription_cancel_detected was already logged.
    var cancelLoggedForExpiry: Date? = nil
    /// subscription_expired logged for the current run.
    var expiredLogged: Bool = false
    /// Local day key of the last VIP daily gems claim.
    var lastDailyClaimDayKey: String? = nil
    /// "yyyy-MM" of the last monthly VIP skin granted.
    var lastSkinMonthKey: String? = nil
    /// Local day key of the last free VIP continue (first continue of each day is free for VIP).
    var lastFreeContinueDayKey: String? = nil
    /// Last time StoreKit confirmed the status.
    var lastVerifiedAt: Date? = nil

    /// Entitled at `now` (paid / trial period or billing grace period).
    func isActive(at now: Date) -> Bool {
        if let g = graceUntil, g > now { return true }
        guard let e = expiresAt else { return false }
        return e > now
    }

    var product: ProductID? { productId.flatMap { ProductID(rawValue: $0) } }
    var period: VIPPeriod? { product?.vipPeriod }

    /// Value for the `vip_status` user property.
    func statusLabel(at now: Date) -> String {
        guard isActive(at: now) else { return productId == nil ? "none" : "expired" }
        if let g = graceUntil, g > now, (expiresAt ?? .distantPast) <= now { return "grace" }
        if isTrial { return "trial" }
        return period?.rawValue ?? "active"
    }
}

extension VIPState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        productId = c.value(.productId, nil)
        expiresAt = c.value(.expiresAt, nil)
        graceUntil = c.value(.graceUntil, nil)
        isTrial = c.value(.isTrial, false)
        willAutoRenew = c.value(.willAutoRenew, true)
        originalTransactionId = c.value(.originalTransactionId, nil)
        lastTransactionId = c.value(.lastTransactionId, nil)
        startedAt = c.value(.startedAt, nil)
        renewals = c.value(.renewals, 0)
        trialUsed = c.value(.trialUsed, false)
        cancelLoggedForExpiry = c.value(.cancelLoggedForExpiry, nil)
        expiredLogged = c.value(.expiredLogged, false)
        lastDailyClaimDayKey = c.value(.lastDailyClaimDayKey, nil)
        lastSkinMonthKey = c.value(.lastSkinMonthKey, nil)
        lastFreeContinueDayKey = c.value(.lastFreeContinueDayKey, nil)
        lastVerifiedAt = c.value(.lastVerifiedAt, nil)
    }
}

// MARK: - StoreKit-independent snapshot & resolver

/// What StoreService read from `Product.SubscriptionInfo.Status` (or a bare Transaction offline).
struct SubscriptionSnapshot: Equatable {
    enum State: String {
        case subscribed, expired, inBillingRetry, inGracePeriod, revoked
    }
    var productId: ProductID
    var state: State
    var transactionId: String
    var originalTransactionId: String
    var purchaseDate: Date
    var expirationDate: Date?
    var gracePeriodExpirationDate: Date? = nil
    var willAutoRenew: Bool = true
    /// The transaction used the introductory offer (free trial).
    var isIntroOffer: Bool = false
}

/// Lifecycle changes found by `VIPResolver` (StoreService turns them into analytics).
enum VIPLifecycleEvent: Equatable {
    case start(ProductID, trial: Bool, resubscribe: Bool)
    case renew(ProductID, fromTrial: Bool, renewals: Int, planChanged: Bool)
    case cancelDetected(ProductID, daysLeft: Int)
    case expired(ProductID, reason: String)
}

enum VIPResolver {
    /// Days after the last expiration during which a new transaction of the same subscription
    /// still counts as a renewal (Apple billing retry lasts up to 60 days).
    static let renewalWindowDays: Double = 60

    /// Applies a snapshot to the saved state. Pure: no side effects.
    static func apply(_ snap: SubscriptionSnapshot, to old: VIPState, now: Date) -> (VIPState, [VIPLifecycleEvent]) {
        var s = old
        var events: [VIPLifecycleEvent] = []
        let newTransaction = old.lastTransactionId != snap.transactionId
        let entitled = snap.state == .subscribed || snap.state == .inGracePeriod

        if newTransaction && !entitled {
            // A transaction we never saw that is no longer active (restore on a new device,
            // refund): remember it without start / renew events.
            s.lastTransactionId = snap.transactionId
            s.originalTransactionId = snap.originalTransactionId
            if snap.isIntroOffer { s.trialUsed = true }
        } else if newTransaction {
            let sameRun = old.originalTransactionId == snap.originalTransactionId
            let lastEnd = old.graceUntil ?? old.expiresAt
            let withinWindow: Bool = {
                guard let end = lastEnd else { return false }
                return snap.purchaseDate <= end.addingTimeInterval(renewalWindowDays * 86_400)
            }()
            if sameRun && withinWindow && old.startedAt != nil {
                // Renewal (or plan change inside the group: upgrade / crossgrade).
                let planChanged = old.productId != nil && old.productId != snap.productId.rawValue
                let fromTrial = old.isTrial && !snap.isIntroOffer
                if !snap.isIntroOffer { s.renewals += 1 }
                s.expiredLogged = false
                events.append(.renew(snap.productId, fromTrial: fromTrial, renewals: s.renewals, planChanged: planChanged))
            } else {
                s.startedAt = snap.purchaseDate
                s.renewals = 0
                s.expiredLogged = false
                s.cancelLoggedForExpiry = nil
                events.append(.start(snap.productId, trial: snap.isIntroOffer, resubscribe: sameRun || old.productId != nil))
            }
            if snap.isIntroOffer { s.trialUsed = true }
            s.lastTransactionId = snap.transactionId
            s.originalTransactionId = snap.originalTransactionId
        }

        s.productId = snap.productId.rawValue
        s.isTrial = snap.isIntroOffer
        s.willAutoRenew = snap.willAutoRenew
        s.lastVerifiedAt = now

        switch snap.state {
        case .subscribed:
            s.expiresAt = snap.expirationDate
            s.graceUntil = nil
        case .inGracePeriod:
            s.expiresAt = snap.expirationDate
            s.graceUntil = snap.gracePeriodExpirationDate ?? snap.expirationDate
        case .inBillingRetry, .expired:
            s.expiresAt = snap.expirationDate.map { min($0, now) } ?? now
            s.graceUntil = nil
        case .revoked:
            s.expiresAt = now
            s.graceUntil = nil
        }

        let isActive = s.isActive(at: now)
        if isActive, !snap.willAutoRenew, let exp = s.expiresAt, s.cancelLoggedForExpiry != exp {
            s.cancelLoggedForExpiry = exp
            let left = max(0, Int(ceil(exp.timeIntervalSince(now) / 86_400)))
            events.append(.cancelDetected(snap.productId, daysLeft: left))
        }
        // Logged once per run, also when the period ran out while the app was closed.
        if !isActive && !s.expiredLogged && s.startedAt != nil {
            s.expiredLogged = true
            let reason: String
            switch snap.state {
            case .revoked: reason = "revoked"
            case .inBillingRetry: reason = "billing_retry"
            default: reason = old.willAutoRenew && snap.willAutoRenew ? "billing" : "cancelled"
            }
            events.append(.expired(snap.productId, reason: reason))
        }
        return (s, events)
    }
}

// MARK: - Economy: VIP perks

extension Economy {
    /// Time used for VIP checks: never earlier than the latest trusted time seen
    /// (moving the device clock back does not extend VIP).
    var vipNow: Date { max(Date(), store.state.maxSeenDate) }

    var vipState: VIPState { store.state.vip }

    /// VIP entitlement (paid, trial or billing grace period).
    var isVIP: Bool { store.state.vip.isActive(at: vipNow) }

    /// Extra free undos per level for VIP (RC `vip_extra_free_undos`, 0 for non-VIP).
    /// GameLauncher adds this to `GameSession.defaultFreeUndos(levelId:)`.
    var vipExtraFreeUndos: Int { isVIP ? max(0, rc.int(.vipExtraFreeUndos)) : 0 }

    /// Free undos of a level including the VIP bonus.
    func freeUndosIncludingVIP(forLevel level: Int) -> Int {
        Economy.freeUndos(forLevel: level) + vipExtraFreeUndos
    }

    /// Multiplier of ad-ladder rewards (RC `vip_ad_ladder_multiplier` for VIP, else 1).
    var adLadderMultiplier: Int { isVIP ? max(1, rc.int(.vipAdLadderMultiplier)) : 1 }

    /// Gems of the VIP daily claim.
    var vipDailyGems: Int { max(0, rc.int(.vipDailyGems)) }

    /// Day key for the VIP daily claim, guarded against clock changes (ClockGuard).
    private func vipToday(_ now: Date) -> String {
        let s = store.state
        return ClockGuard.effectiveKey(calendarKey: DayKey.key(for: now), lastKey: s.vip.lastDailyClaimDayKey, now: now, state: s)
    }

    /// VIP: the first continue of each day is free (offered as `ContinueOffer.freeGift` with `vipFree`).
    var vipFreeContinueAvailable: Bool {
        isVIP && store.state.vip.lastFreeContinueDayKey != vipFreeContinueToday(Date())
    }

    private func vipFreeContinueToday(_ now: Date) -> String {
        let s = store.state
        return ClockGuard.effectiveKey(calendarKey: DayKey.key(for: now), lastKey: s.vip.lastFreeContinueDayKey, now: now, state: s)
    }

    /// Uses today's free VIP continue. False when not VIP or already used today.
    @discardableResult
    func consumeVIPFreeContinue(now: Date = Date()) -> Bool {
        let today = vipFreeContinueToday(now)
        guard isVIP, store.state.vip.lastFreeContinueDayKey != today else { return false }
        store.update { $0.vip.lastFreeContinueDayKey = today }
        return true
    }

    var canClaimVIPDaily: Bool {
        isVIP && store.state.vip.lastDailyClaimDayKey != vipToday(Date())
    }

    /// The VIP daily reward: gems, plus this month's exclusive skin once per calendar month.
    /// Nil when not VIP or already claimed today.
    func claimVIPDaily(now: Date = Date()) -> RewardBundle? {
        let today = vipToday(now)
        guard isVIP, store.state.vip.lastDailyClaimDayKey != today else { return nil }
        var reward = RewardBundle.gems(vipDailyGems)
        let month = SkinCatalog.monthKey(for: now)
        let skinId = SkinCatalog.vipSkinId(for: now)
        let grantSkin = store.state.vip.lastSkinMonthKey != month && !ownsSkin(skinId)
        if grantSkin { reward.skins = [skinId] }
        store.update { s in
            s.vip.lastDailyClaimDayKey = today
            s.vip.lastSkinMonthKey = month
        }
        grant(reward, source: .vip)
        Analytics.log(.vipDailyClaim(gems: reward.gems, skin: grantSkin ? skinId : "none"))
        return reward
    }
}
