//
//  PassSaleGuard.swift
//  GameCore
//
//  Review round 14, item 1: the gold track of the season pass was sold at any moment, also with 28 hours
//  left and 0 of 20 steps done, when the buyer could no longer reach the grand prize (refunds, 1-star
//  reviews). `PassReach` is the honest forecast behind the purchase block of PassView:
//
//      reachable = floor((keys collected + days left x keys per day) / keys per step), capped at the goal
//      keys per day = keys of the daily tasks + the player's own average of the last 3 days
//
//  (the same as "steps done + floor(days x keys per day / keys per step)" from the meeting, but the keys
//  already collected toward the current step are counted too). When the forecast is below the last step
//  the gold track is not sold: the screen says when the next pass starts and how many steps this one
//  will get to. Next to "Next step for gems" the screen always shows the gems it takes to buy every
//  remaining step up to the grand prize.
//
//  Kill switch: RC `pass_sale_guard` (default true). Pure maths here, the glue is the LiveEvents
//  extension below; tests: Tests/PassSaleGuardTests.swift.
//

import Foundation

/// Forecast of one season pass for one player at one moment. No clocks, no singletons.
struct PassReach: Equatable {
    struct Input: Equatable {
        /// Steps of the pass (20).
        var totalSteps: Int
        /// Keys per step (6).
        var keysPerStep: Int
        /// Keys collected in this pass so far.
        var keys: Int
        /// Seconds until the pass ends (<= 0: it is over).
        var secondsLeft: TimeInterval
        /// Keys the daily tasks give per day (3 tasks x 6).
        var taskKeysPerDay: Int
        /// The player's own keys per day outside the daily tasks (wins, bosses), last 3 days.
        var ownKeysPerDay: Double
        /// Gem price of one step skip.
        var skipCostGems: Int
    }

    let totalSteps: Int
    /// Steps reached now.
    let reachedSteps: Int
    /// Steps the player gets to by the end at the current pace (reachedSteps...totalSteps).
    let reachableSteps: Int
    /// Keys per day the forecast used.
    let keysPerDay: Double
    /// Gems that buy every remaining step ("X gems to the grand prize"); 0 when the pass is done.
    let gemsToGrandPrize: Int

    /// The last step (the grand prize) is within reach by playing.
    var canFinish: Bool { reachableSteps >= totalSteps }

    init(_ i: Input) {
        let total = max(1, i.totalSteps)
        let perStep = max(1, i.keysPerStep)
        let keys = max(0, i.keys)
        let days = max(0, i.secondsLeft) / 86_400
        let perDay = Double(max(0, i.taskKeysPerDay)) + max(0, i.ownKeysPerDay)
        let reached = min(total, keys / perStep)
        // 1e-9: 6.999999999 days x 18 keys must not lose a step to floating point noise.
        let forecastKeys = Double(keys) + days * perDay + 1e-9
        let reachable = min(total, max(reached, Int((forecastKeys / Double(perStep)).rounded(.down))))
        totalSteps = total
        reachedSteps = reached
        reachableSteps = reachable
        keysPerDay = perDay
        gemsToGrandPrize = (total - reached) * max(0, i.skipCostGems)
    }

    // MARK: The player's own pace

    /// Days the average looks at.
    static let paceDays = 3

    /// Keys per day from `history` (day key -> keys earned that day outside the daily tasks): the better of
    /// the last 3 full days and the 3 days ending today, so neither a morning (today still empty) nor the
    /// first day back after a break reads as "this player earns nothing".
    static func ownKeysPerDay(history: [String: Int], today: Date, calendar: Calendar = .current) -> Double {
        func sum(_ offsets: ClosedRange<Int>) -> Int {
            offsets.reduce(0) { total, back in
                guard let d = calendar.date(byAdding: .day, value: -back, to: today) else { return total }
                return total + max(0, history[DayKey.key(for: d, calendar: calendar)] ?? 0)
            }
        }
        let fullDays = sum(1...paceDays)
        let withToday = sum(0...(paceDays - 1))
        return Double(max(fullDays, withToday)) / Double(paceDays)
    }

    /// `history` with today's keys added and only the last `keep` days left (the save stays small).
    static func recording(_ keys: Int, into history: [String: Int], today: Date, keep: Int = 7,
                          calendar: Calendar = .current) -> [String: Int] {
        guard keys > 0 else { return history }
        var h = history
        h[DayKey.key(for: today, calendar: calendar), default: 0] += keys
        if h.count > keep {
            let kept = Set(h.keys.sorted().suffix(keep))
            h = h.filter { kept.contains($0.key) }
        }
        return h
    }
}

/// What the purchase block of the pass screen shows.
enum PassSaleState: Equatable {
    /// Gold track already owned: nothing to sell.
    case owned
    /// The buy button with its price.
    case onSale
    /// Not sold: the grand prize is out of reach. `nextPassStart` is nil when the schedule has no later pass.
    case blocked(reachable: Int, total: Int, nextPassStart: Date?)
}

extension LiveEvents {
    /// RC `pass_sale_guard`.
    var passSaleGuardEnabled: Bool { rc.bool(.passSaleGuard) }

    /// Keys per day of the daily tasks: the player's own task list (RC `daily_tasks_reward.tokens_per_task`).
    var passTaskKeysPerDay: Int {
        // The chest tasks only: the bonus video task depends on ads and is not counted on.
        let saved = store.state.daily.tasks.filter { !$0.isBonus }
        if !saved.isEmpty { return saved.reduce(0) { $0 + max(0, $1.rewardTokens) } }
        let perTask = max(0, rc.object(.dailyTasksReward).int("tokens_per_task", 4))
        let count = max(1, rc.object(.dailyTasksPool).int("count", 3))
        return perTask * count
    }

    /// Forecast of a pass for this player now.
    func passReach(_ e: LiveEventDef) -> PassReach {
        PassReach(.init(totalSteps: goal(for: e),
                        keysPerStep: e.int("tokens_per_step", 3),
                        keys: progress(for: e).progress,
                        secondsLeft: e.end.timeIntervalSince(now),
                        taskKeysPerDay: passTaskKeysPerDay,
                        ownKeysPerDay: PassReach.ownKeysPerDay(history: store.state.passKeyDays, today: now),
                        skipCostGems: passSkipCostGems))
    }

    /// The first pass that starts at or after the end of `e`.
    func nextPassStart(after e: LiveEventDef) -> Date? {
        schedule.filter { $0.kind == .pass && $0.id != e.id && $0.start >= e.end }.map(\.start).min()
    }

    /// Purchase block state of a pass (PassView, `pass_mid` offer).
    func passSaleState(_ e: LiveEventDef) -> PassSaleState {
        if hasGoldTrack(e) { return .owned }
        guard passSaleGuardEnabled, e.isActive(at: now) else { return .onSale }
        let reach = passReach(e)
        if reach.canFinish { return .onSale }
        return .blocked(reachable: reach.reachableSteps, total: reach.totalSteps, nextPassStart: nextPassStart(after: e))
    }

    /// False while the guard keeps the gold track of the running pass off sale.
    var passGoldSaleAllowed: Bool {
        guard let pass = activePass else { return true }
        if case .blocked = passSaleState(pass) { return false }
        return true
    }
}
