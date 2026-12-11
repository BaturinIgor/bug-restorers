//
//  Analytics.swift
//  GameCore
//
//  One enum case per event of 04-analytics-firebase.md. All events go through
//  `Analytics.log(_:)`, which adds the common parameters and sends them to
//  Firebase Analytics (or prints them when the package is not linked).
//

import Foundation
#if canImport(FirebaseCore)
import FirebaseCore
#endif
#if canImport(FirebaseAnalytics)
import FirebaseAnalytics
#endif
#if canImport(FirebaseCrashlytics)
import FirebaseCrashlytics
#endif

// MARK: - Events

enum AnalyticsEvent {
    // 3.1 Lifecycle & tech
    case appOpenCustom(coldStart: Bool, loadMs: Int)
    case remoteConfigFetched(status: String, ms: Int)
    case consentShown
    case consentResult(status: String)                 // obtained / not_required / denied
    case attPromptShown
    case attResult(status: String)                     // authorized / denied / restricted
    case notificationPermission(granted: Bool)
    case screenView(screenName: String, screenClass: String, fromScreen: String)
    case settingsChanged(setting: String, value: String)
    case errorShown(kind: String, code: String)

    // 3.2 Onboarding
    case tutorialBegin
    case tutorialStep(step: Int, stepName: String, durationSec: Int)
    case tutorialComplete(durationSec: Int)
    case level10Reached(daysSinceInstall: Int)
    case level30Reached(daysSinceInstall: Int)
    case level50Reached(daysSinceInstall: Int)
    case level100Reached(daysSinceInstall: Int)

    // 3.3 Levels
    case levelStart(level: Int, attempt: Int, isHard: Int, boostersPreselected: [String], source: String)
    /// Sampled: log only when `Analytics.moveSamplingEnabled`.
    case levelMove(level: Int, moveIndex: Int, species: String, cellsEaten: Int, result: String)
    case boosterUsed(level: Int, booster: String, moveIndex: Int, source: String)
    case levelComplete(level: Int, attempt: Int, stars: Int, moves: Int, par: Int, durationSec: Int,
                       chargesLeft: Int, boostersUsed: Int, continuesUsed: Int, coinsEarned: Int)
    case levelFail(level: Int, attempt: Int, moves: Int, cellsLeft: Int, durationSec: Int)
    case levelContinue(level: Int, method: String, cost: Int)                 // coins / ad
    case levelQuit(level: Int, moves: Int, durationSec: Int, reason: String)  // pause_exit / app_background
    case levelRestart(level: Int, moves: Int)
    case hintUsed(level: Int, moveIndex: Int)
    case undoUsed(level: Int, moveIndex: Int, free: Bool)
    /// Round 3: the move just played put 3 stars out of reach; the gentle toast "The star is slipping" was shown.
    case starLostHintShown(level: Int, moveIndex: Int, par: Int)
    /// Round 3: "Where did I lose a move?" on the win screen (< 3 stars). found = the review found the move;
    /// lostMove = its 1-based index (0 if not found).
    case whereLostTap(level: Int, stars: Int, moves: Int, par: Int, found: Bool, lostMove: Int)
    /// Round 3: "Replay for 3 stars" (free attempt: a fail or quit does not take a life).
    case replayForStars(level: Int, stars: Int)
    /// Round 3: the shop showed a tab with more products than `shop_tab_max_items` and "More" was tapped.
    case shopMoreTap(tab: String)
    case perfThrottle(on: Bool, thermal: Int)
    case paintingComplete(paintingId: String, hall: String)
    case shareTap(content: String, itemId: String)                // painting / daily / album
    case shareComplete(content: String, target: String)

    // 3.4 Economy
    case earnVirtualCurrency(currency: String, value: Int, source: String)
    case spendVirtualCurrency(currency: String, value: Int, itemName: String)
    case livesEmpty(level: Int, minutesToNext: Int)
    case livesRefill(method: String)                              // timer / ad / coins / iap

    // 3.5 Purchases
    case shopOpen(source: String)                                 // topbar / offer / lives_empty / fail / pass
    case offerShown(offerId: String, trigger: String, price: Double)
    case offerClick(offerId: String)
    case offerClose(offerId: String)
    case iapInitiated(productId: String, price: Double, currency: String, placement: String)
    case purchase(transactionId: String, value: Double, currency: String, productId: String, placement: String)
    case iapFailed(productId: String, reason: String)             // cancelled / pending / failed / unverified
    case restorePurchases(count: Int)
    // Subscriptions (VIP "Restorers Club") and paywall
    case subscriptionStart(productId: String, period: String, isTrial: Bool, resubscribe: Bool, value: Double,
                           currency: String, placement: String)
    case subscriptionRenew(productId: String, period: String, renewalCount: Int, fromTrial: Bool, planChange: Bool,
                           value: Double, currency: String)
    case subscriptionCancelDetected(productId: String, daysLeft: Int)
    case subscriptionExpired(productId: String, reason: String)       // cancelled / billing / billing_retry / revoked
    case trialStart(productId: String, trialDays: Int)
    case paywallShown(placement: String, defaultPlan: String, trialEligible: Bool)
    case paywallClose(placement: String, purchased: Bool, durationSec: Int)
    case vipDailyClaim(gems: Int, skin: String)

    // 3.6 Ads
    case adRequest(format: String, placement: String)
    case adLoadResult(format: String, placement: String, status: String, ms: Int, errorCode: String)
    case adOfferShown(placement: String)
    case adOfferClick(placement: String)
    case adShow(format: String, placement: String)
    case adRewardEarned(placement: String, ladderCount: Int)
    case adClosed(format: String, placement: String, watchedFull: Bool)
    /// Standard revenue event. Logged manually only when RC `analytics_manual_ad_impression` is true
    /// (AdMob linked to Firebase already logs it; a manual copy would double ad revenue).
    case adImpression(adSource: String, adFormat: String, adUnitName: String, value: Double, currency: String)
    /// Custom copy of every AdMob paid event for our own BigQuery (not counted as revenue by GA4).
    case adRevenuePaid(adSource: String, adFormat: String, adUnitName: String, value: Double, currency: String, precision: String)
    case adLadderReward(step: Int, reward: String)
    case interstitialSkippedRule(rule: String)   // min_level / cooldown / no_ads / after_fail / session_start / recent_purchase / not_ready

    // 3.7 Meta: cards, album, collection
    case packOpen(packType: String, source: String)
    case cardReceived(cardId: String, setId: String, rarity: Int, isNew: Bool, source: String)
    case setComplete(setId: String, daysSinceSeasonStart: Int)
    case albumComplete(seasonId: String, daysSinceSeasonStart: Int)
    case starChestOpen(chest: String, starsSpent: Int)            // small / big
    case cardEquip(cardId: String, species: String)
    case albumOpen(setId: String)                                 // "all" for the album root
    case cardView(cardId: String)
    case collectionOpen(tab: String)
    case packOddsView(packType: String)

    // 3.8 Events & competitions
    case eventSeen(eventId: String, eventType: String)
    case eventJoin(eventId: String, eventType: String)
    case eventProgress(eventId: String, progress: Int, goal: Int)
    case eventReward(eventId: String, tier: String, reward: String)
    case eventComplete(eventId: String, eventType: String, place: Int)
    case raceResult(eventId: String, place: Int, levelsDone: Int, durationMin: Int)
    case passStep(eventId: String, step: Int, track: String)      // legacy: replaced by passTierClaim
    /// pass_type: season / monthly / year_album; track: free / gold / platinum / premium / legendary / auto
    case passTierClaim(passType: String, passId: String, tier: Int, track: String)
    case passTierSkip(passId: String, tier: Int, gems: Int)
    case dailyRewardClaim(day: Int, streak: Int)
    case dailyTaskComplete(taskId: String)
    case dailyPuzzleComplete(date: String, moves: Int, par: Int, stars: Int)
    case gcLeaderboardOpen
    case achievementUnlocked(achievementId: String)

    /// Firebase event name.
    var name: String {
        switch self {
        case .appOpenCustom: return "app_open_custom"
        case .remoteConfigFetched: return "remote_config_fetched"
        case .consentShown: return "consent_shown"
        case .consentResult: return "consent_result"
        case .attPromptShown: return "att_prompt_shown"
        case .attResult: return "att_result"
        case .notificationPermission: return "notification_permission"
        case .screenView: return "screen_view"
        case .settingsChanged: return "settings_changed"
        case .errorShown: return "error_shown"
        case .tutorialBegin: return "tutorial_begin"
        case .tutorialStep: return "tutorial_step"
        case .tutorialComplete: return "tutorial_complete"
        case .level10Reached: return "level_10_reached"
        case .level30Reached: return "level_30_reached"
        case .level50Reached: return "level_50_reached"
        case .level100Reached: return "level_100_reached"
        case .levelStart: return "level_start"
        case .levelMove: return "level_move"
        case .boosterUsed: return "booster_used"
        case .levelComplete: return "level_complete"
        case .levelFail: return "level_fail"
        case .levelContinue: return "level_continue"
        case .levelQuit: return "level_quit"
        case .levelRestart: return "level_restart"
        case .hintUsed: return "hint_used"
        case .undoUsed: return "undo_used"
        case .starLostHintShown: return "star_lost_hint_shown"
        case .whereLostTap: return "where_lost_tap"
        case .replayForStars: return "replay_for_stars"
        case .shopMoreTap: return "shop_more_tap"
        case .perfThrottle: return "perf_throttle"
        case .paintingComplete: return "painting_complete"
        case .shareTap: return "share_tap"
        case .shareComplete: return "share_complete"
        case .earnVirtualCurrency: return "earn_virtual_currency"
        case .spendVirtualCurrency: return "spend_virtual_currency"
        case .livesEmpty: return "lives_empty"
        case .livesRefill: return "lives_refill"
        case .shopOpen: return "shop_open"
        case .offerShown: return "offer_shown"
        case .offerClick: return "offer_click"
        case .offerClose: return "offer_close"
        case .iapInitiated: return "iap_initiated"
        case .purchase: return "purchase"
        case .iapFailed: return "iap_failed"
        case .restorePurchases: return "restore_purchases"
        case .subscriptionStart: return "subscription_start"
        case .subscriptionRenew: return "subscription_renew"
        case .subscriptionCancelDetected: return "subscription_cancel_detected"
        case .subscriptionExpired: return "subscription_expired"
        case .trialStart: return "trial_start"
        case .paywallShown: return "paywall_shown"
        case .paywallClose: return "paywall_close"
        case .vipDailyClaim: return "vip_daily_claim"
        case .adRequest: return "ad_request"
        case .adLoadResult: return "ad_load_result"
        case .adOfferShown: return "ad_offer_shown"
        case .adOfferClick: return "ad_offer_click"
        case .adShow: return "ad_show"
        case .adRewardEarned: return "ad_reward_earned"
        case .adClosed: return "ad_closed"
        case .adImpression: return "ad_impression"
        case .adRevenuePaid: return "ad_revenue_paid"
        case .adLadderReward: return "ad_ladder_reward"
        case .interstitialSkippedRule: return "interstitial_skipped_rule"
        case .packOpen: return "pack_open"
        case .cardReceived: return "card_received"
        case .setComplete: return "set_complete"
        case .albumComplete: return "album_complete"
        case .starChestOpen: return "star_chest_open"
        case .cardEquip: return "card_equip"
        case .albumOpen: return "album_open"
        case .cardView: return "card_view"
        case .collectionOpen: return "collection_open"
        case .packOddsView: return "pack_odds_view"
        case .eventSeen: return "event_seen"
        case .eventJoin: return "event_join"
        case .eventProgress: return "event_progress"
        case .eventReward: return "event_reward"
        case .eventComplete: return "event_complete"
        case .raceResult: return "race_result"
        case .passStep: return "pass_step"
        case .passTierClaim: return "pass_tier_claim"
        case .passTierSkip: return "pass_tier_skip"
        case .dailyRewardClaim: return "daily_reward_claim"
        case .dailyTaskComplete: return "daily_task_complete"
        case .dailyPuzzleComplete: return "daily_puzzle_complete"
        case .gcLeaderboardOpen: return "gc_leaderboard_open"
        case .achievementUnlocked: return "achievement_unlocked"
        }
    }

    /// Event-specific parameters (common parameters are added by `Analytics.log`).
    var params: [String: Any] {
        func b(_ v: Bool) -> Int { v ? 1 : 0 }
        switch self {
        case let .appOpenCustom(coldStart, loadMs):
            return ["cold_start": b(coldStart), "load_ms": loadMs]
        case let .remoteConfigFetched(status, ms):
            return ["status": status, "ms": ms]
        case .consentShown, .attPromptShown, .tutorialBegin, .gcLeaderboardOpen:
            return [:]
        case let .consentResult(status), let .attResult(status):
            return ["status": status]
        case let .notificationPermission(granted):
            return ["granted": b(granted)]
        case let .screenView(screenName, screenClass, fromScreen):
            return ["screen_name": screenName, "screen_class": screenClass, "from_screen": fromScreen]
        case let .settingsChanged(setting, value):
            return ["setting": setting, "value": value]
        case let .errorShown(kind, code):
            return ["kind": kind, "code": code]
        case let .tutorialStep(step, stepName, durationSec):
            return ["step": step, "step_name": stepName, "duration_sec": durationSec]
        case let .tutorialComplete(durationSec):
            return ["duration_sec": durationSec]
        case let .level10Reached(d), let .level30Reached(d), let .level50Reached(d), let .level100Reached(d):
            return ["days_since_install": d]
        case let .levelStart(level, attempt, isHard, boosters, source):
            return ["level": level, "attempt": attempt, "is_hard": isHard,
                    "boosters_preselected": boosters.joined(separator: ","), "source": source]
        case let .levelMove(level, moveIndex, species, cellsEaten, result):
            return ["level": level, "move_index": moveIndex, "species": species,
                    "cells_eaten": cellsEaten, "result": result]
        case let .boosterUsed(level, booster, moveIndex, source):
            return ["level": level, "booster": booster, "move_index": moveIndex, "source": source]
        case let .levelComplete(level, attempt, stars, moves, par, durationSec, chargesLeft, boostersUsed, continuesUsed, coinsEarned):
            return ["level": level, "attempt": attempt, "stars": stars, "moves": moves, "par": par,
                    "duration_sec": durationSec, "charges_left": chargesLeft, "boosters_used": boostersUsed,
                    "continues_used": continuesUsed, "coins_earned": coinsEarned]
        case let .levelFail(level, attempt, moves, cellsLeft, durationSec):
            return ["level": level, "attempt": attempt, "moves": moves, "cells_left": cellsLeft,
                    "duration_sec": durationSec]
        case let .levelContinue(level, method, cost):
            return ["level": level, "method": method, "cost": cost]
        case let .levelQuit(level, moves, durationSec, reason):
            return ["level": level, "moves": moves, "duration_sec": durationSec, "reason": reason]
        case let .levelRestart(level, moves):
            return ["level": level, "moves": moves]
        case let .hintUsed(level, moveIndex):
            return ["level": level, "move_index": moveIndex]
        case let .undoUsed(level, moveIndex, free):
            return ["level": level, "move_index": moveIndex, "free": b(free)]
        case let .starLostHintShown(level, moveIndex, par):
            return ["level": level, "move_index": moveIndex, "par": par]
        case let .whereLostTap(level, stars, moves, par, found, lostMove):
            return ["level": level, "stars": stars, "moves": moves, "par": par, "found": b(found),
                    "lost_move": lostMove]
        case let .replayForStars(level, stars):
            return ["level": level, "stars": stars]
        case let .perfThrottle(on, thermal):
            return ["on": b(on), "thermal": thermal]
        case let .shopMoreTap(tab):
            return ["tab": tab]
        case let .paintingComplete(paintingId, hall):
            return ["painting_id": paintingId, "hall": hall]
        case let .shareTap(content, itemId):
            return ["content": content, "item_id": itemId]
        case let .shareComplete(content, target):
            return ["content": content, "target": target]
        case let .earnVirtualCurrency(currency, value, source):
            return ["virtual_currency_name": currency, "value": value, "source": source]
        case let .spendVirtualCurrency(currency, value, itemName):
            return ["virtual_currency_name": currency, "value": value, "item_name": itemName]
        case let .livesEmpty(level, minutesToNext):
            return ["level": level, "minutes_to_next": minutesToNext]
        case let .livesRefill(method):
            return ["method": method]
        case let .shopOpen(source):
            return ["source": source]
        case let .offerShown(offerId, trigger, price):
            return ["offer_id": offerId, "trigger": trigger, "price": price]
        case let .offerClick(offerId), let .offerClose(offerId):
            return ["offer_id": offerId]
        case let .iapInitiated(productId, price, currency, placement):
            return ["product_id": productId, "price": price, "currency": currency, "placement": placement]
        case let .purchase(transactionId, value, currency, productId, placement):
            return ["transaction_id": transactionId, "value": value, "currency": currency,
                    "items": [["item_id": productId]], "placement": placement]
        case let .iapFailed(productId, reason):
            return ["product_id": productId, "reason": reason]
        case let .restorePurchases(count):
            return ["count": count]
        case let .subscriptionStart(productId, period, isTrial, resubscribe, value, currency, placement):
            return ["product_id": productId, "period": period, "is_trial": b(isTrial), "resubscribe": b(resubscribe),
                    "value": value, "currency": currency, "placement": placement]
        case let .subscriptionRenew(productId, period, renewalCount, fromTrial, planChange, value, currency):
            return ["product_id": productId, "period": period, "renewal_count": renewalCount,
                    "from_trial": b(fromTrial), "plan_change": b(planChange), "value": value, "currency": currency]
        case let .subscriptionCancelDetected(productId, daysLeft):
            return ["product_id": productId, "days_left": daysLeft]
        case let .subscriptionExpired(productId, reason):
            return ["product_id": productId, "reason": reason]
        case let .trialStart(productId, trialDays):
            return ["product_id": productId, "trial_days": trialDays]
        case let .paywallShown(placement, defaultPlan, trialEligible):
            return ["placement": placement, "default_plan": defaultPlan, "trial_eligible": b(trialEligible)]
        case let .paywallClose(placement, purchased, durationSec):
            return ["placement": placement, "purchased": b(purchased), "duration_sec": durationSec]
        case let .vipDailyClaim(gems, skin):
            return ["gems": gems, "skin": skin]
        case let .adRequest(format, placement):
            return ["format": format, "placement": placement]
        case let .adLoadResult(format, placement, status, ms, errorCode):
            return ["format": format, "placement": placement, "status": status, "ms": ms, "error_code": errorCode]
        case let .adOfferShown(placement), let .adOfferClick(placement):
            return ["placement": placement]
        case let .adShow(format, placement):
            return ["format": format, "placement": placement]
        case let .adRewardEarned(placement, ladderCount):
            return ["placement": placement, "ladder_count": ladderCount]
        case let .adClosed(format, placement, watchedFull):
            return ["format": format, "placement": placement, "watched_full": b(watchedFull)]
        case let .adImpression(adSource, adFormat, adUnitName, value, currency):
            return ["ad_platform": "admob", "ad_source": adSource, "ad_format": adFormat,
                    "ad_unit_name": adUnitName, "value": value, "currency": currency]
        case let .adRevenuePaid(adSource, adFormat, adUnitName, value, currency, precision):
            return ["ad_platform": "admob", "ad_source": adSource, "ad_format": adFormat,
                    "ad_unit_name": adUnitName, "value": value, "currency": currency, "precision": precision]
        case let .adLadderReward(step, reward):
            return ["step": step, "reward": reward]
        case let .interstitialSkippedRule(rule):
            return ["rule": rule]
        case let .packOpen(packType, source):
            return ["pack_type": packType, "source": source]
        case let .cardReceived(cardId, setId, rarity, isNew, source):
            return ["card_id": cardId, "set_id": setId, "rarity": rarity, "card_rarity": rarity,
                    "is_new": b(isNew), "source": source]
        case let .setComplete(setId, days):
            return ["set_id": setId, "days_since_season_start": days]
        case let .albumComplete(seasonId, days):
            return ["season_id": seasonId, "days_since_season_start": days]
        case let .starChestOpen(chest, starsSpent):
            return ["chest": chest, "stars_spent": starsSpent]
        case let .cardEquip(cardId, species):
            return ["card_id": cardId, "species": species]
        case let .albumOpen(setId):
            return ["set_id": setId]
        case let .cardView(cardId):
            return ["card_id": cardId]
        case let .collectionOpen(tab):
            return ["tab": tab]
        case let .packOddsView(packType):
            return ["pack_type": packType]
        case let .eventSeen(eventId, eventType), let .eventJoin(eventId, eventType):
            return ["event_id": eventId, "event_type": eventType]
        case let .eventProgress(eventId, progress, goal):
            return ["event_id": eventId, "progress": progress, "goal": goal]
        case let .eventReward(eventId, tier, reward):
            return ["event_id": eventId, "tier": tier, "reward": reward]
        case let .eventComplete(eventId, eventType, place):
            return ["event_id": eventId, "event_type": eventType, "place": place]
        case let .raceResult(eventId, place, levelsDone, durationMin):
            return ["event_id": eventId, "place": place, "levels_done": levelsDone, "duration_min": durationMin]
        case let .passStep(eventId, step, track):
            return ["event_id": eventId, "step": step, "track": track]
        case let .passTierClaim(passType, passId, tier, track):
            return ["pass_type": passType, "pass_id": passId, "tier": tier, "track": track]
        case let .passTierSkip(passId, tier, gems):
            return ["pass_id": passId, "tier": tier, "gems": gems]
        case let .dailyRewardClaim(day, streak):
            return ["day": day, "streak": streak]
        case let .dailyTaskComplete(taskId):
            return ["task_id": taskId]
        case let .dailyPuzzleComplete(date, moves, par, stars):
            return ["date": date, "moves": moves, "par": par, "stars": stars]
        case let .achievementUnlocked(achievementId):
            return ["achievement_id": achievementId]
        }
    }
}

// MARK: - User properties

enum UserProperty: String, CaseIterable {
    case payerType = "payer_type"
    case levelBand = "level_band"
    case adsWatchedBucket = "ads_watched_bucket"
    case albumProgress = "album_progress"
    case installCohortWeek = "install_cohort_week"
    case abGroup = "ab_group"
    case notifications = "notifications"
    /// none / trial / week / month / year / grace / expired
    case vipStatus = "vip_status"
}

// MARK: - Logger protocol (injected into GameSession)

/// Abstraction so game logic can be tested with a mock logger.
@MainActor
protocol AnalyticsLogger: AnyObject {
    func log(_ event: AnalyticsEvent)
}

/// Default logger that forwards to `Analytics.log`.
@MainActor
final class FirebaseAnalyticsLogger: AnalyticsLogger {
    static let shared = FirebaseAnalyticsLogger()
    func log(_ event: AnalyticsEvent) { Analytics.log(event) }
}

/// Collects events in memory (unit tests, previews).
@MainActor
final class RecordingAnalyticsLogger: AnalyticsLogger {
    private(set) var events: [AnalyticsEvent] = []
    func log(_ event: AnalyticsEvent) { events.append(event) }
}

// MARK: - Analytics facade

@MainActor
enum Analytics {
    /// Game id sent as the `game` common parameter.
    static var gameId: String = "bugs"
    /// Set to false to silence everything (tests).
    static var isEnabled: Bool = true
    /// Prints every event to the console (always true when Firebase is not linked).
    static var debugPrint: Bool = {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }()
    /// Source of the common parameters; tests can replace it.
    static var stateProvider: @MainActor () -> PlayerState = { SaveStore.shared.state }
    /// Current screen id (used as `from_screen` of the next screen_view).
    private(set) static var currentScreen: String = "none"
    /// Optional hook to observe every event (debug overlay, tests).
    static var observer: (@MainActor (String, [String: Any]) -> Void)? = nil

    /// Logs an event with the common parameters.
    static func log(_ event: AnalyticsEvent) {
        guard isEnabled else { return }
        var params = commonParams()
        for (k, v) in event.params { params[k] = v }
        send(name: event.name, params: params)
    }

    /// Logs `screen_view` and remembers the screen. `from` defaults to the previous screen.
    static func screen(_ name: String, from: String? = nil, screenClass: String? = nil) {
        let previous = from ?? currentScreen
        currentScreen = name
        log(.screenView(screenName: name, screenClass: screenClass ?? name, fromScreen: previous))
    }

    /// Sets a Firebase user property (nil clears it).
    static func setUserProperty(_ property: UserProperty, _ value: String?) {
        setUserProperty(value, forName: property.rawValue)
    }

    static func setUserProperty(_ value: String?, forName name: String) {
        guard isEnabled else { return }
        #if canImport(FirebaseAnalytics) && canImport(FirebaseCore)
        if FirebaseApp.app() != nil {
            FirebaseAnalytics.Analytics.setUserProperty(value, forName: name)
        }
        #endif
        if debugPrint || !firebaseLinked {
            print("[Analytics] user_property \(name)=\(value ?? "nil")")
        }
    }

    /// Recomputes user properties derived from the save (call after level win, purchase, day change).
    static func refreshUserProperties() {
        guard isEnabled else { return }
        let s = stateProvider()
        setUserProperty(.payerType, payerType(totalSpent: s.purchases.totalSpent, count: s.purchases.purchaseCount))
        setUserProperty(.levelBand, levelBand(s.maxLevel))
        setUserProperty(.adsWatchedBucket, adsBucket(history: s.daily.adsHistory))
        setUserProperty(.installCohortWeek, cohortWeek(s.firstInstallDate))
        setUserProperty(.abGroup, RemoteConfigService.shared.string(.abGroupLabel))
        setUserProperty(.notifications, s.settings.notificationsOn ? "on" : "off")
        setUserProperty(.vipStatus, s.vip.statusLabel(at: Date()))
        refreshUserPropertiesV2(s)
        #if canImport(FirebaseCrashlytics) && canImport(FirebaseCore)
        if FirebaseApp.app() != nil {
            Crashlytics.crashlytics().setUserID(s.playerId)
        }
        #endif
    }

    /// True for the sampled share of players that log `level_move` (RC analytics_move_sampling).
    static var moveSamplingEnabled: Bool {
        let rate = RemoteConfigService.shared.double(.analyticsMoveSampling)
        let bucket = Int(RaceBots.fnv1a(stateProvider().playerId) % 1_000)
        return Double(bucket) < rate * 1_000
    }

    // MARK: Bucketing helpers (public for tests)

    nonisolated static func payerType(totalSpent: Double, count: Int) -> String {
        if count == 0 { return "non_payer" }
        if totalSpent < 5 { return "minnow" }
        if totalSpent <= 50 { return "dolphin" }
        return "whale"
    }

    nonisolated static func levelBand(_ level: Int) -> String {
        switch level {
        case ..<11: return "1-10"
        case 11...30: return "11-30"
        case 31...60: return "31-60"
        case 61...100: return "61-100"
        case 101...200: return "101-200"
        default: return "200+"
        }
    }

    /// Average rewarded views per day over the last 7 days.
    nonisolated static func adsBucket(history: [String: Int]) -> String {
        let keys = (0..<7).map { DayKey.key(for: Date().addingTimeInterval(-Double($0) * 86_400)) }
        let total = keys.reduce(0) { $0 + (history[$1] ?? 0) }
        let avg = Double(total) / 7.0
        switch avg {
        case ..<0.5: return "0"
        case ..<5.5: return "1-5"
        case ..<15.5: return "6-15"
        default: return "16+"
        }
    }

    nonisolated static func albumBucket(percent: Double) -> String {
        switch percent {
        case ..<25: return "0-25"
        case ..<50: return "25-50"
        case ..<75: return "50-75"
        default: return "75-100"
        }
    }

    /// ISO week, e.g. "2027-W05".
    nonisolated static func cohortWeek(_ date: Date) -> String {
        let cal = Calendar(identifier: .iso8601)
        let comps = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return String(format: "%04d-W%02d", comps.yearForWeekOfYear ?? 0, comps.weekOfYear ?? 0)
    }

    // MARK: Private

    private static var firebaseLinked: Bool {
        #if canImport(FirebaseAnalytics)
        return true
        #else
        return false
        #endif
    }

    private static var appVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0"
    }

    static func commonParams() -> [String: Any] {
        let s = stateProvider()
        return [
            "game": gameId,
            "app_version": appVersion,
            "session_number": s.sessionCount,
            "level_max": s.maxLevel,
            "coins_balance": s.coins,
            "gems_balance": s.gems,
            "vip": s.vip.isActive(at: Date()) ? 1 : 0,
            "lives": s.lives,
            "is_payer": s.isPayer ? 1 : 0,
            "no_ads": s.purchases.noAds ? 1 : 0
        ]
    }

    static func send(name: String, params: [String: Any]) {
        observer?(name, params)
        if name == "screen_view", let sn = params["screen_name"] {
            ExitWatch.shared.crumb("screen \(sn)")
        } else {
            ExitWatch.shared.crumb(name)
        }
        #if canImport(FirebaseAnalytics) && canImport(FirebaseCore)
        if FirebaseApp.app() != nil {
            FirebaseAnalytics.Analytics.logEvent(name, parameters: sanitize(params))
        }
        #endif
        #if canImport(FirebaseCrashlytics) && canImport(FirebaseCore)
        if FirebaseApp.app() != nil {
            Crashlytics.crashlytics().log("event \(name)")
        }
        #endif
        if debugPrint || !firebaseLinked {
            var parts: [String] = []
            for key in params.keys.sorted() {
                parts.append("\(key)=\(params[key] ?? "")")
            }
            let body = parts.joined(separator: " ")
            print("[Analytics] \(name) \(body)")
        }
    }

    /// Firebase limits: 40-char names, 100-char string values, max 25 params.
    private static func sanitize(_ params: [String: Any]) -> [String: Any] {
        var out: [String: Any] = [:]
        for (k, v) in params {
            let key = String(k.prefix(40))
            if let s = v as? String {
                out[key] = String(s.prefix(100))
            } else {
                out[key] = v
            }
        }
        if out.count > 25 {
            // Drop common params first if an event ever exceeds the limit.
            for k in ["app_version", "lives", "no_ads", "vip", "is_payer", "gems_balance", "coins_balance"] where out.count > 25 {
                out.removeValue(forKey: k)
            }
        }
        return out
    }
}

// MARK: - Day keys

/// Local-calendar day keys "yyyy-MM-dd" used by daily systems.
enum DayKey {
    static func key(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Next local midnight after `date`.
    static func nextMidnight(after date: Date, calendar: Calendar = .current) -> Date {
        let start = calendar.startOfDay(for: date)
        return calendar.date(byAdding: .day, value: 1, to: start) ?? date.addingTimeInterval(86_400)
    }

    /// Whole calendar days between two day keys' dates (b - a).
    static func daysBetween(_ a: Date, _ b: Date, calendar: Calendar = .current) -> Int {
        let sa = calendar.startOfDay(for: a)
        let sb = calendar.startOfDay(for: b)
        return calendar.dateComponents([.day], from: sa, to: sb).day ?? 0
    }
}
