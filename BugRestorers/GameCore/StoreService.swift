//
//  StoreService.swift
//  GameCore
//
//  StoreKit 2: product loading, purchase with verification, Transaction.updates
//  listener, restore (AppStore.sync), granting contents through Economy,
//  purchase analytics, the Remote Config driven offers (IAP or gem-priced), and the
//  VIP "Restorers Club" auto-renewable subscriptions:
//
//  - entitlement source of truth: `Product.SubscriptionInfo.status` of the subscription group
//    (state subscribed / inGracePeriod = entitled; inBillingRetryPeriod / expired / revoked = not),
//    refreshed at launch, on foreground, after purchase / restore and on every Transaction.updates
//    item; offline fallback: the latest auto-renewable transaction in Transaction.currentEntitlements;
//  - VIPResolver (VIP.swift) turns each status into PlayerState.vip + lifecycle analytics
//    (subscription_start, trial_start, subscription_renew, subscription_cancel_detected,
//    subscription_expired); paid periods are also logged as `purchase` (revenue) once per
//    transaction id;
//  - paywall rules: price, period and auto-renewal terms are shown by VIPView; trial text only
//    when `isEligibleForIntroOffer`; "Manage subscription" = AppStore.showManageSubscriptions.
//

import Foundation
import StoreKit
import Combine
import UIKit

/// Result of `StoreService.purchase`.
struct PurchaseFailure: Equatable {
    var product: ProductID
    var reason: String
    var at: Date
}

enum PurchaseOutcome: Equatable {
    case success(RewardBundle)
    case cancelled
    case pending
    case failed(String)
}

// MARK: - Offers (Remote Config `offers`)

enum OfferTrigger: String {
    case starter
    case failStreak = "fail_streak"
    case lowCoins = "low_coins"
    case lowGems = "low_gems"
    case seasonEnd = "season_end"
    // docs/09 1.8
    case bossFail = "boss_fail"
    case rescueNoGems = "rescue_no_gems"
    case setLastCard = "set_last_card"
    case livesOut = "lives_out"
    case passMid = "pass_mid"
    case lapsedReturn = "lapsed_return"
    case collectorMonthly = "collector_monthly"
    /// Last 48 h of a pass / stamp / puzzle event at 60%..<100%: $1.99 to finish it (once per event).
    case eventAlmostDone = "event_almost_done"
}

/// An offer. `product` is a ProductID raw value (IAP offer) or "gems" (gem-priced offer:
/// `gems` is the price and `reward` the contents; shown only when the player can afford it).
struct OfferDef: Codable, Identifiable, Equatable {
    var id: String
    var trigger: String
    var product: String
    var minLevel: Int? = nil
    var durationH: Int? = nil
    var threshold: Int? = nil
    var hours: Int? = nil
    var gems: Int? = nil
    var reward: RewardBundle? = nil
    // v2 (docs/09 1.8)
    /// PlayerSegment raw values the offer is for (nil = everyone).
    var segments: [String]? = nil
    /// set_last_card: the missing card's rarity must be >= this (joker_bundle: 5 means 4-5 stars).
    var maxRarityMissing: Int? = nil
    /// pass_mid: day of the season pass.
    var day: Int? = nil
    /// pass_mid: steps reached.
    var minSteps: Int? = nil
    /// starter: from this session number (docs/10: not in the first session).
    var minSession: Int? = nil
    /// event_almost_done: the live event this offer finishes (set by `offer(for:)`, not by RC).
    var eventId: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, trigger, product, threshold, hours, gems, reward, segments, day
        case eventId = "event_id"
        case minLevel = "min_level"
        case durationH = "duration_h"
        case maxRarityMissing = "max_rarity_missing"
        case minSteps = "min_steps"
        case minSession = "min_session"
    }

    var productId: ProductID? { ProductID(rawValue: product) }
    var isGemOffer: Bool { product == "gems" }
}

@MainActor
final class StoreService: ObservableObject {
    static let shared = StoreService()
    /// Dedupe window for granted transaction ids. Was 300: StoreKit can re-deliver older transactions
    /// (Transaction.updates / unfinished / restore), and a trimmed id was granted a second time.
    /// 5000 ids (~100 KB) covers any realistic purchase history.
    static let maxProcessedTransactionIds = 5_000

    /// Loaded StoreKit products by id.
    @Published private(set) var products: [ProductID: Product] = [:]
    @Published private(set) var isLoading: Bool = false
    @Published private(set) var purchaseInProgress: ProductID? = nil
    /// Introductory offer eligibility per VIP plan (Apple decides per subscription group).
    @Published private(set) var introEligible: [ProductID: Bool] = [:]

    let store: SaveStore
    let economy: Economy
    private var updatesTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()
    private var paywallOpen: (placement: String, shownAt: Date)? = nil

    init(store: SaveStore? = nil, economy: Economy? = nil) {
        self.store = store ?? SaveStore.shared
        self.economy = economy ?? Economy.shared
        self.store.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    // MARK: Lifecycle

    /// Starts the Transaction.updates listener and loads products, entitlements and the
    /// subscription status. Call once at launch.
    func start() {
        if updatesTask == nil {
            updatesTask = Task.detached(priority: .background) { [weak self] in
                for await result in Transaction.updates {
                    await self?.handleUpdate(result)
                }
            }
        }
        Task {
            await loadProducts()
            await refreshEntitlements()
            await refreshSubscriptionStatus()
            await refreshIntroEligibility()
        }
    }

    /// Re-checks the subscription when the app returns to the foreground (renewals, cancels).
    func appBecameActive() {
        Task {
            // Launched offline: products (prices, subscription status source) were never loaded.
            if products.isEmpty {
                await loadProducts()
                await refreshIntroEligibility()
            }
            await refreshSubscriptionStatus()
        }
    }

    /// Loads products if none are loaded yet (shop / paywall opened after an offline launch).
    func loadProductsIfNeeded() async {
        guard products.isEmpty, !isLoading else { return }
        await loadProducts()
        await refreshIntroEligibility()
    }

    /// Loads all products from the App Store.
    func loadProducts() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let list = try await Product.products(for: ProductID.allCases.map { $0.storeId })
            var map: [ProductID: Product] = [:]
            for p in list {
                if let id = ProductID(storeId: p.id) { map[id] = p }
            }
            products = map
        } catch {
            print("[Store] products load failed: \(error)")
            Analytics.log(.errorShown(kind: "store_load", code: String(describing: (error as NSError).code)))
        }
    }

    // MARK: Display helpers

    /// Localized App Store price ("$4.99", "449 ₽"). Before products load (or offline) a neutral
    /// placeholder: never a hard-coded USD price, which would be wrong in every other storefront.
    func displayPrice(_ id: ProductID) -> String {
        if let p = products[id] { return p.displayPrice }
        return "…"
    }

    func priceValue(_ id: ProductID) -> Double {
        if let p = products[id] { return NSDecimalNumber(decimal: p.price).doubleValue }
        return id.fallbackPriceUSD
    }

    func currencyCode(_ id: ProductID) -> String {
        if let p = products[id] { return p.priceFormatStyle.currencyCode }
        return "USD"
    }

    /// Price per week of a VIP plan in the store currency ("$0.96"), for the paywall comparison line.
    func pricePerWeek(_ id: ProductID) -> String? {
        guard let period = id.vipPeriod else { return nil }
        let weeks = Double(period.days) / 7.0
        // Only from the StoreKit price, in the storefront currency (no USD fallback).
        guard let p = products[id] else { return nil }
        let value = NSDecimalNumber(decimal: p.price).doubleValue / max(1, weeks)
        return p.priceFormatStyle.format(Decimal(value))
    }

    var hasNoAds: Bool { store.state.purchases.noAds }
    var isPayer: Bool { store.state.isPayer }

    /// True if any purchase happened within `days` (interstitials are off for 7 days after a purchase).
    func purchasedWithin(days: Int, now: Date = Date()) -> Bool {
        guard let d = store.state.purchases.lastPurchaseDate else { return false }
        return now.timeIntervalSince(d) < Double(days) * 86_400
    }

    /// First purchase of this gem pack still gets the x`gems_first_purchase_multiplier` bonus.
    func firstPurchaseBonusAvailable(_ id: ProductID) -> Bool {
        id.isGemPack && !store.state.purchases.gemPackBonusUsed.contains(id.rawValue)
    }

    var gemsFirstPurchaseMultiplier: Int { max(1, RemoteConfigService.shared.int(.gemsFirstPurchaseMultiplier)) }

    /// Whether a product can be bought now (passes already owned, no_ads owned, same VIP plan active).
    func canPurchase(_ id: ProductID) -> Bool {
        let s = store.state
        switch id {
        case .noAds:
            // Audit 9.2: never sold while interstitials are off (RC ads_inter_daily_cap 0): it would sell nothing.
            // Hides it from offers too (isEligible); restore still applies an owned entitlement.
            return !s.purchases.noAds && AdsService.interstitialsEnabled
        case .eventPass:
            // Round 14 (PassSaleGuard.swift): not sold, in the pass screen or in any offer, while the grand
            // prize of the running pass is out of reach.
            if let pass = LiveEvents.shared.activePass {
                return !LiveEvents.shared.hasGoldTrack(pass) && LiveEvents.shared.passGoldSaleAllowed
            }
            return !s.purchases.pendingPassGold && !s.purchases.pendingPassPlatinum
        case .eventPassPlatinum:
            if let pass = LiveEvents.shared.activePass {
                return !LiveEvents.shared.hasGoldTrack(pass) && LiveEvents.shared.passGoldSaleAllowed
            }
            return !s.purchases.pendingPassPlatinum
        case .eventPassUpgrade:
            guard let pass = LiveEvents.shared.activePass else { return false }
            return LiveEvents.shared.hasGoldTrack(pass) && !LiveEvents.shared.hasPlatinumTrack(pass)
        case .vipWeekly, .vipMonthly, .vipYearly:
            return !(economy.isVIP && s.vip.productId == id.rawValue)
        case .boardRolls:
            // Rolls only make sense while a board event runs (a late grant falls back to gems, see grant).
            return FeatureGate.shared.isRevealed(.events) && LiveEvents.shared.activeBoardEvent != nil
        case .greenhouseKit:
            return Greenhouse.shared.isUnlocked
        case .gemPiggy:
            // Gem piggy bank: only once it holds RC gem_piggy.min_open gems.
            return economy.gemPiggyCanOpen
        case .livesUnlimited1h:
            // Round 14 (RC `lives_full_sale_guard`): an hour of unlimited lives on a full bar sells almost nothing.
            return !economy.unlimitedLivesSaleBlocked
        default:
            return true
        }
    }

    /// Shown in the UI only when the App Store returned it (created in ASC), it is enabled and buyable now.
    func isOnSale(_ id: ProductID) -> Bool {
        products[id] != nil && isProductEnabled(id) && canPurchase(id)
    }

    // MARK: Purchase

    /// Buys a product. `placement` = where the button was (shop, offer, lives_empty, fail, pass, paywall_...).
    /// Last real purchase failure (not cancel / pending / busy): RootView shows "Write to us" (Feedback.swift).
    @Published var lastFailure: PurchaseFailure? = nil

    /// `purchase` answers `.failed(busyReason)` while another purchase is running: not an error to show.
    static let busyReason = "busy"

    /// Tests: stands in for `loadProducts()` inside `purchase` (a load that can be held open).
    var productsLoader: (() async -> Void)? = nil

    private func failed(_ id: ProductID, _ reason: String) -> PurchaseOutcome {
        lastFailure = PurchaseFailure(product: id, reason: reason, at: Date())
        return .failed(reason)
    }

    func purchase(_ id: ProductID, placement: String) async -> PurchaseOutcome {
        guard purchaseInProgress == nil else { return .failed(StoreService.busyReason) }
        guard canPurchase(id) else { return .failed("already_owned") }
        // Review round 14: the flag goes up BEFORE the first `await`. It used to be set after
        // `await loadProducts()`, so a second tap while the products were still loading (first launch,
        // slow network) passed the guard above and a consumable could be bought twice.
        purchaseInProgress = id
        defer { purchaseInProgress = nil }
        if products[id] == nil {
            if let productsLoader { await productsLoader() } else { await loadProducts() }
        }
        guard let product = products[id] else {
            Analytics.log(.iapFailed(productId: id.rawValue, reason: "failed"))
            Analytics.log(.errorShown(kind: "purchase", code: "product_unavailable"))
            return failed(id, "product_unavailable")
        }
        Analytics.log(.iapInitiated(productId: id.rawValue, price: priceValue(id), currency: currencyCode(id), placement: placement))
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    if id.isSubscription {
                        applySubscription(snapshot(from: transaction, renewal: nil), placement: placement)
                        await transaction.finish()
                        await refreshSubscriptionStatus(placement: placement)
                        await refreshIntroEligibility()
                        paywallPurchased = true
                        return .success(.empty)
                    }
                    let reward = grant(transaction: transaction, placement: placement)
                    await transaction.finish()
                    return .success(reward)
                case .unverified(_, let error):
                    Analytics.log(.iapFailed(productId: id.rawValue, reason: "unverified"))
                    Analytics.log(.errorShown(kind: "purchase", code: "unverified"))
                    print("[Store] unverified transaction: \(error)")
                    return failed(id, "unverified")
                }
            case .userCancelled:
                Analytics.log(.iapFailed(productId: id.rawValue, reason: "cancelled"))
                return .cancelled
            case .pending:
                Analytics.log(.iapFailed(productId: id.rawValue, reason: "pending"))
                return .pending
            @unknown default:
                Analytics.log(.iapFailed(productId: id.rawValue, reason: "failed"))
                return failed(id, "unknown")
            }
        } catch {
            Analytics.log(.iapFailed(productId: id.rawValue, reason: "failed"))
            Analytics.log(.errorShown(kind: "purchase", code: String((error as NSError).code)))
            return failed(id, error.localizedDescription)
        }
    }

    /// "Restore purchases": syncs with the App Store, re-applies non-consumables and the VIP
    /// subscription. Returns how many entitlements were found.
    @discardableResult
    func restore() async -> Int {
        do {
            try await AppStore.sync()
        } catch {
            Analytics.log(.errorShown(kind: "restore", code: String((error as NSError).code)))
        }
        var count = await refreshEntitlements()
        await refreshSubscriptionStatus(placement: "restore")
        await refreshIntroEligibility()
        if economy.isVIP { count += 1 }
        Analytics.log(.restorePurchases(count: count))
        return count
    }

    /// Applies current non-consumable entitlements (no_ads). Returns how many were found.
    /// Auto-renewable entitlements are handled by `refreshSubscriptionStatus`.
    @discardableResult
    func refreshEntitlements() async -> Int {
        var count = 0
        for await result in Transaction.currentEntitlements {
            guard case .verified(let tx) = result else { continue }
            guard tx.revocationDate == nil else { continue }
            if let id = ProductID(storeId: tx.productID), id.kind == .nonConsumable {
                count += 1
                applyNonConsumable(id)
            }
        }
        return count
    }

    // MARK: Subscriptions (VIP)

    var vip: VIPState { store.state.vip }

    /// Reads the subscription group status from StoreKit and applies it to PlayerState.vip.
    func refreshSubscriptionStatus(placement: String = "status") async {
        var fetched = false
        var statuses: [Product.SubscriptionInfo.Status] = []
        if let sub = ProductID.vipPlans.compactMap({ products[$0]?.subscription }).first {
            if let list = try? await sub.status {
                statuses = list
                fetched = true
            }
        }
        if fetched {
            let snaps = statuses.compactMap { snapshot(from: $0) }
            if let best = StoreService.bestSnapshot(snaps) {
                applySubscription(best, placement: placement)
            } else if store.state.vip.isActive(at: Date()) {
                // StoreKit knows no subscription for this Apple ID any more (refund, other account).
                expireLocalVIP(reason: "revoked")
            }
            return
        }
        // Offline / products not loaded: the latest auto-renewable transaction.
        if let snap = await entitlementSnapshot() {
            applySubscription(snap, placement: placement)
        }
    }

    /// Updates trial eligibility for the paywall.
    func refreshIntroEligibility() async {
        var map: [ProductID: Bool] = [:]
        for id in ProductID.vipPlans {
            guard let sub = products[id]?.subscription else { continue }
            map[id] = await sub.isEligibleForIntroOffer
        }
        introEligible = map
    }

    /// Free-trial length in days if the plan has a free-trial introductory offer (regardless of eligibility).
    func freeTrialDays(_ id: ProductID) -> Int? {
        guard let offer = products[id]?.subscription?.introductoryOffer, offer.paymentMode == .freeTrial else { return nil }
        let unitDays: Int
        switch offer.period.unit {
        case .day: unitDays = 1
        case .week: unitDays = 7
        case .month: unitDays = 30
        case .year: unitDays = 365
        @unknown default: unitDays = 1
        }
        return offer.period.value * unitDays
    }

    /// Trial days to show on the paywall: only when the player is eligible (never a misleading trial).
    func trialDaysIfEligible(_ id: ProductID) -> Int? {
        guard introEligible[id] == true else { return nil }
        return freeTrialDays(id)
    }

    /// Opens the system "Manage subscription" sheet (falls back to the App Store account page).
    func showManageSubscriptions() async {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        if let scene {
            do {
                try await AppStore.showManageSubscriptions(in: scene)
                await refreshSubscriptionStatus(placement: "manage")
                return
            } catch {
                Analytics.log(.errorShown(kind: "manage_subscriptions", code: String((error as NSError).code)))
            }
        }
        if let url = URL(string: "https://apps.apple.com/account/subscriptions") {
            _ = await UIApplication.shared.open(url)
        }
    }

    // MARK: Paywall analytics

    private var paywallPurchased = false

    /// Call when the VIP paywall appears.
    func paywallShown(placement: String) {
        paywallOpen = (placement, Date())
        paywallPurchased = false
        let plan = RemoteConfigService.shared.string(.vipDefaultPlan)
        let pid = ProductID(rawValue: plan) ?? .vipYearly
        Analytics.log(.paywallShown(placement: placement, defaultPlan: pid.rawValue,
                                    trialEligible: trialDaysIfEligible(pid) != nil))
    }

    /// Call when the VIP paywall closes.
    func paywallClosed(placement: String) {
        let seconds = paywallOpen.map { Int(Date().timeIntervalSince($0.shownAt)) } ?? 0
        Analytics.log(.paywallClose(placement: placement, purchased: paywallPurchased, durationSec: max(0, seconds)))
        paywallOpen = nil
        paywallPurchased = false
    }

    /// Round 3: at least `days` (RC `vip_paywall_cooldown_days`, min 1) since the last automatic paywall.
    nonisolated static func autoPaywallCooldownOver(last: Date?, now: Date, days: Int) -> Bool {
        guard let last else { return true }
        if now < last { return false }   // clock moved back: wait
        return now.timeIntervalSince(last) >= Double(max(1, days)) * 86_400
    }

    /// Automatic paywall allowed (RC `vip_enabled`, `vip_paywall_min_level` (40), not VIP, 1 auto offer per
    /// session). The 3-day cooldown is checked by the router (`autoPaywallCooldownOver`).
    var canAutoShowPaywall: Bool {
        let rc = RemoteConfigService.shared
        return rc.bool(.vipEnabled) && !economy.isVIP && !AppSession.shared.autoOfferShown
            && store.state.maxLevel >= rc.int(.vipPaywallMinLevel)
    }

    // MARK: Offers

    /// All offers from Remote Config.
    var offers: [OfferDef] { RemoteConfigService.shared.json(.offers, as: [OfferDef].self) ?? [] }

    /// The offer to show for a trigger, or nil (respects: 1 automatic offer per session,
    /// starter shown once and available for 48 h, fail streak threshold, season end window).
    /// Several offers may share a trigger: the first eligible one wins (gem-priced offers need
    /// the player to afford them, so a player without gems gets the IAP offer).
    func offer(for trigger: OfferTrigger, now: Date = Date()) -> OfferDef? {
        guard !AppSession.shared.autoOfferShown else { return nil }
        guard coolersAllow(trigger, now: now) else { return nil }
        guard var def = offers.first(where: {
            $0.trigger == trigger.rawValue && segmentAllows($0) && isEligible($0, trigger: trigger, now: now)
                && isEligibleV2($0, trigger: trigger, now: now)
        }) else { return nil }
        // The finish offer carries the event it was made for, so the purchase finishes exactly that one.
        if trigger == .eventAlmostDone {
            guard let e = LiveEvents.shared.almostDoneEvent else { return nil }
            def.eventId = e.id
        }
        return def
    }

    private func isEligible(_ def: OfferDef, trigger: OfferTrigger, now: Date) -> Bool {
        let s = store.state
        if def.isGemOffer {
            guard let price = def.gems, price > 0, let reward = def.reward, !reward.isEmpty, s.gems >= price,
                  !StoreService.hasRandomContents(reward) else { return false }
        } else {
            guard let pid = def.productId else { return false }
            if !canPurchase(pid) { return false }
            if !isProductEnabled(pid) { return false }
            if trigger == .starter && pid != .starterPack { return false }
        }
        switch trigger {
        case .starter:
            guard !s.purchases.starterPackBought else { return false }
            if s.maxLevel < (def.minLevel ?? 5) { return false }
            if let first = s.purchases.starterOfferFirstShownAt,
               now.timeIntervalSince(first) > Double(def.durationH ?? 48) * 3_600 { return false }
        case .failStreak:
            guard s.failStreak >= (def.threshold ?? 3) else { return false }
        case .lowCoins, .lowGems:
            break
        case .seasonEnd:
            guard let end = Album.shared.seasonEnd else { return false }
            let left = end.timeIntervalSince(now)
            guard left > 0, left < Double(def.hours ?? 24) * 3_600 else { return false }
        case .bossFail, .rescueNoGems, .setLastCard, .livesOut, .passMid, .lapsedReturn, .collectorMonthly, .eventAlmostDone:
            break   // isEligibleV2 (Offers.swift)
        }
        return true
    }

    /// When the starter offer disappears (48 h after first show), for its timer.
    var starterOfferExpiresAt: Date? {
        guard let first = store.state.purchases.starterOfferFirstShownAt else { return nil }
        let hours = offers.first(where: { $0.trigger == OfferTrigger.starter.rawValue })?.durationH ?? 48
        return first.addingTimeInterval(Double(hours) * 3_600)
    }

    /// Call when an offer popup appears. Logs offer_shown and uses the per-session slot.
    func offerShown(_ offer: OfferDef) {
        AppSession.shared.autoOfferShown = true
        if offer.trigger == OfferTrigger.eventAlmostDone.rawValue {
            let events = LiveEvents.shared
            let target = offer.eventId.flatMap { id in events.activeEvents.first { $0.id == id } } ?? events.almostDoneEvent
            if let e = target {
                events.markAlmostDoneOffered(e)
                // Remembered across launches: the purchase may complete later (Transaction.updates).
                store.update { $0.purchases.eventFinishTargetId = e.id }
            }
        }
        if offer.trigger == OfferTrigger.starter.rawValue, store.state.purchases.starterOfferFirstShownAt == nil {
            store.update { $0.purchases.starterOfferFirstShownAt = Date() }
        }
        let price = offer.productId.map { priceValue($0) } ?? 0
        recordOfferShown(offer)
        // v2: offer_shown carries the payer segment (docs/09 8); one event, the v2 form.
        Analytics.log(.offerShownV2(offerId: offer.id, trigger: offer.trigger, price: price, segment: segment.rawValue))
    }

    func offerClicked(_ offer: OfferDef) {
        resetCloses(offer.trigger)
        Analytics.log(.offerClick(offerId: offer.id))
    }
    /// Counts "3 closes in a row -> the trigger sleeps 7 days" (offers_global).
    func offerClosed(_ offer: OfferDef) {
        recordOfferClosed(offer.trigger)
        Analytics.log(.offerClose(offerId: offer.id))
    }

    /// Buys a gem-priced offer. Nil if it is not a gem offer or gems are short.
    func buyOfferWithGems(_ offer: OfferDef) -> RewardBundle? {
        guard offer.isGemOffer, let price = offer.gems, let reward = offer.reward,
              !StoreService.hasRandomContents(reward) else { return nil }
        guard economy.spend(.gems, price, item: "offer_\(offer.id)") else { return nil }
        economy.grant(reward, source: .exchange)
        return reward
    }

    /// Card packs (random cards): gems never buy randomized rewards directly (docs/01, 16).
    nonisolated static func hasRandomContents(_ r: RewardBundle) -> Bool {
        r.packs.values.contains { $0 > 0 }
    }

    // MARK: Private: transactions

    private func handleUpdate(_ result: VerificationResult<Transaction>) async {
        guard case .verified(let tx) = result else { return }
        if let id = ProductID(storeId: tx.productID), id.isSubscription {
            applySubscription(snapshot(from: tx, renewal: nil), placement: "transaction_update")
            await tx.finish()
            await refreshSubscriptionStatus(placement: "transaction_update")
            return
        }
        if tx.revocationDate != nil {
            if let id = ProductID(storeId: tx.productID), id == .noAds {
                store.update { $0.purchases.noAds = false }
            }
            await tx.finish()
            return
        }
        _ = grant(transaction: tx, placement: "transaction_update")
        await tx.finish()
    }

    /// Grants a verified non-subscription transaction once (dedupe by transaction id). Returns the contents.
    private func grant(transaction tx: Transaction, placement: String) -> RewardBundle {
        guard let id = ProductID(storeId: tx.productID), !id.isSubscription else { return .empty }
        let txId = String(tx.id)
        if store.state.purchases.processedTransactionIds.contains(txId) {
            return .empty
        }
        let value = priceValue(id)
        let currency = currencyCode(id)
        var reward = id.contents
        if firstPurchaseBonusAvailable(id) {
            reward.gems *= gemsFirstPurchaseMultiplier
        }
        if id == .greenhouseKit {
            // Seeds of tiers that are still locked become seeds of the best open tier (plantable now).
            reward.seeds = Greenhouse.shared.kitSeeds(reward.seeds)
        }
        if id == .gemPiggy {
            // Gem piggy bank: the gems inside (at least min_open), emptied below together with the tx id record,
            // so a repeated transaction (dedupe above) never pays or empties twice.
            reward.gems = economy.gemPiggyPayout
        }
        store.update { s in
            s.purchases.processedTransactionIds.append(txId)
            if id == .gemPiggy { s.purchases.gemPiggy = 0 }
            if s.purchases.processedTransactionIds.count > Self.maxProcessedTransactionIds {
                s.purchases.processedTransactionIds.removeFirst(s.purchases.processedTransactionIds.count - Self.maxProcessedTransactionIds)
            }
            s.purchases.purchaseCount += 1
            s.purchases.lastPurchaseDate = Date()
            s.purchases.totalSpent += value
            if id == .starterPack { s.purchases.starterPackBought = true }
            s.purchaseLog.append(PurchaseLogEntry(date: Date(), value: value))
            if s.purchaseLog.count > 100 { s.purchaseLog.removeFirst(s.purchaseLog.count - 100) }
            if id.isGemPack && !s.purchases.gemPackBonusUsed.contains(id.rawValue) {
                s.purchases.gemPackBonusUsed.append(id.rawValue)
            }
        }
        economy.grant(reward, source: .iap)
        if id.kind == .nonConsumable { applyNonConsumable(id) }
        switch id {
        case .eventPass:
            if !LiveEvents.shared.activatePassGold() {
                store.update { $0.purchases.pendingPassGold = true }
            }
        case .eventPassPlatinum, .eventPassUpgrade:
            if !LiveEvents.shared.activatePassPlatinum() {
                store.update { $0.purchases.pendingPassPlatinum = true }
            }
        case .monthlyPass:
            Passes.shared.activateMonthlyPremium()
        case .livesUnlimited1h:
            Analytics.log(.livesRefill(method: LivesRefillMethod.iap.rawValue))
        case .eventFinish:
            // The event ended while buying: the same value in gems instead (2 x the $0.99 base rate).
            let targetId = store.state.purchases.eventFinishTargetId
            store.update { $0.purchases.eventFinishTargetId = nil }
            if !LiveEvents.shared.finishAlmostDoneEvent(eventId: targetId) {
                let fallback = RewardBundle.gems(ProductID.gemsXS.gemsAmount * 2)
                economy.grant(fallback, source: .iap)
                reward = reward + fallback
            }
        case .boardRolls:
            // Economy.grant skips rolls (they belong to the live event). No board event running (bought as it
            // ended, restore, Transaction.updates later): the same money in gems instead (gems_s, $4.99).
            if !LiveEvents.shared.grantPurchasedBoardRolls(reward.boardRolls) {
                let fallback = RewardBundle.gems(ProductID.boardRollsFallbackGems)
                economy.grant(fallback, source: .iap)
                reward.boardRolls = 0
                reward = reward + fallback
            }
        case .collectorMonthly:
            // "Коллекционное издание": the legendary skin of the week (showcase hero).
            if let hero = Showcase.shared.hero, hero.kind == .skin, !economy.ownsSkin(hero.id) {
                economy.unlockSkin(hero.id, source: .iap)
                reward.skins.append(hero.id)
            }
        default:
            break
        }
        Analytics.log(.purchase(transactionId: txId, value: value, currency: currency,
                                productId: id.rawValue, placement: placement))
        CoreBus.send(.purchaseCompleted(productId: id.rawValue))
        Analytics.refreshUserProperties()
        return reward
    }

    private func applyNonConsumable(_ id: ProductID) {
        switch id {
        case .noAds:
            if !store.state.purchases.noAds { store.update { $0.purchases.noAds = true } }
        default:
            break
        }
    }

    // MARK: Private: subscription status

    private func snapshot(from tx: Transaction, renewal: Product.SubscriptionInfo.RenewalInfo?) -> SubscriptionSnapshot {
        let pid = ProductID(storeId: tx.productID) ?? .vipMonthly
        let now = Date()
        let state: SubscriptionSnapshot.State
        if tx.revocationDate != nil {
            state = .revoked
        } else if let exp = tx.expirationDate, exp > now {
            state = .subscribed
        } else {
            state = .expired
        }
        return SubscriptionSnapshot(productId: pid, state: state, transactionId: String(tx.id),
                                    originalTransactionId: String(tx.originalID), purchaseDate: tx.purchaseDate,
                                    expirationDate: tx.expirationDate,
                                    gracePeriodExpirationDate: renewal?.gracePeriodExpirationDate,
                                    willAutoRenew: renewal?.willAutoRenew ?? store.state.vip.willAutoRenew,
                                    isIntroOffer: tx.offerType == .introductory)
    }

    private func snapshot(from status: Product.SubscriptionInfo.Status) -> SubscriptionSnapshot? {
        guard case .verified(let tx) = status.transaction, ProductID(storeId: tx.productID) != nil else { return nil }
        var renewal: Product.SubscriptionInfo.RenewalInfo? = nil
        if case .verified(let r) = status.renewalInfo { renewal = r }
        var snap = snapshot(from: tx, renewal: renewal)
        switch status.state {
        case .subscribed: snap.state = .subscribed
        case .inGracePeriod: snap.state = .inGracePeriod
        case .inBillingRetryPeriod: snap.state = .inBillingRetry
        case .revoked: snap.state = .revoked
        case .expired: snap.state = .expired
        default: break
        }
        return snap
    }

    /// Entitled snapshots first, then the latest expiration.
    nonisolated static func bestSnapshot(_ snaps: [SubscriptionSnapshot]) -> SubscriptionSnapshot? {
        func rank(_ s: SubscriptionSnapshot) -> Int {
            switch s.state {
            case .subscribed, .inGracePeriod: return 2
            case .inBillingRetry: return 1
            case .expired, .revoked: return 0
            }
        }
        return snaps.max { a, b in
            let ra = rank(a), rb = rank(b)
            if ra != rb { return ra < rb }
            return (a.expirationDate ?? .distantPast) < (b.expirationDate ?? .distantPast)
        }
    }

    private func entitlementSnapshot() async -> SubscriptionSnapshot? {
        var best: Transaction? = nil
        for await result in Transaction.currentEntitlements {
            guard case .verified(let tx) = result, tx.productType == .autoRenewable,
                  ProductID(storeId: tx.productID) != nil else { continue }
            if (tx.expirationDate ?? .distantPast) > (best?.expirationDate ?? .distantPast) { best = tx }
        }
        return best.map { snapshot(from: $0, renewal: nil) }
    }

    /// Applies a snapshot: saves VIPState, logs lifecycle events and the paid period.
    private func applySubscription(_ snap: SubscriptionSnapshot, placement: String) {
        let now = Date()
        let before = store.state.vip
        let wasActive = before.isActive(at: now)
        let (after, events) = VIPResolver.apply(snap, to: before, now: now)
        if after != before { store.update { $0.vip = after } }
        let pid = snap.productId
        let period = pid.vipPeriod?.rawValue ?? "unknown"
        for e in events {
            switch e {
            case let .start(p, trial, resubscribe):
                Analytics.log(.subscriptionStart(productId: p.rawValue, period: period, isTrial: trial,
                                                 resubscribe: resubscribe, value: trial ? 0 : priceValue(p),
                                                 currency: currencyCode(p), placement: placement))
                if trial { Analytics.log(.trialStart(productId: p.rawValue, trialDays: freeTrialDays(p) ?? 3)) }
            case let .renew(p, fromTrial, renewals, planChanged):
                Analytics.log(.subscriptionRenew(productId: p.rawValue, period: period, renewalCount: renewals,
                                                 fromTrial: fromTrial, planChange: planChanged,
                                                 value: priceValue(p), currency: currencyCode(p)))
            case let .cancelDetected(p, daysLeft):
                Analytics.log(.subscriptionCancelDetected(productId: p.rawValue, daysLeft: daysLeft))
            case let .expired(p, reason):
                Analytics.log(.subscriptionExpired(productId: p.rawValue, reason: reason))
            }
        }
        recordSubscriptionPayment(snap, placement: placement)
        let isActive = after.isActive(at: now)
        if isActive != wasActive {
            CoreBus.send(.vipChanged(active: isActive))
            if isActive { economy.refreshLives() }
        }
        Analytics.refreshUserProperties()
    }

    /// Logs `purchase` (revenue) once per paid subscription transaction; trials are free.
    private func recordSubscriptionPayment(_ snap: SubscriptionSnapshot, placement: String) {
        guard !snap.isIntroOffer, snap.state == .subscribed || snap.state == .inGracePeriod else { return }
        let txId = snap.transactionId
        let s = store.state
        guard !s.purchases.processedTransactionIds.contains(txId) else { return }
        // Periods paid before this install (restore on a new device) are not new revenue.
        guard snap.purchaseDate > s.firstInstallDate.addingTimeInterval(-3_600) else {
            store.update { $0.purchases.processedTransactionIds.append(txId) }
            return
        }
        let value = priceValue(snap.productId)
        store.update { st in
            st.purchases.processedTransactionIds.append(txId)
            if st.purchases.processedTransactionIds.count > Self.maxProcessedTransactionIds {
                st.purchases.processedTransactionIds.removeFirst(st.purchases.processedTransactionIds.count - Self.maxProcessedTransactionIds)
            }
            st.purchases.purchaseCount += 1
            st.purchases.lastPurchaseDate = Date()
            st.purchases.totalSpent += value
        }
        Analytics.log(.purchase(transactionId: txId, value: value, currency: currencyCode(snap.productId),
                                productId: snap.productId.rawValue, placement: placement))
        CoreBus.send(.purchaseCompleted(productId: snap.productId.rawValue))
    }

    private func expireLocalVIP(reason: String) {
        let pid = store.state.vip.product ?? .vipMonthly
        store.update { s in
            s.vip.expiresAt = Date()
            s.vip.graceUntil = nil
            s.vip.expiredLogged = true
        }
        Analytics.log(.subscriptionExpired(productId: pid.rawValue, reason: reason))
        CoreBus.send(.vipChanged(active: false))
        Analytics.refreshUserProperties()
    }
}
