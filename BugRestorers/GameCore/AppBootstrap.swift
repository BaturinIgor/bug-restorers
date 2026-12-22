//
//  AppBootstrap.swift
//  GameCore
//
//  One place to wire GameCore at launch and on scene-phase changes, so the
//  App target only needs:
//
//      // AppDelegate.application(_:didFinishLaunchingWithOptions:)
//      AppBootstrap.configureFirebase()
//      // RootView .task { await AppBootstrap.shared.launch() }
//      // .onChange(of: scenePhase) { AppBootstrap.shared.scenePhaseChanged($0) }
//

import Foundation
import SwiftUI
import UIKit
#if canImport(FirebaseCore)
import FirebaseCore
#endif

/// Runtime (not persisted) session info.
@MainActor
final class AppSession {
    static let shared = AppSession()
    /// Start of the current session (interstitials are blocked for the first 60 s).
    var startedAt: Date = Date()
    /// One automatic offer per session.
    var autoOfferShown: Bool = false
    var backgroundedAt: Date? = nil
    let processStartedAt: Date = Date()
    /// v2: wins of this session (interstitial `ads_inter_min_wins_in_session`).
    var winsThisSession: Int = 0
    /// v2: days between the previous session start and this one (lapsed_return offer).
    var previousSessionGapDays: Int = 0
    private var livesOut: (day: String, count: Int) = ("", 0)

    /// v2: lives ran out today (lives_out offer: 2nd time in a day).
    func livesOutToday(_ day: String) -> Int { livesOut.day == day ? livesOut.count : 0 }
    func noteLivesOut(_ day: String) {
        livesOut = livesOut.day == day ? (day, livesOut.count + 1) : (day, 1)
    }
}

/// UIKit helpers for SDKs that need a presenting view controller.
@MainActor
enum CoreUI {
    /// The top-most presented view controller of the key window.
    static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap { $0.windows }.first { $0.isKeyWindow } ?? scenes.first?.windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}

@MainActor
final class AppBootstrap: ObservableObject {
    static let shared = AppBootstrap()

    /// True after `launch()` finished (splash can disappear).
    @Published private(set) var isReady: Bool = false
    /// Splash progress 0...1.
    @Published private(set) var progress: Double = 0

    private var launched = false

    /// Call from AppDelegate.didFinishLaunching before anything else.
    /// Needs GoogleService-Info.plist in the target; without it Firebase stays off.
    nonisolated static func configureFirebase() {
        #if canImport(FirebaseCore)
        if FirebaseApp.app() == nil,
           Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil {
            FirebaseApp.configure()
        } else if FirebaseApp.app() == nil {
            print("[AppBootstrap] GoogleService-Info.plist missing: Firebase disabled")
        }
        #endif
    }

    /// Splash work: session start, Remote Config fetch (3 s timeout), service start-up.
    /// Ads are started by ConsentService after UMP (consent screen) or here for returning players.
    func launch() async {
        guard !launched else { return }
        launched = true
        ExitWatch.shared.start()
        let t0 = AppSession.shared.processStartedAt
        let store = SaveStore.shared

        // Session bookkeeping.
        AppSession.shared.startedAt = Date()
        if let prev = store.state.lastSessionStart {
            AppSession.shared.previousSessionGapDays = max(0, Int(Date().timeIntervalSince(prev) / 86_400))
        }
        store.update { s in
            s.sessionCount += 1
            s.lastSessionStart = Date()
        }
        progress = 0.1

        // Remote Config (timeout 3 s, then defaults).
        await RemoteConfigService.shared.fetch(timeout: 3)
        progress = 0.6

        CoreLocale.languageOverride = store.state.settings.language
        Economy.shared.bootstrapIfNeeded()
        // Force-quit mid-level: the pending paid attempt costs its life now (once, cold launch only).
        Economy.shared.settlePendingAttemptOnLaunch()
        // A "hall opened" reward whose scene never closed (kill mid-scene) is paid now, once.
        Museum.shared.settleRoomRewards()
        Album.shared.ensureSeason()
        DailySystems.shared.start()
        LiveEvents.shared.start()
        MuseumFame.shared.start()
        // Treats / ratings listen to CoreBus from launch (a win must not be missed before their first UI use).
        _ = SurpriseChest.shared
        _ = StoryDirector.shared
        _ = ReviewPrompter.shared
        StoreService.shared.start()
        Passes.shared.start()
        // v2 (docs/09 + 10)
        StoreService.shared.refreshSegment()
        OnboardingDirector.shared.appLaunched()
        Jokers.burnIfSeasonEnded()
        Museum.shared.accrueCash()
        _ = GameCenterService.shared
        League.shared.ensureWeek()
        SoundEngine.shared.start()
        Haptics.shared.prepare()
        progress = 0.9

        // Returning players already passed the consent screen: refresh UMP silently, start ads.
        if store.state.tutorialDone {
            Task { await ConsentService.shared.refreshOnLaunch() }
        }
        Analytics.refreshUserProperties()
        store.reportDecodeFallbacks()
        CloudProgress.shared.start()
        let loadMs = Int(Date().timeIntervalSince(t0) * 1_000)
        Analytics.log(.appOpenCustom(coldStart: true, loadMs: loadMs))
        progress = 1
        isReady = true
    }

    /// Forward SwiftUI scenePhase changes here.
    func scenePhaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .background:
            AppSession.shared.backgroundedAt = Date()
            OnboardingDirector.shared.sessionDidBackground()
            SaveStore.shared.flushToCloud()
            Task { await NotificationsService.shared.reschedule() }
        case .active:
            guard isReady else { return }
            Economy.shared.refreshLives()
            DailySystems.shared.rolloverIfNeeded()
            LiveEvents.shared.refresh()
            Passes.shared.registerLogin()
            StoreService.shared.appBecameActive()
            if let bg = AppSession.shared.backgroundedAt, Date().timeIntervalSince(bg) > 30 {
                // A return after more than 30 s counts as a new session.
                AppSession.shared.startedAt = Date()
                AppSession.shared.autoOfferShown = false
                AppSession.shared.winsThisSession = 0
                PopupQueue.shared.newSession()
                StoreService.shared.refreshSegment()
                SaveStore.shared.update { s in
                    s.sessionCount += 1
                    s.lastSessionStart = Date()
                }
                Analytics.log(.appOpenCustom(coldStart: false, loadMs: 0))
                Task { await RemoteConfigService.shared.fetch(timeout: 5) }
            }
            OnboardingDirector.shared.sessionDidBecomeActive()
            Museum.shared.accrueCash()
            AppSession.shared.backgroundedAt = nil
        default:
            break
        }
    }

    /// Settings toggles: persists, logs settings_changed and applies side effects.
    func setSetting(_ name: String, _ value: Bool) {
        SaveStore.shared.update { s in
            switch name {
            case "sound": s.settings.soundOn = value
            case "music": s.settings.musicOn = value
            case "vibration": s.settings.vibrationOn = value
            case "notifications": s.settings.notificationsOn = value
            case "color_blind": s.settings.colorBlindMode = value
            case "less_effects": s.settings.lessEffects = value
            default: break
            }
        }
        Analytics.log(.settingsChanged(setting: name, value: value ? "on" : "off"))
        switch name {
        case "sound": SoundEngine.shared.soundSettingChanged()
        case "music": SoundEngine.shared.updateMusic()
        case "less_effects": Perf.shared.lessEffects = value
        case "notifications":
            Analytics.setUserProperty(.notifications, value ? "on" : "off")
            if value {
                Task { await NotificationsService.shared.reschedule() }
            } else {
                NotificationsService.shared.cancelAll()
            }
        default: break
        }
    }

    /// Language: "system" or an `AppLanguage` code (unknown codes are stored as "system").
    func setLanguage(_ code: String) {
        let stored = AppLanguage(rawValue: code)?.rawValue ?? AppLanguage.system.rawValue
        CoreLocale.languageOverride = stored   // first: views re-rendered by the save read it
        SaveStore.shared.update { $0.settings.language = stored }
        Analytics.log(.settingsChanged(setting: "language", value: stored))
    }

    /// Player display name (profile, race).
    func setPlayerName(_ name: String) {
        let trimmed = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(16))
        SaveStore.shared.update { $0.settings.playerName = trimmed }
        Analytics.log(.settingsChanged(setting: "player_name", value: trimmed.isEmpty ? "empty" : "set"))
    }

    /// "Delete data": wipes the save (purchases can be restored).
    func deleteAllData() {
        SaveStore.shared.resetAll()
        Economy.shared.bootstrapIfNeeded()
        Album.shared.ensureSeason()
        DailySystems.shared.rolloverIfNeeded()
        Analytics.log(.settingsChanged(setting: "delete_data", value: "done"))
    }
}
