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

@MainActor
final class MuseumFame: ObservableObject {
    static let shared = MuseumFame()

    nonisolated static let maxLevel = 50
    static let pointsPainting = 20
    static let pointsTask = 10
    static let pointsSet = 30
    static let pointsEvent = 50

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

    // MARK: Rewards (pure apart from frame ownership)

    /// Reward of reaching `level` (2...50). `owned` = showcase cosmetics already owned.
    nonisolated static func reward(for level: Int, owned: [String] = [], frames: [String] = []) -> RewardBundle {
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
            return RewardBundle.pack(.rare) + .gems(15) + .coins(300 + 10 * level)
        }
        let boosters = BoosterID.legacy
        switch level % 4 {
        case 0: return .booster(boosters[(level / 4) % boosters.count], 1)
        case 1: return .pack(.common)
        case 2: return .coins(100 + 10 * level)
        default: return RewardBundle.gems(5) + .coins(50)
        }
    }

    /// Sellable showcase frames that can be fame rewards (sorted by id for a stable order).
    static var frameIds: [String] {
        SkinCatalog.frames.filter { $0.sellable }.map { $0.id }.sorted()
    }

    /// Reward of `level` for this player (frames already owned are replaced by gems).
    func levelReward(_ level: Int) -> RewardBundle {
        MuseumFame.reward(for: level, owned: store.state.showcase.ownedCosmetics, frames: MuseumFame.frameIds)
    }

    // MARK: State

    var points: Int { store.state.fame.points }
    var level: Int { MuseumFame.level(forPoints: points) }
    var claimedLevel: Int { max(1, store.state.fame.claimedLevel) }
    var isMaxed: Bool { level >= MuseumFame.maxLevel }

    /// Fame inside the current level and the size of the level (for the progress bar).
    var levelProgress: (current: Int, needed: Int) {
        let l = level
        guard l < MuseumFame.maxLevel else { return (1, 1) }
        let base = MuseumFame.threshold(for: l)
        return (points - base, MuseumFame.cost(toLeave: l))
    }

    /// Levels reached whose rewards are not granted yet.
    var claimableLevels: [Int] {
        let l = level
        let c = claimedLevel
        return c < l ? Array((c + 1)...l) : []
    }

    var hasClaimable: Bool { !claimableLevels.isEmpty }

    /// The next `count` levels with their rewards: unclaimed reached levels first, then the coming ones.
    func nextRewards(_ count: Int = 3) -> [FameRewardStep] {
        let from = claimedLevel + 1
        guard from <= MuseumFame.maxLevel, count > 0 else { return [] }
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
        Analytics.send(name: "fame_earn", params: ["amount": amount, "source": source.rawValue, "fame_level": after])
        if after > before {
            Analytics.send(name: "fame_level_up", params: ["fame_level": after, "points": points])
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
            Analytics.send(name: "fame_reward_claim", params: ["fame_level": l, "reward": r.summary])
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
