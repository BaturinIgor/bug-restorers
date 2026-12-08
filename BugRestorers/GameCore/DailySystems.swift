//
//  DailySystems.swift
//  GameCore
//
//  Daily reward (7-day cycle), 3 daily tasks, ad-ladder counters and the daily
//  puzzle result. Everything resets at local midnight (`rolloverIfNeeded`).
//

import Foundation
import Combine

enum DailyTaskKind: String, CaseIterable {
    case winLevels = "win_levels"
    case useBoosters = "use_boosters"
    case watchAd = "watch_ad"
}

/// One step of the ad ladder (Remote Config `ad_ladder`).
struct AdLadderStep: Codable, Equatable, Identifiable {
    var step: Int
    var reward: RewardBundle
    var id: Int { step }
}

@MainActor
final class DailySystems: ObservableObject {
    static let shared = DailySystems()

    let store: SaveStore
    let rc: RemoteConfigService
    private let economyRef: Economy?
    var economy: Economy { economyRef ?? Economy.shared }
    private var cancellables = Set<AnyCancellable>()
    private var autoShownDayKey: String? = nil
    private var midnightTimer: Timer?
    /// Fixed "now" for tests.
    var nowOverride: Date? = nil
    var now: Date { nowOverride ?? Date() }

    /// The v1 7-day reward cycle (day 7 = rare pack).
    @available(*, deprecated, message: "Use the instance property rewardCycle (RC daily_reward_cycle, docs/09 9.1)")
    static let rewardCycle: [RewardBundle] = [
        .coins(100),
        .booster(.ladybug, 1),
        .coins(200),
        .pack(.common),
        RewardBundle.booster(.magnifier, 1) + .booster(.undo, 1),
        .coins(300),
        .pack(.rare)
    ]

    init(store: SaveStore? = nil, rc: RemoteConfigService? = nil, economy: Economy? = nil) {
        self.store = store ?? SaveStore.shared
        self.rc = rc ?? RemoteConfigService.shared
        self.economyRef = economy
        self.store.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        CoreBus.signals
            .sink { [weak self] signal in self?.handle(signal) }
            .store(in: &cancellables)
    }

    // MARK: Day rollover

    var todayKey: String { DayKey.key(for: now) }

    /// When the daily counters reset (next local midnight), for timers.
    var nextResetDate: Date { DayKey.nextMidnight(after: now) }

    /// Starts a timer that performs the rollover right after local midnight. Call at launch.
    func start() {
        rolloverIfNeeded()
        midnightTimer?.invalidate()
        let fire = nextResetDate.addingTimeInterval(1)
        let t = Timer(fire: fire, interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.start() }
        }
        RunLoop.main.add(t, forMode: .common)
        midnightTimer = t
    }

    /// Resets daily counters when the local day changed; updates the login streak.
    /// Called at launch, on foreground, at midnight and before every daily action.
    /// Getters never mutate state; they treat a stale day as already reset.
    func rolloverIfNeeded() {
        let today = todayKey
        guard store.state.daily.dayKey != today else { return }
        let yesterday = DayKey.key(for: Calendar.current.date(byAdding: .day, value: -1, to: now) ?? now.addingTimeInterval(-86_400))
        store.update { s in
            s.daily.dayKey = today
            s.daily.adsWatchedToday = 0
            s.daily.ladderClaimedSteps = []
            s.daily.tasks = DailySystems.makeTasks()
            s.daily.adGoalClaimed = false
            s.daily.doubleToday = 0
            s.daily.lifeAdsToday = 0
            s.daily.interstitialsToday = 0
            if s.daily.lastLoginDayKey == yesterday {
                s.daily.loginStreak += 1
            } else if s.daily.lastLoginDayKey != today {
                s.daily.loginStreak = 1
            }
            s.daily.bestLoginStreak = max(s.daily.bestLoginStreak, s.daily.loginStreak)
            s.daily.lastLoginDayKey = today
            // Keep 14 days of ad history.
            if s.daily.adsHistory.count > 14 {
                let keep = Set(s.daily.adsHistory.keys.sorted().suffix(14))
                s.daily.adsHistory = s.daily.adsHistory.filter { keep.contains($0.key) }
            }
            if s.daily.dailyPuzzles.count > 30 {
                let keep = Set(s.daily.dailyPuzzles.keys.sorted().suffix(30))
                s.daily.dailyPuzzles = s.daily.dailyPuzzles.filter { keep.contains($0.key) }
            }
        }
        Analytics.refreshUserProperties()
    }

    var loginStreak: Int { store.state.daily.loginStreak }

    // MARK: Daily reward

    /// Index 0...6 of the reward the player will get next.
    var rewardCycleDay: Int { max(0, min(6, effectiveCycleDay())) }

    /// Whether today's reward is still unclaimed.
    var canClaimDailyReward: Bool {
        store.state.daily.lastRewardClaimDayKey != todayKey
    }

    /// True once per day while unclaimed (home screen auto-popup). Marks it shown.
    func shouldAutoShowDailyReward() -> Bool {
        guard canClaimDailyReward, autoShownDayKey != todayKey else { return false }
        autoShownDayKey = todayKey
        return true
    }

    /// Claims today's reward. Logs daily_reward_claim. Nil if already claimed today.
    func claimDailyReward() -> RewardBundle? {
        rolloverIfNeeded()
        guard canClaimDailyReward else { return nil }
        let day = rewardCycleDay
        let continued = isStreakContinued()
        let cycle = rewardCycle
        let reward = cycle[day % cycle.count]
        let today = todayKey
        store.update { s in
            s.daily.rewardStreak = continued ? s.daily.rewardStreak + 1 : 1
            s.daily.rewardCycleDay = (day + 1) % 7
            s.daily.lastRewardClaimDayKey = today
        }
        economy.grant(reward, source: .daily)
        Analytics.log(.dailyRewardClaim(day: day + 1, streak: store.state.daily.rewardStreak))
        return reward
    }

    // MARK: Daily tasks

    var tasks: [DailyTaskProgress] {
        store.state.daily.dayKey == todayKey ? store.state.daily.tasks : DailySystems.makeTasks()
    }

    /// Claims a finished task (event tokens). Nil if not done or already claimed.
    func claimTask(_ id: String) -> RewardBundle? {
        rolloverIfNeeded()
        guard let t = store.state.daily.tasks.first(where: { $0.id == id }), t.isDone, !t.claimed else { return nil }
        store.update { s in
            if let i = s.daily.tasks.firstIndex(where: { $0.id == id }) { s.daily.tasks[i].claimed = true }
        }
        var reward = RewardBundle.tokens(t.rewardTokens)
        reward.coins = t.rewardCoins
        economy.grant(reward, source: .daily)
        return reward
    }

    var unclaimedDoneTasks: Int { tasks.filter { $0.isDone && !$0.claimed }.count }

    // MARK: Ad ladder

    var adsWatchedToday: Int {
        store.state.daily.dayKey == todayKey ? store.state.daily.adsWatchedToday : 0
    }

    /// Ladder steps from Remote Config, ascending.
    var ladderSteps: [AdLadderStep] {
        (rc.json(.adLadder, as: [AdLadderStep].self) ?? []).sorted { $0.step < $1.step }
    }

    func isLadderStepClaimed(_ step: Int) -> Bool {
        store.state.daily.dayKey == todayKey && store.state.daily.ladderClaimedSteps.contains(step)
    }
    func isLadderStepReached(_ step: Int) -> Bool { adsWatchedToday >= step }
    var claimableLadderSteps: [AdLadderStep] {
        ladderSteps.filter { isLadderStepReached($0.step) && !isLadderStepClaimed($0.step) }
    }
    /// The next step not reached yet (for "N more videos" text).
    var nextLadderStep: AdLadderStep? { ladderSteps.first { !isLadderStepReached($0.step) } }

    /// Counts one earned rewarded video (AdsService calls this). Returns today's count.
    @discardableResult
    func registerRewardedView() -> Int {
        rolloverIfNeeded()
        let today = todayKey
        store.update { s in
            s.daily.adsWatchedToday += 1
            s.daily.adsHistory[today, default: 0] += 1
            // v2: every rewarded video is a seal of the patron piggy bank (docs/09 4.2).
            s.adChestSeals += 1
            s.lastRewardedAt = Date()
        }
        let count = store.state.daily.adsWatchedToday
        track(.watchAd, 1)
        CoreBus.send(.rewardedWatched(countToday: count))
        return count
    }

    /// Claims a reached ladder step. Logs ad_ladder_reward.
    func claimLadderStep(_ step: Int) -> RewardBundle? {
        rolloverIfNeeded()
        guard let s = ladderSteps.first(where: { $0.step == step }),
              isLadderStepReached(step), !isLadderStepClaimed(step) else { return nil }
        store.update { $0.daily.ladderClaimedSteps.append(step) }
        // VIP: ladder rewards x`vip_ad_ladder_multiplier` (cards and the exclusive card are not doubled).
        var reward = s.reward.multiplied(by: economy.adLadderMultiplier)
        // v2: step 3 is the "daily goal" chest (docs/09 4.2): opened right here.
        if reward.chest == "ad_goal" {
            reward.chest = nil
            reward = reward + makeGoalChest()
            store.update { $0.daily.adGoalClaimed = true }
            Analytics.log(.adGoalDone(viewsToday: adsWatchedToday))
        }
        economy.grant(reward, source: .ad)
        Analytics.log(.adLadderReward(step: step, reward: reward.summary))
        return reward
    }

    // MARK: Daily puzzle

    /// Same seed for everyone on the same calendar date (UTC date, yyyymmdd).
    nonisolated static func dailyPuzzleSeed(for date: Date = Date()) -> UInt64 {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC") ?? .current
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return UInt64((c.year ?? 2027) * 10_000 + (c.month ?? 1) * 100 + (c.day ?? 1))
    }

    var todayPuzzleResult: DailyPuzzleResult? { store.state.daily.dailyPuzzles[todayKey] }

    /// Saves the daily puzzle result (best of the day) and logs daily_puzzle_complete.
    func recordDailyPuzzle(moves: Int, par: Int, stars: Int, moveLog: [String]) {
        let key = todayKey
        let result = DailyPuzzleResult(moves: moves, par: par, stars: stars, moveLog: moveLog)
        store.update { s in
            if let old = s.daily.dailyPuzzles[key], old.moves <= moves { return }
            s.daily.dailyPuzzles[key] = result
        }
        Analytics.log(.dailyPuzzleComplete(date: key, moves: moves, par: par, stars: stars))
        CoreBus.send(.dailyPuzzleDone)
    }

    /// Days in a row with a daily puzzle result (for the achievement).
    var dailyPuzzleStreak: Int {
        var n = 0
        var d = now
        while store.state.daily.dailyPuzzles[DayKey.key(for: d)] != nil {
            n += 1
            guard let prev = Calendar.current.date(byAdding: .day, value: -1, to: d) else { break }
            d = prev
        }
        return n
    }

    // MARK: Private

    /// Three tasks; reward RC `daily_tasks_reward` (docs/09 9.1: 4 tokens + 20 coins each).
    static func makeTasks() -> [DailyTaskProgress] {
        let cfg = RemoteConfigService.shared.object(.dailyTasksReward)
        let tokens = max(0, cfg.int("tokens_per_task", 4))
        let coins = max(0, cfg.int("coins_per_task", 20))
        return [
            DailyTaskProgress(id: DailyTaskKind.winLevels.rawValue, kind: DailyTaskKind.winLevels.rawValue, target: 5,
                              rewardTokens: tokens, rewardCoins: coins),
            DailyTaskProgress(id: DailyTaskKind.useBoosters.rawValue, kind: DailyTaskKind.useBoosters.rawValue, target: 3,
                              rewardTokens: tokens, rewardCoins: coins),
            DailyTaskProgress(id: DailyTaskKind.watchAd.rawValue, kind: DailyTaskKind.watchAd.rawValue, target: 1,
                              rewardTokens: tokens, rewardCoins: coins)
        ]
    }

    private func handle(_ signal: CoreSignal) {
        switch signal {
        case .levelWon: track(.winLevels, 1)
        case .boosterUsed: track(.useBoosters, 1)
        default: break
        }
    }

    private func track(_ kind: DailyTaskKind, _ amount: Int) {
        rolloverIfNeeded()
        var completed: [String] = []
        store.update { s in
            for i in s.daily.tasks.indices where s.daily.tasks[i].kind == kind.rawValue {
                let wasDone = s.daily.tasks[i].isDone
                s.daily.tasks[i].progress = min(s.daily.tasks[i].target, s.daily.tasks[i].progress + amount)
                if !wasDone && s.daily.tasks[i].isDone { completed.append(s.daily.tasks[i].id) }
            }
        }
        for id in completed { Analytics.log(.dailyTaskComplete(taskId: id)) }
    }

    private func isStreakContinued() -> Bool {
        guard let last = store.state.daily.lastRewardClaimDayKey else { return false }
        let yesterday = DayKey.key(for: Calendar.current.date(byAdding: .day, value: -1, to: now) ?? now.addingTimeInterval(-86_400))
        return last == yesterday
    }

    /// Missing a day restarts the cycle at day 1.
    private func effectiveCycleDay() -> Int {
        if store.state.daily.lastRewardClaimDayKey == nil { return 0 }
        if store.state.daily.lastRewardClaimDayKey == todayKey {
            // Already claimed today: show the day just claimed.
            return (store.state.daily.rewardCycleDay + 6) % 7
        }
        return isStreakContinued() ? store.state.daily.rewardCycleDay : 0
    }
}
