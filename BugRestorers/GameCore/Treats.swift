//
//  Treats.swift
//  GameCore
//
//  "Конфетка" layer (docs/09 §13): small dopamine features that are cheap for the economy.
//  - Lucky wheel: 1 free spin a day + RC `ad_spins` rewarded spins; 8 RC sectors, pity for the big prize.
//  - Surprise chest: levels 15, 25, 35... (RC every/offset, between the every-10th level chests), weighted pool.
//  - Foil cards: a card drawn from a pack can come out foil (RC chance); a foil copy shines in the album
//    and gives extra blestki. Purely cosmetic: no gameplay power.
//  - Near-miss offer: after a fail with <= RC `max_cells_left` cells left, one cheap IAP a day
//    (product `near_miss`: +5 moves and a ladybug for this attempt). Never on the first 15 levels.
//  All state is in `PlayerState.fun` (decodes missing keys, old saves load unchanged).
//

import Foundation
import Combine

// MARK: - Save

struct FunState: Codable, Equatable {
    // Lucky wheel
    var wheelDayKey: String = ""
    var wheelFreeUsed: Bool = false
    var wheelAdSpins: Int = 0
    var wheelSpinsTotal: Int = 0
    /// Spins since the last "big" sector (pity counter).
    var wheelSinceBig: Int = 0
    // Surprise chest: level milestones already paid out.
    var surpriseLevels: [Int] = []
    /// A chest earned but not opened yet (opened from the win screen / home).
    var surprisePending: Int = 0
    // Foil cards: card id -> foil copies owned.
    var foil: [String: Int] = [:]
    // Near-miss offer
    var nearMissDayKey: String = ""
    var nearMissShownToday: Int = 0
    var nearMissLastShown: Date? = nil
    var nearMissBought: Int = 0
    // Story.swift: seen beat ids.
    var storySeen: [String] = []
    // Story chapters (StoryChapters.swift, round 14): the next level to play when hall chapters first ran
    // (0 = never; beats behind it are skipped, so a 1.1.0 player gets no backlog of dialogs), and the last
    // level a beat was shown before (one beat per level start).
    var storyBaseline: Int = 0
    var storyBeatLevel: Int = 0
    // Feedback.swift: last system rating request.
    var reviewAskedAt: Date? = nil
    var reviewAskedVersion: String = ""
    // Leaderboards.swift: weekly stars and paid weekly rewards.
    var lbWeekKey: String = ""
    var lbWeekStars: Int = 0
    var lbRewardedWeeks: [String] = []
}

extension FunState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        wheelDayKey = c.value(.wheelDayKey, "")
        wheelFreeUsed = c.value(.wheelFreeUsed, false)
        wheelAdSpins = c.value(.wheelAdSpins, 0)
        wheelSpinsTotal = c.value(.wheelSpinsTotal, 0)
        wheelSinceBig = c.value(.wheelSinceBig, 0)
        surpriseLevels = c.value(.surpriseLevels, [])
        surprisePending = c.value(.surprisePending, 0)
        foil = c.value(.foil, [:])
        nearMissDayKey = c.value(.nearMissDayKey, "")
        nearMissShownToday = c.value(.nearMissShownToday, 0)
        nearMissLastShown = c.value(.nearMissLastShown, nil)
        nearMissBought = c.value(.nearMissBought, 0)
        storySeen = c.value(.storySeen, [])
        storyBaseline = c.value(.storyBaseline, 0)
        storyBeatLevel = c.value(.storyBeatLevel, 0)
        reviewAskedAt = c.value(.reviewAskedAt, nil)
        reviewAskedVersion = c.value(.reviewAskedVersion, "")
        lbWeekKey = c.value(.lbWeekKey, "")
        lbWeekStars = c.value(.lbWeekStars, 0)
        lbRewardedWeeks = c.value(.lbRewardedWeeks, [])
    }
}

// MARK: - Config (Remote Config)

struct WeightedReward: Codable, Equatable {
    var reward: RewardBundle
    var weight: Double
    var big: Bool? = nil
}

struct LuckyWheelConfig: Codable, Equatable {
    var minLevel: Int = 6
    var adSpins: Int = 2
    var pity: Int = 12
    var sectors: [WeightedReward] = []
    enum CodingKeys: String, CodingKey { case minLevel = "min_level", adSpins = "ad_spins", pity, sectors }
}

/// One line of the wheel's "Odds" screen (review round 14): a prize and its chance per spin.
struct WheelOddsRow: Equatable {
    var reward: RewardBundle
    /// 0...100.
    var percent: Double
    var big: Bool
}

extension LuckyWheelConfig {
    /// Chance of each prize per spin from the sector weights, in sector order; sectors with the same prize are
    /// one line. The pity rule (`pity` spins without the big prize -> the big prize) only adds to the big one.
    var oddsRows: [WheelOddsRow] {
        let total = sectors.reduce(0) { $0 + max(0, $1.weight) }
        guard total > 0 else { return [] }
        var rows: [WheelOddsRow] = []
        for s in sectors where s.weight > 0 {
            let pct = max(0, s.weight) / total * 100
            if let i = rows.firstIndex(where: { $0.reward == s.reward }) {
                rows[i].percent += pct
                rows[i].big = rows[i].big || s.big == true
            } else {
                rows.append(WheelOddsRow(reward: s.reward, percent: pct, big: s.big == true))
            }
        }
        return rows
    }

    /// Spins after which the big prize is guaranteed (0 = no guarantee or no big sector).
    var guaranteedBigEvery: Int {
        pity > 0 && sectors.contains { $0.big == true } ? pity : 0
    }
}

struct SurpriseChestConfig: Codable, Equatable {
    var every: Int = 10
    /// Levels where (level - offset) % every == 0: 5 -> 15, 25, 35... so it never lands on the
    /// every-10th `level_chest` (one chest every 5 levels, alternating).
    var offset: Int = 5
    var minLevel: Int = 15
    var rolls: Int = 1
    var pool: [WeightedReward] = []
    enum CodingKeys: String, CodingKey { case every, offset, minLevel = "min_level", rolls, pool }
}

struct FoilConfig: Codable, Equatable {
    var chance: Double = 0.04
    var minRarity: Int = 2
    var blestkiBonus: Int = 2
    enum CodingKeys: String, CodingKey { case chance, minRarity = "min_rarity", blestkiBonus = "blestki_bonus" }
}

struct NearMissConfig: Codable, Equatable {
    var enabled: Bool = true
    var minLevel: Int = 15
    var maxCellsLeft: Int = 3
    var dailyCap: Int = 1
    var cooldownH: Double = 20
    var moves: Int = 5
    var reward: RewardBundle = .booster(.ladybug, 1)
    enum CodingKeys: String, CodingKey {
        case enabled, minLevel = "min_level", maxCellsLeft = "max_cells_left", dailyCap = "daily_cap",
             cooldownH = "cooldown_h", moves, reward
    }
}

enum WeightedPick {
    /// Index by weight; `unit` in 0..<1.
    static func index(_ items: [WeightedReward], unit: Double) -> Int? {
        let total = items.reduce(0) { $0 + max(0, $1.weight) }
        guard total > 0 else { return nil }
        var x = unit * total
        for (i, it) in items.enumerated() {
            x -= max(0, it.weight)
            if x < 0 { return i }
        }
        return items.indices.last
    }
}

// MARK: - Lucky wheel

@MainActor
final class LuckyWheel: ObservableObject {
    static let shared = LuckyWheel()

    enum SpinKind: String { case free, ad }

    let store: SaveStore
    let rc: RemoteConfigService
    private let economyRef: Economy?
    var economy: Economy { economyRef ?? Economy.shared }
    var nowOverride: Date? = nil
    var now: Date { nowOverride ?? Date() }
    /// Injectable RNG for tests / the economy sim.
    var random: () -> Double = { Double.random(in: 0..<1) }

    init(store: SaveStore? = nil, rc: RemoteConfigService? = nil, economy: Economy? = nil) {
        self.store = store ?? SaveStore.shared
        self.rc = rc ?? RemoteConfigService.shared
        self.economyRef = economy
    }

    /// Decoded RC config, cached for 60 s (the map reads it on every render).
    private var cachedConfig: (LuckyWheelConfig, Date)?

    var config: LuckyWheelConfig {
        if let cached = cachedConfig, Date().timeIntervalSince(cached.1) < 60 { return cached.0 }
        var c = rc.json(.luckyWheel, as: LuckyWheelConfig.self) ?? LuckyWheelConfig()
        if c.sectors.count < 2 { c = LuckyWheelConfig(sectors: LuckyWheel.defaultSectors) }
        cachedConfig = (c, Date())
        return c
    }

    /// Forgets the cached config: the next `config` reads Remote Config again (tests).
    func dropConfigCache() { cachedConfig = nil }

    static let defaultSectors: [WeightedReward] = [
        WeightedReward(reward: .coins(40), weight: 24),
        WeightedReward(reward: .booster(.magnifier, 1), weight: 12),
        WeightedReward(reward: .coins(80), weight: 18),
        WeightedReward(reward: .booster(.net, 1), weight: 10),
        WeightedReward(reward: .pack(.single), weight: 12),
        WeightedReward(reward: .coins(150), weight: 10),
        WeightedReward(reward: .booster(.ladybug, 1), weight: 9),
        WeightedReward(reward: .gems(10), weight: 5, big: true)
    ]

    var isUnlocked: Bool { store.state.maxLevel >= config.minLevel }

    /// The wheel's day (`ClockGuard`): never goes back when the device clock is moved back.
    private var dayKey: String {
        ClockGuard.effectiveKey(calendarKey: DayKey.key(for: now), lastKey: store.state.fun.wheelDayKey,
                                now: now, state: store.state)
    }

    private func rollover() {
        let current = now
        let key = DayKey.key(for: current)
        ClockGuard.note(current, store: store)
        // Clock-tamper guard: only a strictly later day (with a trusted clock) gives fresh spins.
        guard ClockGuard.allowsRollover(from: store.state.fun.wheelDayKey, to: key, now: current, state: store.state) else { return }
        store.update { s in
            s.fun.wheelDayKey = key
            s.fun.wheelFreeUsed = false
            s.fun.wheelAdSpins = 0
        }
    }

    var freeSpinAvailable: Bool {
        guard isUnlocked else { return false }
        return store.state.fun.wheelDayKey != dayKey || !store.state.fun.wheelFreeUsed
    }

    var adSpinsLeft: Int {
        guard isUnlocked else { return 0 }
        let used = store.state.fun.wheelDayKey == dayKey ? store.state.fun.wheelAdSpins : 0
        return max(0, config.adSpins - used)
    }

    /// Home badge: something to spin.
    var hasSpin: Bool { freeSpinAvailable }

    /// Picks the sector, grants it right away (a kill mid-animation keeps the prize) and returns its index.
    /// `snapshot`: the config the open wheel was drawn from (review round 14). The cached RC config expires
    /// after 60 s, so a Remote Config update while the popup was open made `spin` pick from a new sector list
    /// while the disc still showed the old one: the pointer stopped on one prize and another was granted.
    func spin(_ kind: SpinKind, snapshot: LuckyWheelConfig? = nil) -> Int? {
        rollover()
        switch kind {
        case .free: guard freeSpinAvailable else { return nil }
        case .ad: guard adSpinsLeft > 0 else { return nil }
        }
        let cfg = snapshot.flatMap { $0.sectors.count >= 2 ? $0 : nil } ?? config
        var idx = WeightedPick.index(cfg.sectors, unit: random()) ?? 0
        if cfg.pity > 0, store.state.fun.wheelSinceBig + 1 >= cfg.pity,
           let big = cfg.sectors.firstIndex(where: { $0.big == true }) {
            idx = big
        }
        let sector = cfg.sectors[idx]
        let isBig = sector.big == true
        store.update { s in
            if kind == .free { s.fun.wheelFreeUsed = true } else { s.fun.wheelAdSpins += 1 }
            s.fun.wheelSpinsTotal += 1
            s.fun.wheelSinceBig = isBig ? 0 : s.fun.wheelSinceBig + 1
        }
        economy.grant(sector.reward, source: kind == .ad ? .ad : .daily)
        Analytics.log(name: "wheel_spin", params: ["kind": kind.rawValue, "sector": idx, "big": isBig ? 1 : 0])
        DailyTaskHook.report(.spinWheel)
        objectWillChange.send()
        return idx
    }
}

// MARK: - Surprise chest

@MainActor
final class SurpriseChest: ObservableObject {
    static let shared = SurpriseChest()

    let store: SaveStore
    let rc: RemoteConfigService
    private let economyRef: Economy?
    var economy: Economy { economyRef ?? Economy.shared }
    var random: () -> Double = { Double.random(in: 0..<1) }

    init(store: SaveStore? = nil, rc: RemoteConfigService? = nil, economy: Economy? = nil) {
        self.store = store ?? SaveStore.shared
        self.rc = rc ?? RemoteConfigService.shared
        self.economyRef = economy
        CoreBus.signals
            .sink { [weak self] signal in
                if case .levelWon(let level, _, _) = signal { self?.onLevelWon(level) }
            }
            .store(in: &cancellables)
    }

    private var cancellables = Set<AnyCancellable>()

    var config: SurpriseChestConfig {
        let c = rc.json(.surpriseChest, as: SurpriseChestConfig.self) ?? SurpriseChestConfig()
        return c.pool.isEmpty ? SurpriseChestConfig(pool: SurpriseChest.defaultPool) : c
    }

    static let defaultPool: [WeightedReward] = [
        WeightedReward(reward: .coins(120), weight: 40),
        WeightedReward(reward: .pack(.common), weight: 25),
        WeightedReward(reward: .booster(.vacuum, 1), weight: 15),
        WeightedReward(reward: .gems(8), weight: 12, big: true),
        WeightedReward(reward: .booster(.rainbow, 1), weight: 8, big: true)
    ]

    var pending: Int { store.state.fun.surprisePending }

    /// Call after a first win of `level`. Returns true when this win earned a chest.
    @discardableResult
    func onLevelWon(_ level: Int) -> Bool {
        let cfg = config
        guard cfg.every > 0, level >= cfg.minLevel, (level - cfg.offset) % cfg.every == 0,
              !store.state.fun.surpriseLevels.contains(level) else { return false }
        store.update { s in
            s.fun.surpriseLevels.append(level)
            s.fun.surprisePending += 1
        }
        objectWillChange.send()
        return true
    }

    /// Opens one pending chest: `rolls` distinct prizes from the pool, granted now.
    func open() -> [WeightedReward]? {
        guard pending > 0 else { return nil }
        let cfg = config
        // only boosters the player already has unlocked (no Rainbow at level 15)
        var pool = cfg.pool.filter { w in
            w.reward.boosters.keys.allSatisfy { k in
                BoosterID(rawValue: k).map { economy.isBoosterUnlocked($0) } ?? true
            }
        }
        if pool.isEmpty { pool = [WeightedReward(reward: .coins(120), weight: 1)] }
        var out: [WeightedReward] = []
        for _ in 0..<max(1, cfg.rolls) {
            guard let i = WeightedPick.index(pool, unit: random()) else { break }
            out.append(pool.remove(at: i))
        }
        let total = out.reduce(RewardBundle()) { $0 + $1.reward }
        store.update { $0.fun.surprisePending -= 1 }
        economy.grant(total, source: .chest)
        Analytics.log(name: "surprise_chest_open", params: ["big": out.contains { $0.big == true } ? 1 : 0])
        objectWillChange.send()
        return out
    }
}

// MARK: - Foil cards

@MainActor
enum Foil {
    static func config(_ rc: RemoteConfigService? = nil) -> FoilConfig {
        (rc ?? .shared).json(.foilCards, as: FoilConfig.self) ?? FoilConfig()
    }

    /// Rolls a foil copy for a card just drawn from a pack. Grants the blestki bonus. Returns true if foil.
    static func roll(card: CardDef, store: SaveStore, economy: Economy, unit: Double = Double.random(in: 0..<1)) -> Bool {
        let cfg = config()
        guard card.rarity >= cfg.minRarity, unit < cfg.chance else { return false }
        store.update { $0.fun.foil[card.id, default: 0] += 1 }
        if cfg.blestkiBonus > 0 { economy.earn(.blestki, cfg.blestkiBonus, source: .album) }
        Analytics.log(name: "foil_card", params: ["card_id": card.id, "rarity": card.rarity])
        return true
    }

    static func owns(_ cardId: String, store: SaveStore? = nil) -> Bool { ((store ?? .shared).state.fun.foil[cardId] ?? 0) > 0 }
}

// MARK: - Near-miss offer

@MainActor
enum NearMiss {
    static func config(_ rc: RemoteConfigService? = nil) -> NearMissConfig {
        (rc ?? .shared).json(.nearMissOffer, as: NearMissConfig.self) ?? NearMissConfig()
    }

    /// Show the $1 offer on this fail? Never for VIP-free players' first levels, never twice within the cooldown.
    static func shouldOffer(level: Int, cellsLeft: Int, store: SaveStore? = nil, now: Date = Date()) -> Bool {
        let store = store ?? .shared
        let cfg = config()
        guard cfg.enabled, level >= cfg.minLevel, cellsLeft > 0, cellsLeft <= cfg.maxCellsLeft else { return false }
        let f = store.state.fun
        let today = DayKey.key(for: now)
        if f.nearMissDayKey == today && f.nearMissShownToday >= cfg.dailyCap { return false }
        if let last = f.nearMissLastShown, now.timeIntervalSince(last) < cfg.cooldownH * 3600 { return false }
        return true
    }

    static func markShown(store: SaveStore? = nil, now: Date = Date()) {
        let store = store ?? .shared
        let today = DayKey.key(for: now)
        store.update { s in
            if s.fun.nearMissDayKey != today { s.fun.nearMissDayKey = today; s.fun.nearMissShownToday = 0 }
            s.fun.nearMissShownToday += 1
            s.fun.nearMissLastShown = now
        }
        Analytics.log(name: "near_miss_offer_shown", params: [:])
    }
}
