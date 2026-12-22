//
//  MuseumFame.swift
//  GameCore
//
//  "Слава музея" (Museum Fame): a long goal over months of play. Fame points never decrease and come from
//    • a counted level win: + stars (1...3; `.levelWon`, replays without a star gain send no signal),
//    • a painting completed: +20 (`completedPaintings` grows),
//    • a museum room task done: +10 (`.museumTaskDone`),
//    • an album set completed: +30 (`.setCompleted`),
//    • a live event completed: +50 (`events[id].completed` becomes true).
//  Levels 1...50. The fame needed to go from level L to L+1 starts at 70 and rises 15% per level up to
//  level 10, then 3% per level up to 25, then 2% (rounded to 5): 1 170 fame for level 10, 5 275 for 25,
//  16 165 for 50. Average player (≈25 counted wins × 2.4★ + 4 tasks + 1 painting + ½ set + ¾ event ≈ 170
//  fame a day): level 10 in week 1, 25 after a month, 50 after about 3 months.
//  Each level from 2 gives a reward, claimed with one button (all reached levels at once):
//  coins / booster / common pack / gems; every 5th level a bigger bundle (rare pack + gems + coins);
//  every 10th a showcase frame (SkinCatalog.frames, sellable ones, not owned) or 60 gems.
//  Prestige: past level 50 every further `prestigeStep` (500) fame grants a gold pack, shown as "50+N"
//  (`levelLabel`, `prestige`, claimed with the same button via `claimAll`).
//  State lives in PlayerState.fame. Start with `MuseumFame.shared.start()` at launch.
//

import Foundation
import Combine

/// One fame level and its reward (FameView rows).
struct FameRewardStep: Identifiable, Equatable {
    var id: Int { level }
    var level: Int
    var reward: RewardBundle
}

enum FameSource: String {
    case level, painting, task, set, event
}

/// Medal band of a fame level (art 311): 1-9 bronze, 10-19 silver, 20-29 gold, 30-39 platinum, 40-49 diamond,
/// 50 the "Museum of the Year" trophy.
enum FameTier: String, CaseIterable {
    case bronze, silver, gold, platinum, diamond, trophy

    static func tier(forLevel level: Int) -> FameTier {
        if level >= MuseumFame.maxLevel { return .trophy }
        let all = FameTier.allCases
        return all[min(all.count - 2, max(0, level / 10))]
    }

    /// First fame level of the band.
    var firstLevel: Int {
        switch self {
        case .bronze: return 1
        case .silver: return 10
        case .gold: return 20
        case .platinum: return 30
        case .diamond: return 40
        case .trophy: return MuseumFame.maxLevel
        }
    }

    var next: FameTier? {
        let all = FameTier.allCases
        guard let i = all.firstIndex(of: self), i + 1 < all.count else { return nil }
        return all[i + 1]
    }

    /// UIArt name: fame_medal_<tier>, fame_trophy.
    var art: String { self == .trophy ? "fame_trophy" : "fame_medal_\(rawValue)" }
    var titleKey: String { "fame.tier.\(rawValue)" }
}

@MainActor
final class MuseumFame: ObservableObject {
    static let shared = MuseumFame()

    nonisolated static let maxLevel = 50
    static let pointsPainting = 30
    static let pointsTask = 10
    static let pointsSet = 30
    static let pointsEvent = 50
    /// Fame per prestige step after level 50 (each grants `prestigeReward`).
    nonisolated static let prestigeStep = 500
    nonisolated static var prestigeReward: RewardBundle { .pack(.gold) }

    let store: SaveStore
    private let economyRef: Economy?
    var economy: Economy { economyRef ?? Economy.shared }
    private var cancellables = Set<AnyCancellable>()
    private var started = false

    init(store: SaveStore? = nil, economy: Economy? = nil) {
        self.store = store ?? SaveStore.shared
        self.economyRef = economy
        CoreBus.signals
            .sink { [weak self] signal in self?.handle(signal) }
            .store(in: &cancellables)
        self.store.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    /// Takes the baseline once and watches paintings / events. Call at launch.
    func start() {
        guard !started else { return }
        started = true
        syncCounters()
        // Paintings and event completions have no signal: diff the save after each change (debounced,
        // so the update made here never runs inside another store update).
        store.objectWillChange
            .debounce(for: .milliseconds(250), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.syncCounters() }
            .store(in: &cancellables)
    }

    // MARK: Thresholds (pure)

    /// Fame needed to go from `level` to `level + 1` (0 at the max level).
    nonisolated static func cost(toLeave level: Int) -> Int {
        guard level >= 1, level < maxLevel else { return 0 }
        var v = 70.0
        if level > 1 {
            for k in 1..<level { v *= k < 9 ? 1.15 : (k < 24 ? 1.03 : 1.02) }
        }
        return Int((v / 5).rounded()) * 5
    }

    /// Total fame needed to reach `level` (level 1 = 0).
    nonisolated static func threshold(for level: Int) -> Int {
        let top = min(level, maxLevel)
        guard top > 1 else { return 0 }
        var sum = 0
        for l in 1..<top { sum += cost(toLeave: l) }
        return sum
    }

    /// Level reached with `points` (1...50).
    nonisolated static func level(forPoints points: Int) -> Int {
        var l = 1
        while l < maxLevel && points >= threshold(for: l + 1) { l += 1 }
        return l
    }

    /// Prestige steps reached with `points` (0 below level 50 + 500 fame).
    nonisolated static func prestige(forPoints points: Int) -> Int {
        let top = threshold(for: maxLevel)
        guard points >= top else { return 0 }
        return (points - top) / prestigeStep
    }

    /// "37", "50", "50+3".
    nonisolated static func levelLabel(points: Int) -> String {
        let l = level(forPoints: points)
        let p = prestige(forPoints: points)
        return l >= maxLevel && p > 0 ? "\(maxLevel)+\(p)" : "\(l)"
    }

    // MARK: Rewards (pure apart from frame ownership)

    /// Reward of reaching `level` (2...50). `owned` = showcase cosmetics already owned.
    /// `steps`: coins of the plain steps (RC `fame_step_coins`; the default is the flat rule before round 14).
    nonisolated static func reward(for level: Int, owned: [String] = [], frames: [String] = [],
                                   steps: FameStepCoins = FameStepCoins()) -> RewardBundle {
        guard level >= 2, level <= maxLevel else { return .empty }
        if level % 10 == 0 {
            let free = frames.filter { !owned.contains($0) }
            if !free.isEmpty {
                var r = RewardBundle.coins(500)
                r.frames = [free[(level / 10 - 1) % free.count]]
                return r
            }
            return RewardBundle.gems(60) + .pack(.gold)
        }
        if level % 5 == 0 {
            return RewardBundle.pack(.rare) + .gems(15) + .coins(150 + 5 * level)
        }
        let boosters = BoosterID.legacy
        switch level % 4 {
        case 0: return .booster(boosters[(level / 4) % boosters.count], 1)
        case 1: return .pack(.common)
        case 2: return .coins(steps.coinStep(level))
        default: return RewardBundle.gems(5) + .coins(steps.gemStep(level))
        }
    }

    /// Sellable showcase frames that can be fame rewards (sorted by id for a stable order). Round 14: a frame
    /// without its painted art (`SkinCatalog.saleBlocked`) is not a prize either: the level pays gems + a pack.
    static var frameIds: [String] {
        SkinCatalog.frames.filter { $0.sellable && !SkinCatalog.saleBlocked($0) }.map { $0.id }.sorted()
    }

    /// Reward of `level` for this player (frames already owned are replaced by gems).
    func levelReward(_ level: Int) -> RewardBundle {
        MuseumFame.reward(for: level, owned: store.state.showcase.ownedCosmetics, frames: MuseumFame.frameIds,
                          steps: FameStepCoins(RemoteConfigService.shared.object(.fameStepCoins)))
    }

    // MARK: State

    var points: Int { store.state.fame.points }
    var level: Int { MuseumFame.level(forPoints: points) }
    var claimedLevel: Int { max(1, store.state.fame.claimedLevel) }
    var isMaxed: Bool { level >= MuseumFame.maxLevel }
    /// Prestige steps past level 50 (see `prestigeStep`).
    var prestige: Int { MuseumFame.prestige(forPoints: points) }
    /// Level to display: "50+N" in prestige.
    var levelLabel: String { MuseumFame.levelLabel(points: points) }
    /// Medal band of the current level.
    var tier: FameTier { FameTier.tier(forLevel: level) }
    /// Prestige gold packs reached but not granted yet.
    var claimablePrestige: Int { max(0, prestige - store.state.fame.claimedPrestige) }

    /// Fame inside the current level and the size of the level (for the progress bar).
    /// At level 50 it is the progress toward the next prestige step.
    var levelProgress: (current: Int, needed: Int) {
        let l = level
        guard l < MuseumFame.maxLevel else {
            let into = points - MuseumFame.threshold(for: MuseumFame.maxLevel) - prestige * MuseumFame.prestigeStep
            return (max(0, into), MuseumFame.prestigeStep)
        }
        let base = MuseumFame.threshold(for: l)
        return (points - base, MuseumFame.cost(toLeave: l))
    }

    /// Levels reached whose rewards are not granted yet.
    var claimableLevels: [Int] {
        let l = level
        let c = claimedLevel
        return c < l ? Array((c + 1)...l) : []
    }

    var hasClaimable: Bool { !claimableLevels.isEmpty || claimablePrestige > 0 }

    /// The next `count` levels with their rewards: unclaimed reached levels first, then the coming ones.
    /// Past level 50 the rows are prestige steps: `level` = 50 + N (display with "50+N").
    func nextRewards(_ count: Int = 3) -> [FameRewardStep] {
        let from = claimedLevel + 1
        guard count > 0 else { return [] }
        guard from <= MuseumFame.maxLevel else {
            let p0 = store.state.fame.claimedPrestige + 1
            return (p0..<(p0 + count)).map { FameRewardStep(level: MuseumFame.maxLevel + $0, reward: MuseumFame.prestigeReward) }
        }
        let to = min(MuseumFame.maxLevel, from + count - 1)
        return (from...to).map { FameRewardStep(level: $0, reward: levelReward($0)) }
    }

    // MARK: Earning

    /// Adds fame (logs fame_earn, and fame_level_up when a level is crossed).
    func add(_ amount: Int, source: FameSource) {
        guard amount > 0 else { return }
        let before = level
        store.update { $0.fame.points += amount }
        let after = level
        Analytics.log(name: "fame_earn", params: ["amount": amount, "source": source.rawValue, "fame_level": after])
        if after > before {
            Analytics.log(name: "fame_level_up", params: ["fame_level": after, "points": points])
        }
    }

    /// Grants every reached, unclaimed level reward. Returns the sum (empty when nothing to claim).
    @discardableResult
    func claimAll() -> RewardBundle {
        var total = RewardBundle()
        for l in claimableLevels {
            let r = levelReward(l)
            store.update { $0.fame.claimedLevel = max($0.fame.claimedLevel, l) }
            economy.grant(r, source: .achievement)
            total = total + r
            Analytics.log(name: "fame_reward_claim", params: ["fame_level": l, "reward": r.summary])
        }
        let reached = prestige
        let claimed = store.state.fame.claimedPrestige
        if reached > claimed {
            for n in (claimed + 1)...reached {
                let r = MuseumFame.prestigeReward
                store.update { $0.fame.claimedPrestige = max($0.fame.claimedPrestige, n) }
                economy.grant(r, source: .achievement)
                total = total + r
                Analytics.log(name: "fame_reward_claim", params: ["fame_level": MuseumFame.maxLevel + n, "reward": r.summary])
            }
        }
        return total
    }

    // MARK: Listening

    private func handle(_ signal: CoreSignal) {
        switch signal {
        case .levelWon(_, let stars, _):
            add(max(1, min(3, stars)), source: .level)
        case .museumTaskDone:
            add(MuseumFame.pointsTask, source: .task)
        case .setCompleted:
            add(MuseumFame.pointsSet, source: .set)
        default:
            break
        }
    }

    /// Turns newly completed paintings and events into fame. The first call only records the baseline.
    func syncCounters() {
        let s = store.state
        let paintings = s.completedPaintings.count
        let doneEvents = s.events.filter { $0.value.completed }.map { $0.key }.sorted()
        guard s.fame.initialized else {
            store.update { st in
                st.fame.initialized = true
                st.fame.paintingsCounted = paintings
                st.fame.eventsCounted = Array(doneEvents.suffix(120))
            }
            return
        }
        let newPaintings = max(0, paintings - s.fame.paintingsCounted)
        let newEvents = doneEvents.filter { !s.fame.eventsCounted.contains($0) }
        guard newPaintings > 0 || !newEvents.isEmpty || paintings < s.fame.paintingsCounted else { return }
        store.update { st in
            st.fame.paintingsCounted = paintings
            st.fame.eventsCounted = Array((st.fame.eventsCounted + newEvents).suffix(120))
        }
        if newPaintings > 0 { add(newPaintings * MuseumFame.pointsPainting, source: .painting) }
        if !newEvents.isEmpty { add(newEvents.count * MuseumFame.pointsEvent, source: .event) }
    }
}

/// Coins of the plain Fame steps (round 14: "level 11 gives 50 coins after 500 + a frame on level 10: the step
/// reads as nothing"). RC `fame_step_coins`: the coin step = `base` + `per_level` x level, the gem step =
/// 5 gems + `base` + `gem_step_per_level` x level. Without the key: the flat rule of 1.1 (50 + 5 x level / 50).
struct FameStepCoins: Equatable {
    var base = 50
    var perLevel = 5
    var gemStepPerLevel = 0

    init() {}

    init(base: Int, perLevel: Int, gemStepPerLevel: Int) {
        self.base = max(0, base)
        self.perLevel = max(0, perLevel)
        self.gemStepPerLevel = max(0, gemStepPerLevel)
    }

    init(_ o: RCObject) {
        self.init(base: o.int("base", 50), perLevel: o.int("per_level", 5),
                  gemStepPerLevel: o.int("gem_step_per_level", 0))
    }

    func coinStep(_ level: Int) -> Int { base + perLevel * max(0, level) }
    func gemStep(_ level: Int) -> Int { base + gemStepPerLevel * max(0, level) }
}
