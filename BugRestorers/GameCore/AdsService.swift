//
//  AdsService.swift
//  GameCore
//
//  AdMob rewarded + interstitial (no banners). Interstitial rules, daily
//  rewarded cap, ad analytics and ad revenue from paidEventHandler (custom
//  ad_revenue_paid always; standard ad_impression only if RC analytics_manual_ad_impression).
//
//  Uses the GoogleMobileAds Swift API of SDK v12+ (RewardedAd, InterstitialAd,
//  Request, MobileAds.shared, FullScreenContentDelegate). In SDK v11 and older
//  the names are prefixed: GADRewardedAd, GADInterstitialAd, GADRequest,
//  GADMobileAds.sharedInstance(), GADFullScreenContentDelegate,
//  GADFullScreenPresentingAd, and `load(withAdUnitID:request:)`.
//
//  Without the package the project still compiles: in DEBUG rewarded ads are
//  simulated (reward granted after 0.5 s), in RELEASE they report "not ready".
//

import Foundation
import Combine
import UIKit
#if canImport(GoogleMobileAds)
import GoogleMobileAds
#endif

// MARK: - Ad unit ids

/// DEBUG builds use Google's public TEST unit ids (never click your own live ads); Release uses the real
/// dawnwell / Bug Restorers AdMob units (GADApplicationIdentifier comes from ADMOB_APP_ID in project.yml).
struct AdUnitIDs {
    #if DEBUG
    static let rewarded = "ca-app-pub-3940256099942544/1712485313"      // Google TEST rewarded
    #else
    static let rewarded = "ca-app-pub-9867750696429328/3535680933"      // dawnwell / Bug Restorers rewarded
    #endif
    /// Google TEST interstitial id in every build: no real interstitial unit exists yet. Safe for release only
    /// because interstitials are off (RC ads_inter_daily_cap 0 -> `AdsService.interstitialsEnabled` false, so
    /// none is loaded or shown, and No Ads is not sold). Create the real unit in AdMob and put it here (Release
    /// branch) BEFORE raising ads_inter_daily_cap above 0.
    static let interstitial = "ca-app-pub-3940256099942544/4411468910"
}

/// Where an ad is offered/shown (analytics `placement`).
enum AdPlacement: String {
    case continueAttempt = "continue"
    case extraLife = "extra_life"
    case doubleReward = "double_reward"
    /// Deprecated in v2 (docs/09 4): never offered.
    case secondPack = "second_pack"
    /// v2: patron piggy bank and the daily goal (docs/09 4.2).
    case adChest = "ad_chest"
    case adGoal = "ad_goal"
    case adLadder = "ad_ladder"
    /// Treats.swift: extra lucky wheel spin.
    case wheelSpin = "wheel_spin"
    /// Greenhouse.swift: a rewarded video skips growth time (own daily cap + the voluntary cap).
    case greenhouseGrow = "greenhouse_grow"
    case levelWin = "level_win"        // interstitial after a win
    case toMap = "to_map"              // interstitial when returning to the map
    case preload = "preload"
}

#if canImport(GoogleMobileAds)
/// Non-isolated delegate proxy: forwards AdMob callbacks to the main actor.
final class AdDelegateProxy: NSObject, FullScreenContentDelegate {
    var onPresent: (@MainActor () -> Void)?
    var onDismiss: (@MainActor () -> Void)?
    var onFail: (@MainActor (Error) -> Void)?

    func adWillPresentFullScreenContent(_ ad: FullScreenPresentingAd) {
        let cb = onPresent
        Task { @MainActor in cb?() }
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        let cb = onDismiss
        Task { @MainActor in cb?() }
    }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        let cb = onFail
        Task { @MainActor in cb?(error) }
    }
}
#endif

/// State of a rewarded-video offer (`AdsService.rewardedOfferState`).
enum RewardedOfferState: Equatable {
    /// A video is loaded and the caps allow it: show the "watch" button.
    case available
    /// Caps allow it, but no video is loaded yet (no fill / offline / loading): "No video right now, try later"
    /// (key `ladder.no_video`).
    case notLoaded
    /// The daily cap (hard, soft or the placement's own) is used up: "That's all for today" (key `ladder.cap`).
    case capReached
    /// Not offered at this placement at all (feature not revealed yet, disabled placement).
    case unavailable
}

@MainActor
final class AdsService: ObservableObject {
    static let shared = AdsService()

    @Published private(set) var rewardedReady: Bool = false
    @Published private(set) var interstitialReady: Bool = false
    /// True while a full-screen ad is on screen (pause game timers / music).
    @Published private(set) var isShowingAd: Bool = false

    private let store: SaveStore
    private let rc: RemoteConfigService
    private var started = false
    private var rewardedLoading = false
    private var interstitialLoading = false
    private var rewardedRetry = 0
    private var interstitialRetry = 0

    #if canImport(GoogleMobileAds)
    private var rewardedAd: RewardedAd?
    private var interstitialAd: InterstitialAd?
    private let rewardedDelegate = AdDelegateProxy()
    private let interstitialDelegate = AdDelegateProxy()
    #endif

    private final class RewardBox { var earned = false }

    init(store: SaveStore? = nil, rc: RemoteConfigService? = nil) {
        self.store = store ?? SaveStore.shared
        self.rc = rc ?? RemoteConfigService.shared
    }

    // MARK: Start

    /// Starts the SDK and preloads ads. Call after UMP consent (`ConsentService.canRequestAds`).
    func start() {
        guard !started else { return }
        started = true
        #if canImport(GoogleMobileAds)
        MobileAds.shared.start { [weak self] _ in
            Task { @MainActor in
                self?.loadRewarded()
                self?.loadInterstitial()
            }
        }
        #else
        #if DEBUG
        rewardedReady = true
        #endif
        #endif
    }

    // MARK: Rewarded

    /// Rewarded videos left today (`ads_daily_cap`).
    var rewardedLeftToday: Int {
        max(0, rc.int(.adsDailyCap) - DailySystems.shared.adsWatchedToday)
    }

    /// Whether a "watch video" button may be shown now.
    var canOfferRewarded: Bool { rewardedLeftToday > 0 && rewardedReady }

    // MARK: v2 caps (docs/09 4.1)

    /// Voluntary videos left today (ad ladder / goal / chest): RC `ads_soft_cap` (12).
    var voluntaryLeftToday: Int { max(0, min(rewardedLeftToday, rc.int(.adsSoftCap) - DailySystems.shared.adsWatchedToday)) }

    /// Per placement: ladder / goal / chest need the soft cap; continue / life / x2 the hard cap and their own caps.
    func canOfferRewarded(_ p: AdPlacement) -> Bool {
        rewardedOfferState(p) == .available
    }

    /// Why a "watch video" button is (not) offered. The UI must tell "daily cap reached, come back tomorrow"
    /// (`.capReached`) apart from "no video loaded right now, try again later" (`.notLoaded`): showing the
    /// daily-cap text with "Watched today: 0" when the ad simply hasn't loaded was a bug.
    func rewardedOfferState(_ p: AdPlacement) -> RewardedOfferState {
        guard rewardedLeftToday > 0 else { return .capReached }
        let underPlacementCap: Bool
        switch p {
        case .adLadder, .adGoal, .adChest:
            guard FeatureGate.shared.isRevealed(.adLadder) else { return .unavailable }
            underPlacementCap = voluntaryLeftToday > 0
        case .wheelSpin, .greenhouseGrow: underPlacementCap = voluntaryLeftToday > 0
        case .extraLife: underPlacementCap = lifeAdAvailable
        case .doubleReward: underPlacementCap = dailyCount(\.doubleToday) < rc.int(.adsDoubleDailyCap)
        case .secondPack: return .unavailable
        case .continueAttempt, .levelWin, .toMap, .preload: underPlacementCap = true
        }
        guard underPlacementCap else { return .capReached }
        return rewardedReady ? .available : .notLoaded
    }

    /// x2 coins for a video: RC `ads_double_rule` ("3stars_or_boss") and `ads_double_daily_cap` (2).
    func doubleAvailable(stars: Int, isBoss: Bool) -> Bool {
        guard rewardedLeftToday > 0 else { return false }
        return Economy.shared.doubleAvailable(stars: stars, isBoss: isBoss)
    }

    /// Lives for video: RC `ads_life_daily_cap` (3).
    var lifeAdAvailable: Bool { rewardedLeftToday > 0 && dailyCount(\.lifeAdsToday) < rc.int(.adsLifeDailyCap) }

    private func dailyCount(_ kp: KeyPath<DailyState, Int>) -> Int {
        {
            // Clock moved forward/back must not reset the caps: same rule as the daily rollover.
            let s = store.state
            let today = ClockGuard.effectiveKey(calendarKey: DayKey.key(for: Date()), lastKey: s.daily.dayKey, now: Date(), state: s)
            return s.daily.dayKey == today ? s.daily[keyPath: kp] : 0
        }()
    }

    /// Call when a "for video" button becomes visible (logs ad_offer_shown).
    func rewardedOfferShown(_ placement: AdPlacement) {
        Analytics.log(.adOfferShown(placement: placement.rawValue))
    }

    /// Shows a rewarded video (logs ad_offer_click, ad_show, ad_reward_earned, ad_closed).
    /// `completion(true)` comes after the ad is closed and only if the reward was earned.
    /// Every earned video also counts toward the daily ad ladder.
    func showRewarded(_ placement: AdPlacement, completion: @escaping @MainActor (Bool) -> Void) {
        ExitWatch.shared.crumb("showRewarded \(placement.rawValue)")
        Analytics.log(.adOfferClick(placement: placement.rawValue))
        // A second tap while an ad is already on screen must not present again.
        guard !isShowingAd else {
            completion(false)
            return
        }
        guard rewardedLeftToday > 0 else {
            Analytics.log(.errorShown(kind: "ad", code: "daily_cap"))
            completion(false)
            return
        }
        #if canImport(GoogleMobileAds)
        guard let ad = rewardedAd, let vc = CoreUI.topViewController() else {
            Analytics.log(.errorShown(kind: "ad", code: "not_ready"))
            loadRewarded()
            completion(false)
            return
        }
        let box = RewardBox()
        rewardedDelegate.onPresent = { [weak self] in
            self?.isShowingAd = true
            SoundEngine.shared.setSuspended(true)
        }
        let finished = RewardBox()
        rewardedDelegate.onDismiss = { [weak self] in
            guard !finished.earned else { return }
            finished.earned = true
            self?.finishRewarded(placement, earned: box.earned, completion: completion)
        }
        rewardedDelegate.onFail = { [weak self] error in
            guard !finished.earned else { return }
            finished.earned = true
            Analytics.log(.errorShown(kind: "ad", code: String((error as NSError).code)))
            self?.finishRewarded(placement, earned: false, completion: completion)
        }
        Analytics.log(.adShow(format: "rewarded", placement: placement.rawValue))
        rewardedAd = nil
        rewardedReady = false
        ad.present(from: vc) {
            box.earned = true
        }
        #else
        #if DEBUG
        Analytics.log(.adShow(format: "rewarded", placement: placement.rawValue))
        isShowingAd = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            Task { @MainActor in self?.finishRewarded(placement, earned: true, completion: completion) }
        }
        #else
        Analytics.log(.errorShown(kind: "ad", code: "sdk_missing"))
        completion(false)
        #endif
        #endif
    }

    private func finishRewarded(_ placement: AdPlacement, earned: Bool, completion: @MainActor (Bool) -> Void) {
        isShowingAd = false
        SoundEngine.shared.setSuspended(false)
        if earned {
            let count = DailySystems.shared.registerRewardedView()
            store.update { s in
                s.rewardedWatchedTotal += 1
                if placement == .extraLife { s.daily.lifeAdsToday += 1 }
                if placement == .doubleReward { s.daily.doubleToday += 1 }
            }
            Analytics.log(.adRewardEarned(placement: placement.rawValue, ladderCount: count))
        }
        Analytics.log(.adClosed(format: "rewarded", placement: placement.rawValue, watchedFull: earned))
        completion(earned)
        loadRewarded()
    }

    /// Async wrapper of `showRewarded`.
    func showRewardedAsync(_ placement: AdPlacement) async -> Bool {
        await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            showRewarded(placement) { ok in cont.resume(returning: ok) }
        }
    }

    // MARK: Interstitial

    /// Why an interstitial must not be shown now, or nil if allowed. Rules (01-common 4):
    /// no_ads; any purchase within 7 days; not after a fail; not before `ads_inter_min_level`;
    /// not in the first 60 s of a session; not within `ads_inter_cooldown_sec` of the last one.
    func interstitialBlockReason(level: Int, afterFail: Bool, now: Date = Date()) -> String? {
        interstitialBlockReason(level: level, afterFail: afterFail, afterBoss: false, now: now)
    }

    /// Interstitials can run at all (RC ads_inter_daily_cap > 0). Off at launch, so the No Ads product and the
    /// VIP "no ads" perk are hidden while it is 0 (they would sell nothing: Apple 3.1.1 / refund risk).
    static var interstitialsEnabled: Bool { RemoteConfigService.shared.int(.adsInterDailyCap) > 0 }

    /// v2 rules (docs/09 4.4, docs/10 1.2): + first_session (ads_inter_min_session), min_wins
    /// (ads_inter_min_wins_in_session), after_rewarded (ads_inter_after_rewarded_sec), daily_cap
    /// (ads_inter_daily_cap), after_boss (ads_inter_after_boss), rewarded_viewer (3+ rewarded videos today).
    func interstitialBlockReason(level: Int, afterFail: Bool, afterBoss: Bool, now: Date = Date()) -> String? {
        if let v1 = interstitialBlockReasonV1(level: level, afterFail: afterFail, now: now) { return v1 }
        let s = store.state
        if s.onboarding.sessionNumber < rc.int(.adsInterMinSession) { return "first_session" }
        if afterBoss && !rc.bool(.adsInterAfterBoss) { return "after_boss" }
        if AppSession.shared.winsThisSession < rc.int(.adsInterMinWinsInSession) { return "min_wins" }
        if let r = s.lastRewardedAt, now.timeIntervalSince(r) < Double(rc.int(.adsInterAfterRewardedSec)) { return "after_rewarded" }
        let today = DayKey.key(for: now)
        let shown = s.daily.dayKey == today ? s.daily.interstitialsToday : 0
        if shown >= rc.int(.adsInterDailyCap) { return "daily_cap" }
        // Players who already watched enough rewarded videos today get no interstitials for the rest of the day.
        let rewardedToday = s.daily.dayKey == today ? s.daily.adsWatchedToday : 0
        if rewardedToday >= AdsService.interSkipAfterRewardedToday { return "rewarded_viewer" }
        return nil
    }

    /// Rewarded videos watched today after which interstitials stop for the rest of the day.
    static let interSkipAfterRewardedToday = 3

    private func interstitialBlockReasonV1(level: Int, afterFail: Bool, now: Date) -> String? {
        let s = store.state
        if s.purchases.noAds { return "no_ads" }
        // VIP "Restorers Club": no interstitials (max with maxSeenDate: clock rollback does not help).
        if s.vip.isActive(at: max(now, s.maxSeenDate)) { return "vip" }
        if let last = s.purchases.lastPurchaseDate,
           now.timeIntervalSince(last) < Double(rc.int(.adsInterPurchaseGraceDays)) * 86_400 {
            return "recent_purchase"
        }
        if afterFail { return "after_fail" }
        if level < rc.int(.adsInterMinLevel) { return "min_level" }
        if now.timeIntervalSince(AppSession.shared.startedAt) < Double(rc.int(.adsInterSessionGraceSec)) {
            return "session_start"
        }
        if let last = s.lastInterstitialAt, now.timeIntervalSince(last) < Double(rc.int(.adsInterCooldownSec)) {
            return "cooldown"
        }
        return nil
    }

    /// Shows an interstitial if all rules allow it; otherwise logs interstitial_skipped_rule.
    /// `completion` is always called (immediately when nothing is shown). Returns true if an ad is shown.
    @discardableResult
    func showInterstitialIfAllowed(level: Int, afterFail: Bool, placement: AdPlacement = .levelWin,
                                   completion: @escaping @MainActor () -> Void = {}) -> Bool {
        showInterstitialIfAllowed(level: level, afterFail: afterFail, afterBoss: false, placement: placement,
                                  completion: completion)
    }

    /// v2: with the boss rule.
    @discardableResult
    func showInterstitialIfAllowed(level: Int, afterFail: Bool, afterBoss: Bool, placement: AdPlacement = .levelWin,
                                   completion: @escaping @MainActor () -> Void = {}) -> Bool {
        if isShowingAd {
            completion()
            return false
        }
        if let rule = interstitialBlockReason(level: level, afterFail: afterFail, afterBoss: afterBoss) {
            Analytics.log(.interstitialSkippedRule(rule: rule))
            completion()
            return false
        }
        #if canImport(GoogleMobileAds)
        guard let ad = interstitialAd, let vc = CoreUI.topViewController() else {
            Analytics.log(.interstitialSkippedRule(rule: "not_ready"))
            loadInterstitial()
            completion()
            return false
        }
        interstitialDelegate.onPresent = { [weak self] in
            self?.isShowingAd = true
            SoundEngine.shared.setSuspended(true)
        }
        // One-shot: the win-screen completion (endGame) must never run twice, even if the SDK reports both a
        // present failure and a dismiss, or a stale callback of an earlier ad arrives.
        let done = RewardBox()
        interstitialDelegate.onDismiss = { [weak self] in
            guard !done.earned else { return }
            done.earned = true
            self?.finishInterstitial(placement, shown: true, completion: completion)
        }
        interstitialDelegate.onFail = { [weak self] error in
            guard !done.earned else { return }
            done.earned = true
            Analytics.log(.errorShown(kind: "ad", code: String((error as NSError).code)))
            self?.finishInterstitial(placement, shown: false, completion: completion)
        }
        Analytics.log(.adShow(format: "interstitial", placement: placement.rawValue))
        store.update { s in
            s.lastInterstitialAt = Date()
            s.daily.interstitialsToday += 1
        }
        interstitialAd = nil
        interstitialReady = false
        ad.present(from: vc)
        return true
        #else
        Analytics.log(.interstitialSkippedRule(rule: "not_ready"))
        completion()
        return false
        #endif
    }

    private func finishInterstitial(_ placement: AdPlacement, shown: Bool, completion: @MainActor () -> Void) {
        isShowingAd = false
        SoundEngine.shared.setSuspended(false)
        Analytics.log(.adClosed(format: "interstitial", placement: placement.rawValue, watchedFull: shown))
        completion()
        loadInterstitial()
    }

    // MARK: Loading

    func loadRewarded() {
        #if canImport(GoogleMobileAds)
        guard started, !rewardedLoading, rewardedAd == nil else { return }
        rewardedLoading = true
        let began = Date()
        Analytics.log(.adRequest(format: "rewarded", placement: AdPlacement.preload.rawValue))
        RewardedAd.load(with: AdUnitIDs.rewarded, request: Request()) { [weak self] ad, error in
            Task { @MainActor in
                guard let self else { return }
                self.rewardedLoading = false
                let ms = Int(Date().timeIntervalSince(began) * 1_000)
                if let ad, error == nil {
                    ad.fullScreenContentDelegate = self.rewardedDelegate
                    self.attachPaidHandler(rewarded: ad)
                    self.rewardedAd = ad
                    self.rewardedReady = true
                    self.rewardedRetry = 0
                    Analytics.log(.adLoadResult(format: "rewarded", placement: AdPlacement.preload.rawValue,
                                                status: "loaded", ms: ms, errorCode: ""))
                } else {
                    let code = error.map { String(($0 as NSError).code) } ?? "unknown"
                    Analytics.log(.adLoadResult(format: "rewarded", placement: AdPlacement.preload.rawValue,
                                                status: "failed", ms: ms, errorCode: code))
                    self.scheduleRetry(rewarded: true)
                }
            }
        }
        #endif
    }

    func loadInterstitial() {
        #if canImport(GoogleMobileAds)
        guard started, !interstitialLoading, interstitialAd == nil else { return }
        // Do not waste requests for players who can never see interstitials.
        guard AdsService.interstitialsEnabled else { return }
        #if !DEBUG
        // Never request Google's TEST unit from a Release build (audit 9.1): no real interstitial unit yet.
        if AdUnitIDs.interstitial.hasPrefix("ca-app-pub-3940256099942544/") { return }
        #endif
        if store.state.purchases.noAds { return }
        if store.state.vip.isActive(at: Date()) { return }
        interstitialLoading = true
        let began = Date()
        Analytics.log(.adRequest(format: "interstitial", placement: AdPlacement.preload.rawValue))
        InterstitialAd.load(with: AdUnitIDs.interstitial, request: Request()) { [weak self] ad, error in
            Task { @MainActor in
                guard let self else { return }
                self.interstitialLoading = false
                let ms = Int(Date().timeIntervalSince(began) * 1_000)
                if let ad, error == nil {
                    ad.fullScreenContentDelegate = self.interstitialDelegate
                    self.attachPaidHandler(interstitial: ad)
                    self.interstitialAd = ad
                    self.interstitialReady = true
                    self.interstitialRetry = 0
                    Analytics.log(.adLoadResult(format: "interstitial", placement: AdPlacement.preload.rawValue,
                                                status: "loaded", ms: ms, errorCode: ""))
                } else {
                    let code = error.map { String(($0 as NSError).code) } ?? "unknown"
                    Analytics.log(.adLoadResult(format: "interstitial", placement: AdPlacement.preload.rawValue,
                                                status: "failed", ms: ms, errorCode: code))
                    self.scheduleRetry(rewarded: false)
                }
            }
        }
        #endif
    }

    private func scheduleRetry(rewarded: Bool) {
        let attempt: Int
        if rewarded { rewardedRetry += 1; attempt = rewardedRetry } else { interstitialRetry += 1; attempt = interstitialRetry }
        let delay = min(64.0, pow(2.0, Double(min(attempt, 6))))
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            Task { @MainActor in
                if rewarded { self?.loadRewarded() } else { self?.loadInterstitial() }
            }
        }
    }

    // MARK: Ad revenue (ad_revenue_paid / optional ad_impression)

    #if canImport(GoogleMobileAds)
    private func attachPaidHandler(rewarded ad: RewardedAd) {
        ad.paidEventHandler = { [weak ad] adValue in
            let source = ad?.responseInfo.loadedAdNetworkResponseInfo?.adSourceName ?? "admob"
            AdsService.logImpression(value: adValue, source: source, format: "rewarded", unit: AdUnitIDs.rewarded)
        }
    }

    private func attachPaidHandler(interstitial ad: InterstitialAd) {
        ad.paidEventHandler = { [weak ad] adValue in
            let source = ad?.responseInfo.loadedAdNetworkResponseInfo?.adSourceName ?? "admob"
            AdsService.logImpression(value: adValue, source: source, format: "interstitial", unit: AdUnitIDs.interstitial)
        }
    }

    /// On iOS `AdValue.value` is already in currency units (Android reports micros, divide by 1e6 there).
    /// Always logs the custom `ad_revenue_paid` (own BigQuery analysis). The standard `ad_impression`
    /// is logged only when RC `analytics_manual_ad_impression` is true: with AdMob linked to Firebase,
    /// AdMob reports `ad_impression` with revenue itself and a manual copy would double ROAS.
    nonisolated private static func logImpression(value: AdValue, source: String, format: String, unit: String) {
        let amount = value.value.doubleValue
        let currency = value.currencyCode
        let precision: String
        // rawValue keeps this independent of the enum case spelling across SDK versions
        // (0 unknown, 1 estimated, 2 publisher provided, 3 precise).
        switch value.precision.rawValue {
        case 3: precision = "precise"
        case 1: precision = "estimated"
        case 2: precision = "publisher_provided"
        default: precision = "unknown"
        }
        Task { @MainActor in
            Analytics.log(.adRevenuePaid(adSource: source, adFormat: format, adUnitName: unit,
                                         value: amount, currency: currency, precision: precision))
            if RemoteConfigService.shared.bool(.analyticsManualAdImpression) {
                Analytics.log(.adImpression(adSource: source, adFormat: format, adUnitName: unit,
                                            value: amount, currency: currency))
            }
        }
    }
    #endif
}
