//
//  DailySystems.swift
//  GameCore
//
//  Daily reward (7-day cycle), 3 daily tasks from a pool + the bonus video task (DailyTaskPool.swift),
//  ad-ladder counters and the daily puzzle result. Everything resets at local midnight (`rolloverIfNeeded`).
//

import Foundation
import Combine

/// Clock-tamper guard for daily resets (QA: moving the device date back / forward re-granted daily rewards,
/// wheel spins and museum caps). Keeps a persisted high-water mark of the latest device time seen
/// (`PlayerState.clockHighWater`). A daily reset is allowed only when the new day key is strictly later
/// than the last one AND the clock is not behind the high-water mark by more than `tolerance`.
/// Going back never re-grants; going forward is locked out until real time catches up.
enum ClockGuard {
    /// Allowed backward drift (NTP corrections, manual fixes). Time-zone travel does not move `Date()`.
    static let tolerance: TimeInterval = 3 * 3_600

    /// False when `now` is earlier than the high-water mark minus `tolerance` (clock moved back).
    static func isTrusted(_ now: Date, state: PlayerState) -> Bool {
        guard let hw = state.clockHighWater else { return true }
        return now >= hw.addingTimeInterval(-tolerance)
    }

    /// Whether a once-a-day reset from `lastKey` ("yyyy-MM-dd", nil / "" = never) to `newKey` is allowed.
    static func allowsRollover(from lastKey: String?, to newKey: String, now: Date, state: PlayerState) -> Bool {
        guard isTrusted(now, state: state) else { return false }
        guard let last = lastKey, !last.isEmpty else { return true }
        // "yyyy-MM-dd" keys sort chronologically as strings.
        return newKey > last
    }

    /// The day key to use for once-a-day state: the calendar key of `now`, but never earlier than `lastKey`
    /// and never advanced while the clock is behind the high-water mark.
    static func effectiveKey(calendarKey: String, lastKey: String?, now: Date, state: PlayerState) -> String {
        guard let last = lastKey, !last.isEmpty else { return calendarKey }
        return allowsRollover(from: last, to: calendarKey, now: now, state: state) ? calendarKey : last
    }

    /// Start of a new life regeneration: `now`, or the high-water mark when the clock is behind it by ANY amount.
    /// Deliberately ignores `tolerance` (kept for daily keys only): a full lives refill (5 x 30 min = 2.5 h) fits
    /// inside the 3 h tolerance, so "clock forward -> lives full -> clock back -> spend -> forward again" refilled
    /// twice. Time before the high-water mark was already counted once and never regenerates lives again.
    static func regenStart(now: Date, state: PlayerState) -> Date {
        guard let hw = state.clockHighWater, hw > now else { return now }
        return hw
    }

    /// Raises the persisted high-water mark to `now` (throttled to one save a minute).
    @MainActor
    static func note(_ now: Date, store: SaveStore) {
        if let hw = store.state.clockHighWater, now <= hw.addingTimeInterval(60) { return }
        store.update { s in
            if let hw = s.clockHighWater, hw >= now { return }
            s.clockHighWater = now
        }
    }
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
    /// What the player can do today (tests); nil = read from the game (`taskContext`).
    var taskContextOverride: DailyTaskContext? = nil
    /// A rewarded video can be shown now (the bonus task hides without one). Tests may replace it.
    var rewardedAvailable: @MainActor () -> Bool = { true }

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
        if store == nil {
            rewardedAvailable = { AdsService.shared.canOfferRewarded }
        }
        self.store.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        CoreBus.signals
            .sink { [weak self] signal in self?.handle(signal) }
            .store(in: &cancellables)
        DailyTaskHook.events
            .sink { [weak self] e in self?.track(e.kind, e.amount) }
            .store(in: &cancellables)
    }

    // MARK: Day rollover

    /// The day the daily counters belong to. Normally the calendar day of `now`; when the device clock was moved
    /// back (`ClockGuard`) it stays on the last rolled day, so rewards already claimed stay claimed.
    var todayKey: String {
        ClockGuard.effectiveKey(calendarKey: DayKey.key(for: now), lastKey: store.state.daily.dayKey,
                                now: now, state: store.state)
    }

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
        let current = now
        let today = DayKey.key(for: current)
        // Clock-tamper guard: only a strictly later day with a trusted clock rolls over.
        guard ClockGuard.allowsRollover(from: store.state.daily.dayKey, to: today, now: current, state: store.state) else {
            ClockGuard.note(current, store: store)
            return
        }
        ClockGuard.note(current, store: store)
        let yesterday = DayKey.key(for: Calendar.current.date(byAdding: .day, value: -1, to: now) ?? now.addingTimeInterval(-86_400))
        // Built before the reset: the pick looks at the game (what is doable today) and at the last day's kinds.
        let newTasks = makeTasks(for: today)
        store.update { s in
            s.daily.dayKey = today
            s.daily.adsWatchedToday = 0
            s.daily.ladderClaimedSteps = []
            s.daily.tasks = newTasks
            s.daily.adGoalClaimed = false
            s.daily.doubleToday = 0
            s.daily.lifeAdsToday = 0
            s.daily.interstitialsToday = 0
            s.daily.tasksBonusClaimed = false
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
        // Strictly later day only: a claim made on a future (moved-forward) date blocks until that date passes.
        guard let last = store.state.daily.lastRewardClaimDayKey, !last.isEmpty else { return true }
        return todayKey > last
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
        var reward = cycle[day % cycle.count]
        let today = todayKey
        store.update { s in
            s.daily.rewardStreak = continued ? s.daily.rewardStreak + 1 : 1
            s.daily.rewardCycleDay = (day + 1) % 7
            s.daily.lastRewardClaimDayKey = today
        }
        let streak = store.state.daily.rewardStreak
        // Streak milestones (day 14 / 28 / 42 / 56 ... of claims in a row): added to the returned bundle so the claim UI
        // shows them; `lastStreakMilestone` lets the UI toast "daily_reward.streak_milestone" (%lld = days).
        if let bonus = DailySystems.streakMilestone(forDay: streak) {
            reward = reward + bonus
            lastStreakMilestone = (day: streak, reward: bonus)
        } else {
            lastStreakMilestone = nil
        }
        economy.grant(reward, source: .daily)
        Analytics.log(.dailyRewardClaim(day: day + 1, streak: streak))
        return reward
    }

    /// Daily reward streak milestones of the first 28-day block: claim streak day -> bonus on top of the cycle
    /// reward. The block repeats (day 42 = day 14, day 56 = day 28, ...): use `streakMilestone(forDay:)`.
    static let streakMilestones: [Int: RewardBundle] = [
        14: RewardBundle.gems(20) + .pack(.rare),
        28: RewardBundle.gems(50) + .pack(.gold)
    ]
    /// Length of the repeating milestone block.
    static let streakMilestonePeriod = 28

    /// Milestone bonus of a claim streak day (14, 28, 42, 56, ...), nil on other days.
    static func streakMilestone(forDay day: Int) -> RewardBundle? {
        guard day > 0 else { return nil }
        let inBlock = (day - 1) % streakMilestonePeriod + 1
        return streakMilestones[inBlock]
    }

    // MARK: Streak freeze

    /// Gem price of keeping the claim streak after missing exactly one day.
    static let streakFreezeGems = 20

    /// The last claim was the day before yesterday (exactly one day missed), the streak is worth keeping
    /// and the player has `streakFreezeGems` gems. UI: offer it in DailyRewardView before the claim.
    var canFreezeStreak: Bool {
        guard canClaimDailyReward, store.state.daily.rewardStreak > 0,
              let last = store.state.daily.lastRewardClaimDayKey else { return false }
        let cal = Calendar.current
        let dayBefore = DayKey.key(for: cal.date(byAdding: .day, value: -2, to: now) ?? now.addingTimeInterval(-2 * 86_400))
        return last == dayBefore && economy.gems >= DailySystems.streakFreezeGems
    }

    /// Pays `streakFreezeGems` and bridges the missed day: the next claim continues the streak and the cycle.
    /// Returns false (and changes nothing) when `canFreezeStreak` is false.
    @discardableResult
    func freezeStreak() -> Bool {
        guard canFreezeStreak, economy.spend(.gems, DailySystems.streakFreezeGems, item: "streak_freeze") else { return false }
        let yesterday = DayKey.key(for: Calendar.current.date(byAdding: .day, value: -1, to: now) ?? now.addingTimeInterval(-86_400))
        store.update { s in s.daily.lastRewardClaimDayKey = yesterday }
        return true
    }

    /// The milestone granted by the last `claimDailyReward()` (nil if none), for a toast.
    private(set) var lastStreakMilestone: (day: Int, reward: RewardBundle)? = nil

    // MARK: Daily tasks

    /// Every task of today as saved: the chest tasks and the bonus video task.
    private var storedTasks: [DailyTaskProgress] {
        store.state.daily.dayKey == todayKey ? store.state.daily.tasks : makeTasks(for: todayKey)
    }

    /// The day's chest tasks (three from the pool). The bonus video task is `bonusTask`.
    var tasks: [DailyTaskProgress] { storedTasks.filter { !$0.isBonus } }

    /// The bonus "watch a video" task: gives its own reward, never needed for the chest. Nil for VIP and
    /// "no ads" players and while no video is available (unless already earned today).
    var bonusTask: DailyTaskProgress? {
        guard let t = storedTasks.first(where: { $0.isBonus }) else { return nil }
        let visible = DailyTaskPool.bonusVisible(t, isVIP: economy.isVIP, noAds: store.state.purchases.noAds,
                                                 adAvailable: rewardedAvailable())
        return visible ? t : nil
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

    /// Finished tasks waiting for a claim (the bonus task included: its reward is real).
    var unclaimedDoneTasks: Int {
        tasks.filter { $0.isDone && !$0.claimed }.count + ((bonusTask.map { $0.isDone && !$0.claimed } ?? false) ? 1 : 0)
    }

    // MARK: All-tasks bonus chest

    /// Bonus chest for claiming every chest task of the day (the bonus video task does not count): RC `daily_tasks_reward.all_done_gems` (15; was 5, F2P review r11) gems and
    /// `all_done_packs` (0) common packs.
    static var tasksBonusReward: RewardBundle {
        let cfg = RemoteConfigService.shared.object(.dailyTasksReward)
        var r = RewardBundle.gems(max(0, cfg.int("all_done_gems", 15)))
        let packs = max(0, cfg.int("all_done_packs", 0))
        if packs > 0 { r = r + .pack(.common, packs) }
        return r
    }

    /// Tasks of today already claimed (the chest fills with each claim).
    var claimedTasksCount: Int { tasks.filter { $0.claimed }.count }

    var tasksBonusClaimed: Bool {
        store.state.daily.dayKey == todayKey && store.state.daily.tasksBonusClaimed
    }

    var canClaimTasksBonus: Bool {
        let t = tasks
        return !t.isEmpty && t.allSatisfy { $0.claimed } && !tasksBonusClaimed
    }

    /// Opens the all-tasks chest once a day. Nil until every task is claimed, or when already opened.
    func claimTasksBonus() -> RewardBundle? {
        rolloverIfNeeded()
        guard canClaimTasksBonus else { return nil }
        let reward = DailySystems.tasksBonusReward
        store.update { $0.daily.tasksBonusClaimed = true }
        economy.grant(reward, source: .daily)
        return reward
    }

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

    /// RC `daily_tasks_pool` (DailyTaskPool.swift).
    var poolConfig: DailyTaskPoolConfig { DailyTaskPoolConfig(rc.object(.dailyTasksPool)) }

    /// What the player can do today. The live game is asked only for the app's own save; other stores (tests)
    /// get the level-based context unless `taskContextOverride` is set.
    var taskContext: DailyTaskContext {
        if let o = taskContextOverride { return o }
        let s = store.state
        var ctx = DailyTaskContext(maxLevel: s.maxLevel)
        // The Net is never used on purpose (it fires by itself after a fail), so it is not "in stock" for a task.
        ctx.boostersInStock = BoosterID.allCases.filter { $0 != .net && economy.isBoosterUnlocked($0) }
            .reduce(0) { $0 + max(0, s.boosters[$1.rawValue] ?? 0) }
        guard store === SaveStore.shared else { return ctx }
        let gate = FeatureGate.shared
        let museum = Museum.shared
        // A museum task within reach: the stars are there, or a few wins away (10 stars = 4-5 levels).
        if gate.isRevealed(.museum), let t = museum.currentTask {
            ctx.museumOpen = t.isIntro || museum.stars + 10 >= t.stars
        }
        ctx.wheelOpen = LuckyWheel.shared.freeSpinAvailable
        ctx.dailyPuzzleOpen = gate.isRevealed(.dailyPuzzle) && s.daily.dailyPuzzles[DayKey.key(for: now)] == nil
        ctx.greenhouseOpen = Greenhouse.shared.isUnlocked
        let cycle = rewardCycle
        let gift = canClaimDailyReward && !cycle.isEmpty ? cycle[rewardCycleDay % cycle.count] : RewardBundle()
        ctx.packAvailable = gate.isRevealed(.collections)
            && (economy.totalPendingPacks > 0 || gift.packs.values.reduce(0, +) > 0)
        // A mini-game that still runs at the end of the day, with moves left to make.
        let dayEnd = nextResetDate
        let events = LiveEvents.shared
        let miniGames: [LiveEventType] = [.dig, .board, .merge]
        ctx.eventPlayable = gate.isRevealed(.events) && events.activeEvents.contains { e in
            guard let kind = e.kind, miniGames.contains(kind), e.end >= dayEnd else { return false }
            return !events.progress(for: e).completed
        }
        return ctx
    }

    /// The tasks of `dayKey`: `count` kinds from the pool (deterministic by the day and the player id) and the
    /// bonus video task. Reward of every task: RC `daily_tasks_reward` (6 keys + 30 coins).
    /// `daily_tasks_pool.enabled = false`: the fixed pair of 1.1 (5 wins, 3 boosters) + the bonus video.
    func makeTasks(for dayKey: String) -> [DailyTaskProgress] {
        let cfg = rc.object(.dailyTasksReward)
        let tokens = max(0, cfg.int("tokens_per_task", 4))
        let coins = max(0, cfg.int("coins_per_task", 30))
        let pool = poolConfig
        func task(_ kind: DailyTaskKind, _ target: Int) -> DailyTaskProgress {
            DailyTaskProgress(id: kind.rawValue, kind: kind.rawValue, target: max(1, target),
                              rewardTokens: tokens, rewardCoins: coins)
        }
        var out: [DailyTaskProgress]
        if pool.enabled {
            // The last played day's kinds (the save still holds them before the reset) come back last.
            let previous = store.state.daily.dayKey == dayKey ? [] : store.state.daily.tasks.map(\.kind)
            out = DailyTaskPool.pick(config: pool, context: taskContext, dayKey: dayKey,
                                     playerId: store.state.playerId, previous: previous)
                .map { task($0.kind, $0.target) }
        } else {
            out = [task(.winLevels, 5), task(.useBoosters, 3)]
        }
        if pool.bonusVideoTarget > 0 { out.append(task(.watchAd, pool.bonusVideoTarget)) }
        return out
    }

    private func handle(_ signal: CoreSignal) {
        switch signal {
        case .levelWon(let level, let stars, let hardness):
            // Counted wins only (a replay without a star gain sends `.levelReplayed`).
            track(.winLevels, 1)
            track(.earnStars, max(1, min(3, stars)))
            if stars >= 3 { track(.threeStars, 1) }
            if hardness >= 1 || economy.isBossLevel(level) { track(.hardLevel, 1) }
            // Economy raised the streak before the signal: > 0 means this win was a first attempt.
            if store.state.firstTryStreak > 0 { track(.firstTry, 1) }
        case .boosterUsed: track(.useBoosters, 1)
        case .museumTaskDone: track(.museumTask, 1)
        case .dailyPuzzleDone: track(.dailyPuzzle, 1)
        default: break
        }
    }

    private func track(_ kind: DailyTaskKind, _ amount: Int) {
        guard amount > 0 else { return }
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
