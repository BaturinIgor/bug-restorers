//
//  Offers.swift
//  GameCore
//
//  docs/09 1.8: payer segments, the new offer triggers, offer coolers (offers_global) and the RC switch of the
//  new SKUs (products_v2_enabled). The offer list itself is RC `offers` (StoreService.offers).
//

import Foundation

enum PlayerSegment: String, CaseIterable {
    case nonpayer, lapsed, minnow, dolphin, whale
}

extension StoreService {
    // MARK: Segments

    /// Current segment (saved; recomputed by `refreshSegment` at launch and after purchases).
    var segment: PlayerSegment { PlayerSegment(rawValue: store.state.segment) ?? .nonpayer }

    /// Recomputes the segment: USD spent in 30 days and days since the last purchase (RC `segments`).
    func refreshSegment(now: Date = Date()) {
        let s = StoreService.computeSegment(state: store.state, config: RemoteConfigService.shared.object(.segments), now: now)
        if s.rawValue != store.state.segment {
            store.update { $0.segment = s.rawValue }
            Analytics.setUserProperty(.segment, s.rawValue)
        }
    }

    nonisolated static func computeSegment(state: PlayerState, config: RCObject, now: Date) -> PlayerSegment {
        guard state.purchases.purchaseCount > 0 else { return .nonpayer }
        let lapsedDays = config.int("lapsed_days", 14)
        let minnowMax = config.double("minnow_max", 10)
        let dolphinMax = config.double("dolphin_max", 50)
        if let last = state.purchases.lastPurchaseDate, now.timeIntervalSince(last) >= Double(lapsedDays) * 86_400 {
            return .lapsed
        }
        let from = now.addingTimeInterval(-30 * 86_400)
        var spent = state.purchaseLog.filter { $0.date >= from }.reduce(0) { $0 + $1.value }
        // Saves from v1 have no purchase log: use the lifetime total as an approximation.
        if state.purchaseLog.isEmpty { spent = state.purchases.totalSpent }
        if spent > dolphinMax { return .whale }
        if spent >= minnowMax { return .dolphin }
        return .minnow
    }

    // MARK: SKUs

    /// New SKUs are on sale only when listed in RC `products_v2_enabled` (soft launch: offer_boss_s, joker_bundle).
    func isProductEnabled(_ id: ProductID) -> Bool {
        guard ProductID.v2Products.contains(id) else { return true }
        let list = (RemoteConfigService.shared.array(.productsV2Enabled)).compactMap { $0 as? String }
        return list.contains(id.rawValue)
    }

    /// Gem pack of the "not enough gems" rescue sheet by segment (docs/09 1.8 `rescue_no_gems`).
    var rescueGemPack: ProductID {
        switch segment {
        case .nonpayer: return .gemsXS
        case .minnow, .lapsed: return .gemsS
        case .dolphin: return .gemsM
        case .whale: return .gemsL
        }
    }

    // MARK: Coolers (offers_global)

    func coolersAllow(_ trigger: OfferTrigger, now: Date) -> Bool {
        let g = RemoteConfigService.shared.object(.offersGlobal)
        let s = store.state
        let h = s.offerHistory
        let today = DayKey.key(for: now)
        let shownToday = h.dayKey == today ? h.shownToday : 0
        if shownToday >= g.int("per_day", 2) { return false }
        if h.lastShownSession == s.onboarding.sessionNumber && h.shownThisSession >= g.int("per_session", 1) { return false }
        if let last = h.lastShownByTrigger[trigger.rawValue],
           now.timeIntervalSince(last) < Double(g.int("same_trigger_hours", 72)) * 3_600 { return false }
        if let sleep = h.sleepUntil[trigger.rawValue], now < sleep { return false }
        if let p = s.purchases.lastPurchaseDate,
           now.timeIntervalSince(p) < Double(g.int("quiet_after_purchase_hours", 24)) * 3_600 { return false }
        let exempt = g.strings("min_day_exempt").isEmpty ? ["starter", "boss_fail"] : g.strings("min_day_exempt")
        if s.daysSinceInstall(now: now) + 1 < g.int("min_day", 3) && !exempt.contains(trigger.rawValue) { return false }
        if g.bool("first_session_quiet", true) && !s.onboarding.firstSessionEnded && s.onboarding.sessionNumber <= 1 {
            return false
        }
        // "Save the attempt" is itself an offer: nothing on top of it.
        if PopupQueue.shared.rescueVisible { return false }
        return true
    }

    func segmentAllows(_ def: OfferDef) -> Bool {
        guard let list = def.segments, !list.isEmpty else { return true }
        return list.contains(segment.rawValue)
    }

    /// Conditions of the docs/09 1.8 triggers.
    func isEligibleV2(_ def: OfferDef, trigger: OfferTrigger, now: Date) -> Bool {
        let s = store.state
        switch trigger {
        case .starter:
            if let minSession = def.minSession, s.onboarding.sessionNumber < minSession { return false }
            return true
        case .bossFail:
            let level = s.attempt.level
            guard economy.isBossLevel(level) else { return false }
            guard (s.bossFails[level] ?? 0) >= (def.threshold ?? 2) else { return false }
            return economy.boosterCount(.anthill) == 0
        case .setLastCard:
            guard let missing = Album.shared.lastMissingCards().first else { return false }
            if let minRarity = def.maxRarityMissing {
                // joker_bundle: the missing card is a 4-5 star one.
                return missing.rarity >= min(4, minRarity)
            }
            // Silver joker for gems: only cards up to 3 stars.
            return missing.rarity <= 3
        case .livesOut:
            return livesOutToday >= (def.threshold ?? 2)
        case .passMid:
            guard let pass = LiveEvents.shared.activePassInfo else { return false }
            return pass.day >= (def.day ?? 7) && pass.steps >= (def.minSteps ?? 12) && !pass.gold
        case .lapsedReturn:
            return segment == .lapsed
                && AppSession.shared.previousSessionGapDays >= RemoteConfigService.shared.object(.segments).int("lapsed_days", 14)
        case .collectorMonthly:
            return Calendar.current.component(.day, from: now) == 1
        case .eventAlmostDone:
            return LiveEvents.shared.almostDoneEvent != nil
        case .rescueNoGems, .failStreak, .lowCoins, .lowGems, .seasonEnd:
            return true
        }
    }

    /// How many times lives ran out today (counted by `noteLivesOut`).
    var livesOutToday: Int { AppSession.shared.livesOutToday(DayKey.key(for: Date())) }

    /// Call when the lives ran out (lives_out trigger counts 2 per day).
    func noteLivesOut() { AppSession.shared.noteLivesOut(DayKey.key(for: Date())) }

    // MARK: History

    func recordOfferShown(_ offer: OfferDef, now: Date = Date()) {
        let today = DayKey.key(for: now)
        let session = store.state.onboarding.sessionNumber
        store.update { s in
            if s.offerHistory.dayKey != today { s.offerHistory.dayKey = today; s.offerHistory.shownToday = 0 }
            s.offerHistory.shownToday += 1
            if s.offerHistory.lastShownSession != session {
                s.offerHistory.lastShownSession = session
                s.offerHistory.shownThisSession = 0
            }
            s.offerHistory.shownThisSession += 1
            s.offerHistory.lastShownByTrigger[offer.trigger] = now
        }
    }

    func recordOfferClosed(_ trigger: String, now: Date = Date()) {
        let g = RemoteConfigService.shared.object(.offersGlobal)
        store.update { s in
            s.offerHistory.closesInRow[trigger, default: 0] += 1
            if s.offerHistory.closesInRow[trigger, default: 0] >= g.int("ignore_pause_after", 3) {
                s.offerHistory.sleepUntil[trigger] = now.addingTimeInterval(Double(g.int("ignore_pause_days", 7)) * 86_400)
                s.offerHistory.closesInRow[trigger] = 0
            }
        }
    }

    func resetCloses(_ trigger: String) {
        store.update { $0.offerHistory.closesInRow[trigger] = 0 }
    }

    func logRescueGemSheet(packShown: ProductID, bought: Bool) {
        Analytics.log(.rescueGemSheet(packShown: packShown.rawValue, bought: bought))
    }
}

extension Album {
    /// Cards that are the only missing card of their set (8/9), rarest first (set_last_card trigger, jokers).
    func lastMissingCards() -> [CardDef] {
        var out: [CardDef] = []
        for set in sets {
            let cards = cards(inSet: set.id)
            let missing = cards.filter { !isOwned($0.id) }
            if cards.count >= 2, missing.count == 1 { out.append(missing[0]) }
        }
        return out.sorted { $0.rarity > $1.rarity }
    }
}
