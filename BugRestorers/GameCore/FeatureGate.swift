//
//  FeatureGate.swift
//  GameCore
//
//  Progressive disclosure (docs/09 7.2, docs/10 2.3): a feature is visible from its RC `ui_reveal_levels`
//  level (max unlocked level). With `onboarding.enabled = false` the docs/09 7.2 table is used (A/B control).
//  Badges (docs/09 7.3) and the one-popup-per-session queue (7.4) live in PopupQueue.swift.
//

import Foundation
import Combine

enum Feature: String, CaseIterable {
    case topBar = "top_bar"
    case museum
    case today
    case collections
    case skins
    case shop
    case adLadder = "ad_ladder"
    case photo
    case events
    case gems
    case pass
    case vip
    case dailyPuzzle = "daily_puzzle"
    case masterpiece
    case goldenHallTeaser = "golden_hall_teaser"
    case museumCash = "museum_cash"
    case levelStartPopup = "level_start_popup"

    /// Key in RC `ui_reveal_levels`.
    var rcKey: String { rawValue }

    /// docs/10 2.3 (default of `ui_reveal_levels`).
    var defaultRevealLevel: Int {
        switch self {
        case .topBar: return 3
        case .museum: return 4
        case .today: return 9
        case .collections, .skins, .shop: return 10
        case .events: return 17
        case .goldenHallTeaser: return 18
        case .museumCash: return 20
        case .adLadder: return 21
        case .photo: return 22
        case .gems: return 25
        case .pass, .levelStartPopup: return 30
        case .vip: return 40
        // Round 14: the puzzle of the day from level 25 (junior tiers, DailyPuzzleTier.swift).
        case .dailyPuzzle: return 25
        case .masterpiece: return 60
        }
    }

    /// docs/09 7.2 (used when `onboarding.enabled` is false).
    var legacyRevealLevel: Int {
        switch self {
        case .topBar: return 3
        case .museum: return 4
        case .today: return 8
        case .collections, .shop: return 10
        case .adLadder: return 12
        case .goldenHallTeaser: return 18
        case .photo, .events, .museumCash: return 20
        case .gems: return 25
        case .pass, .levelStartPopup: return 30
        case .vip, .skins: return 40
        case .dailyPuzzle, .masterpiece: return 60
        }
    }
}

typealias FeatureUnlocks = FeatureGate

@MainActor
final class FeatureGate: ObservableObject {
    static let shared = FeatureGate()

    private let store: SaveStore
    private let rc: RemoteConfigService
    private var cancellables = Set<AnyCancellable>()

    init(store: SaveStore? = nil, rc: RemoteConfigService? = nil) {
        self.store = store ?? SaveStore.shared
        self.rc = rc ?? RemoteConfigService.shared
        self.store.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    private var onboardingEnabled: Bool { rc.object(.onboarding).bool("enabled", true) }

    func revealLevel(_ f: Feature) -> Int {
        guard onboardingEnabled else { return f.legacyRevealLevel }
        let map = rc.object(.uiRevealLevels)
        return max(1, map.int(f.rcKey, f.defaultRevealLevel))
    }

    func isRevealed(_ f: Feature) -> Bool {
        if f == .museum && !rc.bool(.museumEnabled) { return false }
        if f == .photo && !rc.bool(.photoEnabled) { return false }
        return store.state.maxLevel >= revealLevel(f)
    }

    /// Features whose reveal level is exactly `level` (win of level - 1 opened them).
    func revealed(atLevel level: Int) -> [Feature] { Feature.allCases.filter { revealLevel($0) == level } }

    /// Revealed but not announced yet (the UI shows them, then calls `markAnnounced`).
    func newlyRevealed() -> [Feature] {
        let announced = Set(store.state.onboarding.featuresAnnounced)
        return Feature.allCases.filter { isRevealed($0) && !announced.contains($0.rawValue) }
    }

    /// Marks a reveal as shown and logs `feature_unlocked` once per feature.
    func markAnnounced(_ f: Feature) {
        guard !store.state.onboarding.featuresAnnounced.contains(f.rawValue) else { return }
        store.update { $0.onboarding.featuresAnnounced.append(f.rawValue) }
        Analytics.log(.featureUnlocked(feature: f.rawValue, level: store.state.maxLevel,
                                       tSec: Int(Date().timeIntervalSince(store.state.firstInstallDate))))
    }
}
