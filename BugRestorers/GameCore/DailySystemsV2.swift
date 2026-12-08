//
//  DailySystemsV2.swift
//  GameCore
//
//  docs/09 4.2 + 9.1: the daily reward cycle from RC (daily_reward_cycle), the "daily goal" chest
//  (ladder step 3, ad_goal_chest), the patron piggy bank (1 seal per rewarded video, ad_chest.seals opens it)
//  and week seals (ladder step 12; ad_week_seals_for_exclusive per ISO week -> the exclusive card).
//

import Foundation

extension DailySystems {
    /// RC `daily_reward_cycle` (7 entries); falls back to the v1 cycle.
    var rewardCycle: [RewardBundle] {
        let list = rc.json(.dailyRewardCycle, as: [RewardBundle].self) ?? []
        return list.isEmpty ? [.coins(50), .booster(.ladybug, 1), .coins(100), .pack(.common), .booster(.undo, 1),
                               .coins(150), RewardBundle.pack(.rare) + .gems(5)] : list
    }

    // MARK: Daily goal (ladder step 3)

    private var goalStep: Int {
        ladderSteps.first { $0.reward.chest == "ad_goal" }?.step ?? 3
    }

    var adGoal: (watched: Int, target: Int, claimed: Bool) {
        let claimed = store.state.daily.dayKey == todayKey && store.state.daily.adGoalClaimed
        return (min(adsWatchedToday, goalStep), goalStep, claimed)
    }

    /// Claims the goal chest through its ladder step. Nil if not reached or claimed.
    func claimAdGoal() -> RewardBundle? {
        guard adGoal.watched >= adGoal.target, !adGoal.claimed else { return nil }
        return claimLadderStep(goalStep)
    }

    /// Contents of a goal chest (60 coins + single pack, 50% a random booster).
    func makeGoalChest() -> RewardBundle { economy.makeGoalChest() }

    // MARK: Patron piggy bank

    var adChestSeals: Int { store.state.adChestSeals }
    var adChestTarget: Int { economy.adChestTarget }
    var canOpenAdChest: Bool { adChestSeals >= adChestTarget }
    var adChestReward: RewardBundle? { economy.adChestContents }

    @discardableResult
    func openAdChest() -> RewardBundle? {
        guard canOpenAdChest else { return nil }
        let target = adChestTarget
        store.update { $0.adChestSeals -= target }
        let r = economy.adChestContents
        economy.grant(r, source: .ad)
        Analytics.log(.adChestOpen(viewsToday: adsWatchedToday))
        return r
    }

    // MARK: Week seals

    var weekSeals: Int {
        store.state.weekSeals.weekKey == DayKey.weekKey(for: now) ? store.state.weekSeals.seals : 0
    }
    var weekSealsTarget: Int { max(1, rc.int(.adWeekSealsForExclusive)) }

    func addWeekSeals(_ n: Int) { economy.addWeekSeals(n) }
}
