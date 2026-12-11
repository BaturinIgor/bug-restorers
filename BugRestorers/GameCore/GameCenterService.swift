//
//  GameCenterService.swift
//  GameCore
//
//  Game Center sign-in, 3 leaderboards and 20 achievements. Achievements are
//  evaluated from PlayerState after relevant signals and reported once.
//  Create the same ids in App Store Connect (prefix = ProductID.prefix).
//

import Foundation
import GameKit
import Combine
import UIKit

enum Leaderboard: String, CaseIterable {
    case totalStars = "lb.total_stars"
    case levelsCompleted = "lb.levels_completed"
    case dailyPuzzleBest = "lb.daily_puzzle"
    /// RECURRING weekly leaderboard in App Store Connect (starts Monday 00:00 UTC, 1 week): stars won this week.
    case weeklyStars = "lb.weekly_stars"

    var gcId: String { ProductID.prefix + rawValue }
}

enum Achievement: String, CaseIterable {
    case firstWin = "first_win"
    case levels10 = "levels_10"
    case levels50 = "levels_50"
    case levels100 = "levels_100"
    case levels200 = "levels_200"
    case firstSet = "first_set"
    case albumComplete = "album_complete"
    case login7Days = "login_7_days"
    case ads25Day = "ads_25_day"
    case firstPainting = "first_painting"
    case paintings10 = "paintings_10"
    case paintings25 = "paintings_25"
    case paintings50 = "paintings_50"
    case stars3x10 = "stars3_10"
    case stars3x50 = "stars3_50"
    case raceWinFirst = "race_win_first"
    case raceWin10 = "race_win_10"
    case starChestFirst = "star_chest_first"
    case uniqueCards50 = "unique_cards_50"
    case dailyPuzzle7 = "daily_puzzle_7"

    var gcId: String { ProductID.prefix + "ach." + rawValue }

    /// Localisation key of the title ("ach.<id>"); the description is "ach.<id>.desc".
    var titleKey: String { "ach." + rawValue }

    /// Target value shown in the in-game achievements screen.
    var target: Int {
        switch self {
        case .firstWin, .firstSet, .albumComplete, .firstPainting, .raceWinFirst, .starChestFirst: return 1
        case .levels10, .paintings10, .stars3x10, .raceWin10: return 10
        case .levels50, .paintings50, .stars3x50, .uniqueCards50: return 50
        case .levels100: return 100
        case .levels200: return 200
        case .login7Days, .dailyPuzzle7: return 7
        // ads_daily_cap is 15 videos a day: 25 could never be reached. The id stays "ads_25_day"
        // (App Store Connect / Game Center id); only the target changed.
        case .ads25Day: return 10
        case .paintings25: return 25
        }
    }

    /// Difficulty tier of the gem reward, as a multiple of RC `gems_achievement` (5):
    /// easy x1 = 5, medium x3 = 15, hard x8 = 40, very hard x20 = 100 gems.
    var gemMultiplier: Int {
        switch self {
        case .firstWin, .levels10, .firstSet, .firstPainting, .starChestFirst:
            return 1    // easy
        case .levels50, .login7Days, .ads25Day, .paintings10, .stars3x10, .raceWinFirst, .dailyPuzzle7:
            return 3    // medium
        case .levels100, .paintings25, .stars3x50, .raceWin10, .uniqueCards50:
            return 8    // hard
        case .levels200, .albumComplete, .paintings50:
            return 20   // very hard
        }
    }

    /// SF Symbol for the badge.
    /// Painted medal (UIArt medal_*, cut from prompt 195); SF `symbol` is the fallback.
    var medalArt: String {
        switch self {
        case .firstWin: return "medal_flag"
        case .levels10, .levels50, .levels100, .levels200: return "medal_checkered"
        case .firstSet, .uniqueCards50: return "medal_cards"
        case .albumComplete: return "medal_album"
        case .login7Days: return "medal_calendar"
        case .ads25Day: return "medal_play"
        case .firstPainting, .paintings10, .paintings25, .paintings50: return "medal_frame"
        case .stars3x10, .stars3x50: return "medal_stars"
        case .raceWinFirst, .raceWin10: return "medal_trophy"
        case .starChestFirst: return "medal_chest"
        case .dailyPuzzle7: return "medal_puzzle"
        }
    }

    var symbol: String {
        switch self {
        case .firstWin: return "flag.fill"
        case .levels10, .levels50, .levels100, .levels200: return "flag.checkered"
        case .firstSet, .uniqueCards50: return "rectangle.stack.fill"
        case .albumComplete: return "book.closed.fill"
        case .login7Days: return "calendar"
        case .ads25Day: return "play.rectangle.fill"
        case .firstPainting, .paintings10, .paintings25, .paintings50: return "photo.artframe"
        case .stars3x10, .stars3x50: return "star.fill"
        case .raceWinFirst, .raceWin10: return "trophy.fill"
        case .starChestFirst: return "shippingbox.fill"
        case .dailyPuzzle7: return "puzzlepiece.fill"
        }
    }
}

@MainActor
final class GameCenterService: ObservableObject {
    static let shared = GameCenterService()

    @Published private(set) var isAuthenticated: Bool = false

    private let store: SaveStore
    private var cancellables = Set<AnyCancellable>()
    private var maxAdsToday: Int = 0

    init(store: SaveStore? = nil) {
        self.store = store ?? SaveStore.shared
        CoreBus.signals
            .sink { [weak self] signal in self?.handle(signal) }
            .store(in: &cancellables)
    }

    /// Signs in to Game Center (presents the system sheet if needed). Call once after the splash.
    func authenticate() {
        GKLocalPlayer.local.authenticateHandler = { [weak self] viewController, error in
            Task { @MainActor in
                guard let self else { return }
                if let viewController, let top = CoreUI.topViewController() {
                    top.present(viewController, animated: true)
                    return
                }
                if let error {
                    print("[GameCenter] auth error: \(error.localizedDescription)")
                }
                self.isAuthenticated = GKLocalPlayer.local.isAuthenticated
                if self.isAuthenticated {
                    self.submitAllScores()
                    self.evaluateAchievements()
                    self.reportUnlocked()
                    Task { @MainActor in
                        await Leaderboards.shared.checkWeeklyReward()
                        if Leaderboards.shared.grantedWeekly != nil { AppRouter.shared.showToast(L("lb.weekly_won")) }
                    }
                }
            }
        }
    }

    /// Opens the Game Center leaderboards UI. Logs gc_leaderboard_open.
    func showLeaderboards() {
        Analytics.log(.gcLeaderboardOpen)
        guard isAuthenticated else { authenticate(); return }
        GKAccessPoint.shared.trigger(state: .leaderboards) {}
    }

    func showAchievements() {
        guard isAuthenticated else { authenticate(); return }
        GKAccessPoint.shared.trigger(state: .achievements) {}
    }

    /// Submits a score to a leaderboard.
    func submit(_ score: Int, to board: Leaderboard) {
        guard isAuthenticated else { return }
        GKLeaderboard.submitScore(score, context: 0, player: GKLocalPlayer.local,
                                  leaderboardIDs: [board.gcId]) { error in
            if let error { print("[GameCenter] submit error: \(error.localizedDescription)") }
        }
    }

    /// Daily puzzle result: fewer moves is better, so the leaderboard should be "low to high".
    func submitDailyPuzzle(moves: Int) { submit(moves, to: .dailyPuzzleBest) }

    func submitAllScores() {
        submit(store.state.totalStars, to: .totalStars)
        submit(store.state.levelsCompletedTotal, to: .levelsCompleted)
        submit(weeklyStars, to: .weeklyStars)
    }

    // MARK: Weekly stars (recurring leaderboard)

    /// Stars won this ISO week (resets on Monday, like the recurring leaderboard).
    var weeklyStars: Int {
        store.state.fun.lbWeekKey == DayKey.weekKey(for: Date()) ? store.state.fun.lbWeekStars : 0
    }

    private func addWeeklyStars(_ n: Int) {
        let wk = DayKey.weekKey(for: Date())
        store.update { s in
            if s.fun.lbWeekKey != wk { s.fun.lbWeekKey = wk; s.fun.lbWeekStars = 0 }
            s.fun.lbWeekStars += max(0, n)
        }
    }

    /// Unlocks an achievement once (logs achievement_unlocked).
    func unlock(_ a: Achievement) {
        guard !store.state.achievementsUnlocked.contains(a.rawValue) else { return }
        store.update { $0.achievementsUnlocked.append(a.rawValue) }
        Analytics.log(.achievementUnlocked(achievementId: a.rawValue))
        // Gems per achievement: RC `gems_achievement` x the difficulty tier (5 / 15 / 40 / 100).
        let gems = rewardGems(a)
        if gems > 0, store === Economy.shared.store { Economy.shared.earn(.gems, gems, source: .achievement) }
        report(a)
    }

    /// Gems granted when `a` unlocks (show this in the achievements list).
    func rewardGems(_ a: Achievement) -> Int {
        max(0, RemoteConfigService.shared.int(.gemsAchievement)) * a.gemMultiplier
    }

    /// Checks every achievement condition against the save.
    func evaluateAchievements() {
        // Sets complete by their cards count even if they were never recorded (round 12: "First set 0/1").
        if store === SaveStore.shared { Album.shared.reconcileCompletedSets() }
        let s = store.state
        let wins = s.levelsCompletedTotal
        if wins >= 1 { unlock(.firstWin) }
        let passed = s.maxLevel - 1
        if passed >= 10 { unlock(.levels10) }
        if passed >= 50 { unlock(.levels50) }
        if passed >= 100 { unlock(.levels100) }
        if passed >= 200 { unlock(.levels200) }
        if !s.album.completedSets.isEmpty { unlock(.firstSet) }
        if s.album.albumCompleted { unlock(.albumComplete) }
        if s.daily.bestLoginStreak >= 7 { unlock(.login7Days) }
        let adsTarget = Achievement.ads25Day.target
        if maxAdsToday >= adsTarget || s.daily.adsWatchedToday >= adsTarget { unlock(.ads25Day) }
        let paintings = s.completedPaintings.count
        if paintings >= 1 { unlock(.firstPainting) }
        if paintings >= 10 { unlock(.paintings10) }
        if paintings >= 25 { unlock(.paintings25) }
        if paintings >= 50 { unlock(.paintings50) }
        let threeStars = s.levelStars.values.filter { $0 >= 3 }.count
        if threeStars >= 10 { unlock(.stars3x10) }
        if threeStars >= 50 { unlock(.stars3x50) }
        if s.racesWon >= 1 { unlock(.raceWinFirst) }
        if s.racesWon >= 10 { unlock(.raceWin10) }
        if s.album.starChestsOpened >= 1 { unlock(.starChestFirst) }
        if s.album.cards.values.filter({ $0 > 0 }).count >= 50 { unlock(.uniqueCards50) }
        if DailySystems.shared.dailyPuzzleStreak >= 7 { unlock(.dailyPuzzle7) }
    }

    /// Current progress towards an achievement (clamped to its target).
    func progress(_ a: Achievement) -> Int {
        if store.state.achievementsUnlocked.contains(a.rawValue) { return a.target }
        let s = store.state
        let passed = max(0, s.maxLevel - 1)
        let v: Int
        switch a {
        case .firstWin: v = s.levelsCompletedTotal
        case .levels10, .levels50, .levels100, .levels200: v = passed
        case .firstSet: v = s.album.completedSets.count
        case .albumComplete: v = s.album.albumCompleted ? 1 : 0
        case .login7Days: v = s.daily.bestLoginStreak
        case .ads25Day: v = max(maxAdsToday, s.daily.adsWatchedToday)
        case .firstPainting, .paintings10, .paintings25, .paintings50: v = s.completedPaintings.count
        case .stars3x10, .stars3x50: v = s.levelStars.values.filter { $0 >= 3 }.count
        case .raceWinFirst, .raceWin10: v = s.racesWon
        case .starChestFirst: v = s.album.starChestsOpened
        case .uniqueCards50: v = s.album.cards.values.filter { $0 > 0 }.count
        case .dailyPuzzle7: v = DailySystems.shared.dailyPuzzleStreak
        }
        return min(a.target, max(0, v))
    }

    func isUnlocked(_ a: Achievement) -> Bool { store.state.achievementsUnlocked.contains(a.rawValue) }

    // MARK: Private

    /// Re-reports everything unlocked while signed out (Game Center ignores duplicates).
    private func reportUnlocked() {
        let list = store.state.achievementsUnlocked.compactMap { Achievement(rawValue: $0) }.map { a -> GKAchievement in
            let ach = GKAchievement(identifier: a.gcId)
            ach.percentComplete = 100
            ach.showsCompletionBanner = false
            return ach
        }
        guard !list.isEmpty else { return }
        GKAchievement.report(list) { error in
            if let error { print("[GameCenter] achievement error: \(error.localizedDescription)") }
        }
    }

    private func report(_ a: Achievement) {
        guard isAuthenticated else { return }   // re-reported by evaluate on next sign-in
        let ach = GKAchievement(identifier: a.gcId)
        ach.percentComplete = 100
        ach.showsCompletionBanner = true
        GKAchievement.report([ach]) { error in
            if let error { print("[GameCenter] achievement error: \(error.localizedDescription)") }
        }
    }

    private func handle(_ signal: CoreSignal) {
        switch signal {
        case .levelWon:
            // only stars above the level's previous best (no replay farming of the weekly prize)
            if store === Economy.shared.store { addWeeklyStars(Economy.shared.lastWinStarGain) }
            submitAllScores()
            evaluateAchievements()
        case .rewardedWatched(let count):
            maxAdsToday = max(maxAdsToday, count)
            evaluateAchievements()
        case .cardsChanged, .purchaseCompleted, .dailyPuzzleDone:
            evaluateAchievements()
        default:
            break
        }
    }
}
