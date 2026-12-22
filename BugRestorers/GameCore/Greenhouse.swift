//
//  Greenhouse.swift
//  GameCore
//
//  «Теплица» (docs/16-greenhouse.md): the museum's greenhouse wing, a long, gentle goal and the main coin sink.
//  - Plots (3 at the start, up to 9 bought for coins from RC levels). A seed is bought for coins (or taken from
//    the free-seed pouch: daily gift, milestones, the starter pack) and grows in real time (minutes for meadow
//    flowers, half a day for legendary ones). Watering once per plant cuts `water_cut` of its time (free);
//    a rewarded video skips `ad_skip_min` (capped per day); gems finish it now; nectar skips `nectar_skip_min`.
//  - A harvest gives nectar (-> lives / growth) and petals (-> card packs) and counts toward the plant's
//    herbarium page (`need` harvests of its tier). Rare tiers may bring a visiting bug (a bonus reward).
//  - Herbarium: 40 plants in 5 tiers; a tier opens after `unlock_pages` pages of the tier before it. Milestone
//    rewards at N completed pages, the 40th page gives the exclusive skin `leg_greenhouse_bee` (never sold).
//  - Nothing withers and nothing is lost when the player is away (no punishment for not watering).
//  Growth time uses the clock guard: a plant planted with the clock moved back starts at the high-water mark,
//  and nothing is harvested while the clock is behind it. Harvest and milestones are idempotent.
//  All numbers live in RC `greenhouse` (tools/rc_sync.py), verified by tools/sim_greenhouse.py.
//

import Foundation

// MARK: - Catalog

/// One plant of the herbarium (the catalog is code; prices and yields come from the RC tier).
struct GreenhousePlant: Identifiable, Equatable {
    let id: String
    /// 1 meadow ... 5 legendary.
    let tier: Int
    /// Base grow time in minutes (RC `grow_mult` scales every plant).
    let growMin: Int
    /// Code fallback colours: petals, centre.
    let petal: String
    let center: String

    var nameKey: String { "gh.plant.\(id)" }
    /// Painted art: `gh_<id>_1 ... gh_<id>_4` (sprout, bud, bloom, ready) and the herbarium page `gh_<id>_page`.
    func art(stage: Int) -> String { "gh_\(id)_\(max(1, min(4, stage)))" }
    var seedArt: String { "gh_seed_t\(tier)" }
}

enum GreenhouseCatalog {
    static let tiers = 5

    static let plants: [GreenhousePlant] = [
        // Tier 1: meadow (minutes)
        .init(id: "daisy", tier: 1, growMin: 10, petal: "#FFFFFF", center: "#F6C945"),
        .init(id: "cornflower", tier: 1, growMin: 15, petal: "#4D7CE0", center: "#2B3F8F"),
        .init(id: "clover", tier: 1, growMin: 20, petal: "#E88AB8", center: "#7BB661"),
        .init(id: "bellflower", tier: 1, growMin: 25, petal: "#8E7CE6", center: "#F3E7A1"),
        .init(id: "poppy", tier: 1, growMin: 30, petal: "#E2412F", center: "#2A1A16"),
        .init(id: "dandelion", tier: 1, growMin: 40, petal: "#FFD43B", center: "#E8A417"),
        .init(id: "forgetmenot", tier: 1, growMin: 45, petal: "#7FC4F2", center: "#FFE066"),
        .init(id: "buttercup", tier: 1, growMin: 60, petal: "#FFE14D", center: "#C99A06"),
        // Tier 2: garden (1.5-3 h)
        .init(id: "tulip", tier: 2, growMin: 90, petal: "#F25C7A", center: "#FFD166"),
        .init(id: "rose", tier: 2, growMin: 100, petal: "#D7263D", center: "#8C1C2B"),
        .init(id: "peony", tier: 2, growMin: 120, petal: "#F7A1C4", center: "#FCE38A"),
        .init(id: "lavender", tier: 2, growMin: 120, petal: "#9B7BD4", center: "#6A4C9C"),
        .init(id: "sunflower", tier: 2, growMin: 150, petal: "#FFC300", center: "#6B3E1D"),
        .init(id: "iris", tier: 2, growMin: 150, petal: "#5E60CE", center: "#FFD60A"),
        .init(id: "lily", tier: 2, growMin: 180, petal: "#FFF3E6", center: "#F08A4B"),
        .init(id: "hyacinth", tier: 2, growMin: 180, petal: "#B185DB", center: "#F1E3FF"),
        // Tier 3: orangery (3-6 h)
        .init(id: "camellia", tier: 3, growMin: 180, petal: "#E5383B", center: "#FFD60A"),
        .init(id: "fuchsia", tier: 3, growMin: 210, petal: "#D81E8C", center: "#6F2DBD"),
        .init(id: "hibiscus", tier: 3, growMin: 240, petal: "#FF5D3A", center: "#B5001F"),
        .init(id: "gardenia", tier: 3, growMin: 240, petal: "#FFFDF2", center: "#EAD27A"),
        .init(id: "passionflower", tier: 3, growMin: 300, petal: "#A06CD5", center: "#3C9D5D"),
        .init(id: "magnolia", tier: 3, growMin: 300, petal: "#F9D5E5", center: "#C9737F"),
        .init(id: "jasmine", tier: 3, growMin: 360, petal: "#FFFFFF", center: "#F4D35E"),
        .init(id: "begonia", tier: 3, growMin: 360, petal: "#FF7F7F", center: "#FFD23F"),
        // Tier 4: tropics (6-10 h)
        .init(id: "orchid", tier: 4, growMin: 360, petal: "#C77DFF", center: "#FFE5EC"),
        .init(id: "strelitzia", tier: 4, growMin: 420, petal: "#FF8C1A", center: "#2D5BD3"),
        .init(id: "lotus", tier: 4, growMin: 480, petal: "#FFB3C6", center: "#FFD166"),
        .init(id: "anthurium", tier: 4, growMin: 480, petal: "#E4002B", center: "#FFF1C1"),
        .init(id: "bromeliad", tier: 4, growMin: 540, petal: "#FF4D6D", center: "#FFB703"),
        .init(id: "plumeria", tier: 4, growMin: 540, petal: "#FFF7E0", center: "#FFC93C"),
        .init(id: "heliconia", tier: 4, growMin: 600, petal: "#F94144", center: "#F9C74F"),
        .init(id: "protea", tier: 4, growMin: 600, petal: "#F497B6", center: "#E9EDC9"),
        // Tier 5: legendary (10-16 h)
        .init(id: "moonflower", tier: 5, growMin: 600, petal: "#E0F0FF", center: "#9FB8FF"),
        .init(id: "starlily", tier: 5, growMin: 660, petal: "#FFE8A3", center: "#FFB000"),
        .init(id: "crystalrose", tier: 5, growMin: 720, petal: "#A8E6FF", center: "#5BC0EB"),
        .init(id: "fernflower", tier: 5, growMin: 720, petal: "#FF6B35", center: "#FFD23F"),
        .init(id: "goldlotus", tier: 5, growMin: 780, petal: "#FFD700", center: "#B8860B"),
        .init(id: "dragonorchid", tier: 5, growMin: 840, petal: "#9B2226", center: "#EE9B00"),
        .init(id: "aurora", tier: 5, growMin: 900, petal: "#7AE7C7", center: "#B388EB"),
        .init(id: "queenofnight", tier: 5, growMin: 960, petal: "#F8F4FF", center: "#4B3F72")
    ]

    static func plant(_ id: String) -> GreenhousePlant? { plants.first { $0.id == id } }
    static func plants(tier: Int) -> [GreenhousePlant] { plants.filter { $0.tier == tier } }
}

// MARK: - Save

struct GreenhousePlot: Codable, Equatable {
    var plant: String? = nil
    var plantedAt: Date? = nil
    var readyAt: Date? = nil
    var watered: Bool = false

    var isEmpty: Bool { plant == nil }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        plant = c.value(.plant, nil)
        plantedAt = c.value(.plantedAt, nil)
        readyAt = c.value(.readyAt, nil)
        watered = c.value(.watered, false)
    }
}

/// `PlayerState.greenhouse` (old saves decode with an empty greenhouse).
struct GreenhouseState: Codable, Equatable {
    var plots: [GreenhousePlot] = []
    /// Plots bought beyond `start_plots`.
    var extraPlots: Int = 0
    /// plant id -> harvests (the herbarium page is complete at the tier's `need`).
    var harvests: [String: Int] = [:]
    var nectar: Int = 0
    var petals: Int = 0
    /// Free seeds: plant id -> count (daily gift, milestones, starter pack).
    var seeds: [String: Int] = [:]
    /// Herbarium milestones (pages) already granted.
    var milestones: [Int] = []
    var dayKey: String = ""
    var adSkipsToday: Int = 0
    var dailyGiftClaimed: Bool = false
    var harvestsTotal: Int = 0
    var visitorsTotal: Int = 0
    var introSeen: Bool = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        plots = c.value(.plots, [])
        extraPlots = c.value(.extraPlots, 0)
        harvests = c.value(.harvests, [:])
        nectar = c.value(.nectar, 0)
        petals = c.value(.petals, 0)
        seeds = c.value(.seeds, [:])
        milestones = c.value(.milestones, [])
        dayKey = c.value(.dayKey, "")
        adSkipsToday = c.value(.adSkipsToday, 0)
        dailyGiftClaimed = c.value(.dailyGiftClaimed, false)
        harvestsTotal = c.value(.harvestsTotal, 0)
        visitorsTotal = c.value(.visitorsTotal, 0)
        introSeen = c.value(.introSeen, false)
    }
}

// MARK: - Config (RC `greenhouse`)

struct GreenhouseTier: Codable, Equatable {
    var seed: Int = 50
    var need: Int = 3
    var nectar: Int = 1
    var petals: Int = 2
    /// Chance of a visiting bug on harvest.
    var visitor: Double = 0
    /// Completed pages of the previous tier that open this tier.
    var unlockPages: Int = 0

    enum CodingKeys: String, CodingKey { case seed, need, nectar, petals, visitor, unlockPages = "unlock_pages" }

    init(seed: Int, need: Int, nectar: Int, petals: Int, visitor: Double, unlockPages: Int) {
        self.seed = seed; self.need = need; self.nectar = nectar; self.petals = petals
        self.visitor = visitor; self.unlockPages = unlockPages
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        seed = c.value(.seed, 50)
        need = c.value(.need, 3)
        nectar = c.value(.nectar, 1)
        petals = c.value(.petals, 2)
        visitor = c.value(.visitor, 0)
        unlockPages = c.value(.unlockPages, 0)
    }
}

struct GreenhousePlotPrice: Codable, Equatable {
    var coins: Int
    var level: Int
}

struct GreenhouseMilestone: Codable, Equatable, Identifiable {
    var pages: Int
    var reward: RewardBundle
    var id: Int { pages }
}

struct GreenhousePetalPack: Codable, Equatable, Identifiable {
    var petals: Int
    var pack: String
    var id: String { pack }
}

struct GreenhouseConfig: Codable, Equatable {
    var enabled: Bool = true
    var minLevel: Int = 18
    var startPlots: Int = 3
    var plots: [GreenhousePlotPrice] = []
    var tiers: [GreenhouseTier] = []
    var growMult: Double = 1
    var petalMult: Double = 1
    var waterCut: Double = 0.2
    var adSkipMin: Int = 60
    var adDailyCap: Int = 3
    var gemMinutesPerGem: Int = 8
    var nectarSkipMin: Int = 60
    var nectarPerSkip: Int = 6
    var nectarPerLife: Int = 15
    var petalPacks: [GreenhousePetalPack] = []
    var dailyGift: Bool = true
    var visitorPool: [WeightedReward] = []
    var milestones: [GreenhouseMilestone] = []
    var grandSkin: String = Greenhouse.grandSkin

    enum CodingKeys: String, CodingKey {
        case enabled, plots, tiers, milestones
        case minLevel = "min_level"
        case startPlots = "start_plots"
        case growMult = "grow_mult"
        case petalMult = "petal_mult"
        case waterCut = "water_cut"
        case adSkipMin = "ad_skip_min"
        case adDailyCap = "ad_daily_cap"
        case gemMinutesPerGem = "gem_minutes_per_gem"
        case nectarSkipMin = "nectar_skip_min"
        case nectarPerSkip = "nectar_per_skip"
        case nectarPerLife = "nectar_per_life"
        case petalPacks = "petal_packs"
        case dailyGift = "daily_gift"
        case visitorPool = "visitor_pool"
        case grandSkin = "grand_skin"
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = c.value(.enabled, true)
        minLevel = c.value(.minLevel, 18)
        startPlots = c.value(.startPlots, 3)
        plots = c.value(.plots, [GreenhousePlotPrice]())
        tiers = c.value(.tiers, [GreenhouseTier]())
        growMult = c.value(.growMult, 1.0)
        petalMult = c.value(.petalMult, 1.0)
        waterCut = c.value(.waterCut, 0.2)
        adSkipMin = c.value(.adSkipMin, 60)
        adDailyCap = c.value(.adDailyCap, 3)
        gemMinutesPerGem = c.value(.gemMinutesPerGem, 8)
        nectarSkipMin = c.value(.nectarSkipMin, 60)
        nectarPerSkip = c.value(.nectarPerSkip, 6)
        nectarPerLife = c.value(.nectarPerLife, 15)
        petalPacks = c.value(.petalPacks, [GreenhousePetalPack]())
        dailyGift = c.value(.dailyGift, true)
        visitorPool = c.value(.visitorPool, [WeightedReward]())
        milestones = c.value(.milestones, [GreenhouseMilestone]())
        grandSkin = c.value(.grandSkin, Greenhouse.grandSkin)
    }

    /// The bundled default (RCFallbacks, generated from tools/remote_config_defaults.json).
    static var fallback: GreenhouseConfig {
        if let data = RCKey.greenhouse.fallback.data(using: .utf8),
           let v = try? JSONDecoder().decode(GreenhouseConfig.self, from: data), !v.tiers.isEmpty {
            return v
        }
        var c = GreenhouseConfig()
        c.tiers = GreenhouseConfig.defaultTiers
        return c
    }

    static let defaultTiers: [GreenhouseTier] = [
        .init(seed: 30, need: 2, nectar: 1, petals: 2, visitor: 0, unlockPages: 0),
        .init(seed: 80, need: 3, nectar: 2, petals: 4, visitor: 0, unlockPages: 5),
        .init(seed: 160, need: 3, nectar: 3, petals: 6, visitor: 0.05, unlockPages: 5),
        .init(seed: 280, need: 3, nectar: 5, petals: 10, visitor: 0.15, unlockPages: 6),
        .init(seed: 500, need: 3, nectar: 8, petals: 16, visitor: 0.35, unlockPages: 6)
    ]

    func tier(_ t: Int) -> GreenhouseTier {
        let list = tiers.isEmpty ? GreenhouseConfig.defaultTiers : tiers
        return list[max(0, min(list.count - 1, t - 1))]
    }

    var maxPlots: Int { startPlots + plots.count }

    /// Milestones sorted by pages (duplicates dropped).
    var ladder: [GreenhouseMilestone] {
        var seen = Set<Int>()
        return milestones.filter { $0.pages > 0 && seen.insert($0.pages).inserted }.sorted { $0.pages < $1.pages }
    }
}

// MARK: - Pure rules (unit-tested, used by the sim's mirror)

enum GreenhouseRules {
    /// Grow time of a plant in seconds (RC multiplier, at least one minute).
    static func growSeconds(_ p: GreenhousePlant, config: GreenhouseConfig) -> TimeInterval {
        max(60, Double(p.growMin) * 60 * max(0.05, config.growMult))
    }

    /// Growth 0...1 of a plot at `now`.
    static func progress(_ plot: GreenhousePlot, now: Date) -> Double {
        guard let a = plot.plantedAt, let b = plot.readyAt, b > a else { return plot.isEmpty ? 0 : 1 }
        return max(0, min(1, now.timeIntervalSince(a) / b.timeIntervalSince(a)))
    }

    /// Stage 1 (sprout) ... 4 (ready): 1 below 1/3, 2 below 2/3, 3 below ready.
    static func stage(_ plot: GreenhousePlot, now: Date) -> Int {
        guard !plot.isEmpty else { return 0 }
        guard let r = plot.readyAt, now < r else { return 4 }
        let p = progress(plot, now: now)
        return p < 1.0 / 3 ? 1 : (p < 2.0 / 3 ? 2 : 3)
    }

    /// Gems to finish now: one per `minutesPerGem` started minutes (at least 1).
    static func gemCost(secondsLeft: TimeInterval, minutesPerGem: Int) -> Int {
        guard secondsLeft > 0 else { return 0 }
        let minutes = Int((secondsLeft / 60).rounded(.up))
        return max(1, Int((Double(minutes) / Double(max(1, minutesPerGem))).rounded(.up)))
    }

    /// Completed herbarium pages per tier.
    static func pages(harvests: [String: Int], config: GreenhouseConfig, tier: Int) -> Int {
        let need = max(1, config.tier(tier).need)
        return GreenhouseCatalog.plants(tier: tier).filter { (harvests[$0.id] ?? 0) >= need }.count
    }

    static func totalPages(harvests: [String: Int], config: GreenhouseConfig) -> Int {
        (1...GreenhouseCatalog.tiers).reduce(0) { $0 + pages(harvests: harvests, config: config, tier: $1) }
    }

    /// Tier `t` is open when the tier before it has `unlock_pages` complete pages (tier 1 always).
    static func isTierOpen(_ t: Int, harvests: [String: Int], config: GreenhouseConfig) -> Bool {
        guard t > 1 else { return true }
        guard isTierOpen(t - 1, harvests: harvests, config: config) else { return false }
        return pages(harvests: harvests, config: config, tier: t - 1) >= config.tier(t).unlockPages
    }
}

// MARK: - Greenhouse

@MainActor
final class Greenhouse: ObservableObject {
    static let shared = Greenhouse()
    /// The 40th page's skin (skins.json, sellable false, never in a product).
    static let grandSkin = "leg_greenhouse_bee"

    let store: SaveStore
    let rc: RemoteConfigService
    private let economyRef: Economy?
    var economy: Economy { economyRef ?? Economy.shared }
    /// Injectable clock (tests / previews).
    var nowOverride: Date? = nil
    var now: Date { nowOverride ?? Date() }
    var random: () -> Double = { Double.random(in: 0..<1) }

    init(store: SaveStore? = nil, rc: RemoteConfigService? = nil, economy: Economy? = nil) {
        self.store = store ?? SaveStore.shared
        self.rc = rc ?? RemoteConfigService.shared
        self.economyRef = economy
    }

    private var cachedConfig: (GreenhouseConfig, Date)?

    var config: GreenhouseConfig {
        if let c = cachedConfig, Date().timeIntervalSince(c.1) < 30 { return c.0 }
        var c = rc.json(.greenhouse, as: GreenhouseConfig.self) ?? .fallback
        if c.tiers.isEmpty { c.tiers = GreenhouseConfig.defaultTiers }
        cachedConfig = (c, Date())
        return c
    }

    func invalidateConfig() { cachedConfig = nil }

    var state: GreenhouseState { store.state.greenhouse }

    // MARK: Unlock

    var isUnlocked: Bool { config.enabled && store.state.maxLevel >= config.minLevel }
    /// Teaser on the home screen a few levels before the unlock.
    var isTeaserVisible: Bool { config.enabled && store.state.maxLevel >= max(1, config.minLevel - 3) }

    var plotCount: Int { min(config.maxPlots, config.startPlots + state.extraPlots) }

    /// Plots as shown: saved plots padded with empty ones up to `plotCount`.
    var plots: [GreenhousePlot] {
        var p = Array(state.plots.prefix(plotCount))
        while p.count < plotCount { p.append(GreenhousePlot()) }
        return p
    }

    /// Price of the next plot (nil when every plot is bought).
    var nextPlot: GreenhousePlotPrice? {
        let i = state.extraPlots
        return i < config.plots.count ? config.plots[i] : nil
    }

    var canBuyPlot: Bool {
        guard isUnlocked, let p = nextPlot else { return false }
        return store.state.maxLevel >= p.level && economy.canAfford(.coins, p.coins)
    }

    @discardableResult
    func buyPlot() -> Bool {
        guard isUnlocked, let p = nextPlot, store.state.maxLevel >= p.level else { return false }
        guard economy.spend(.coins, p.coins, item: "greenhouse_plot_\(state.extraPlots + 1)") else { return false }
        store.update { $0.greenhouse.extraPlots += 1 }
        Analytics.log(name: "greenhouse_plot", params: ["plots": plotCount])
        objectWillChange.send()
        return true
    }

    // MARK: Seeds

    func isTierOpen(_ t: Int) -> Bool { GreenhouseRules.isTierOpen(t, harvests: state.harvests, config: config) }

    func seedPrice(_ p: GreenhousePlant) -> Int { config.tier(p.tier).seed }
    func freeSeeds(_ id: String) -> Int { state.seeds[id] ?? 0 }
    func harvests(_ id: String) -> Int { state.harvests[id] ?? 0 }
    func need(_ p: GreenhousePlant) -> Int { max(1, config.tier(p.tier).need) }
    func isPageDone(_ p: GreenhousePlant) -> Bool { harvests(p.id) >= need(p) }

    /// Plants that can be planted now (open tiers).
    var availablePlants: [GreenhousePlant] { GreenhouseCatalog.plants.filter { isTierOpen($0.tier) } }

    /// Plants a seed in an empty plot: a free seed first, else coins. Returns false when it cannot.
    @discardableResult
    func plant(_ plantId: String, in index: Int) -> Bool {
        rollover()
        guard isUnlocked, index >= 0, index < plotCount, let p = GreenhouseCatalog.plant(plantId),
              isTierOpen(p.tier), plots[index].isEmpty else { return false }
        let free = freeSeeds(plantId) > 0
        if !free {
            guard economy.spend(.coins, seedPrice(p), item: "greenhouse_seed_\(p.id)") else { return false }
        }
        let start = ClockGuard.regenStart(now: now, state: store.state)
        let ready = start.addingTimeInterval(GreenhouseRules.growSeconds(p, config: config))
        let count = plotCount
        store.update { s in
            if free { s.greenhouse.seeds[plantId, default: 0] -= 1 }
            while s.greenhouse.plots.count < count { s.greenhouse.plots.append(GreenhousePlot()) }
            var plot = GreenhousePlot()
            plot.plant = plantId
            plot.plantedAt = start
            plot.readyAt = ready
            s.greenhouse.plots[index] = plot
        }
        Analytics.log(name: "greenhouse_plant", params: ["plant": p.id, "tier": p.tier, "free": free ? 1 : 0])
        DailyTaskHook.report(.greenhouse)
        objectWillChange.send()
        return true
    }

    // MARK: Growth

    func secondsLeft(_ index: Int) -> TimeInterval {
        guard index < plots.count, let r = plots[index].readyAt else { return 0 }
        return max(0, r.timeIntervalSince(now))
    }

    /// Ready to harvest (and the device clock is not behind the high-water mark).
    func isReady(_ index: Int) -> Bool {
        guard index < plots.count, !plots[index].isEmpty else { return false }
        return secondsLeft(index) <= 0 && ClockGuard.isTrusted(now, state: store.state)
    }

    func stage(_ index: Int) -> Int {
        guard index < plots.count else { return 0 }
        return GreenhouseRules.stage(plots[index], now: now)
    }

    var readyCount: Int { (0..<plotCount).filter { isReady($0) }.count }
    var emptyCount: Int { plots.filter { $0.isEmpty }.count }

    /// Earliest moment a growing plant becomes ready (home timer / notification).
    var nextReadyAt: Date? { plots.compactMap { $0.plant == nil ? nil : $0.readyAt }.filter { $0 > now }.min() }

    /// Moves a growing plant's ready time `seconds` earlier (never before `now`).
    private func cut(_ index: Int, seconds: TimeInterval) {
        guard seconds > 0 else { return }
        let n = now
        store.update { s in
            guard index < s.greenhouse.plots.count, let r = s.greenhouse.plots[index].readyAt else { return }
            s.greenhouse.plots[index].readyAt = max(n, r.addingTimeInterval(-seconds))
        }
        objectWillChange.send()
    }

    func canWater(_ index: Int) -> Bool {
        index < plots.count && !plots[index].isEmpty && !plots[index].watered && secondsLeft(index) > 0
    }

    /// Free watering, once per plant: `water_cut` of its whole grow time.
    @discardableResult
    func water(_ index: Int) -> Bool {
        guard canWater(index), let a = plots[index].plantedAt, let r = plots[index].readyAt else { return false }
        store.update { s in s.greenhouse.plots[index].watered = true }
        cut(index, seconds: r.timeIntervalSince(a) * max(0, min(0.9, config.waterCut)))
        Analytics.log(name: "greenhouse_water", params: ["plant": plots[index].plant ?? ""])
        DailyTaskHook.report(.greenhouse)
        return true
    }

    // Ad skip (capped per day, on top of the global rewarded cap).
    private var dayKey: String {
        ClockGuard.effectiveKey(calendarKey: DayKey.key(for: now), lastKey: state.dayKey, now: now, state: store.state)
    }

    func rollover() {
        let n = now
        let key = DayKey.key(for: n)
        ClockGuard.note(n, store: store)
        guard ClockGuard.allowsRollover(from: state.dayKey, to: key, now: n, state: store.state) else { return }
        store.update { s in
            s.greenhouse.dayKey = key
            s.greenhouse.adSkipsToday = 0
            s.greenhouse.dailyGiftClaimed = false
        }
    }

    var adSkipsLeft: Int {
        let used = state.dayKey == dayKey ? state.adSkipsToday : 0
        return max(0, config.adDailyCap - used)
    }

    /// Call after a rewarded video was watched to the end.
    @discardableResult
    func adSkip(_ index: Int) -> Bool {
        rollover()
        guard adSkipsLeft > 0, secondsLeft(index) > 0 else { return false }
        store.update { $0.greenhouse.adSkipsToday += 1 }
        cut(index, seconds: Double(config.adSkipMin) * 60)
        Analytics.log(name: "greenhouse_ad_skip", params: ["plant": plots[index].plant ?? ""])
        return true
    }

    func gemCost(_ index: Int) -> Int { GreenhouseRules.gemCost(secondsLeft: secondsLeft(index), minutesPerGem: config.gemMinutesPerGem) }

    @discardableResult
    func finishWithGems(_ index: Int) -> Bool {
        let cost = gemCost(index)
        let left = secondsLeft(index)
        guard cost > 0, economy.spend(.gems, cost, item: "greenhouse_finish") else { return false }
        cut(index, seconds: secondsLeft(index) + 1)
        Analytics.log(.greenhouseSpeedup(plant: plots[index].plant ?? "", method: "gems", cost: cost,
                                         minutesLeft: Int((left / 60).rounded(.up))))
        return true
    }

    var canNectarSkip: Bool { state.nectar >= max(1, config.nectarPerSkip) }

    @discardableResult
    func nectarSkip(_ index: Int) -> Bool {
        guard canNectarSkip, secondsLeft(index) > 0 else { return false }
        let price = max(1, config.nectarPerSkip)
        let left = secondsLeft(index)
        store.update { $0.greenhouse.nectar -= price }
        cut(index, seconds: Double(config.nectarSkipMin) * 60)
        Analytics.log(.greenhouseSpeedup(plant: plots[index].plant ?? "", method: "nectar", cost: price,
                                         minutesLeft: Int((left / 60).rounded(.up))))
        return true
    }

    // MARK: Harvest

    struct Harvest: Equatable {
        var plant: String
        var nectar: Int
        var petals: Int
        var pageCompleted: Bool
        var visitor: WeightedReward?
        var milestones: [GreenhouseMilestone]
    }

    /// Harvests a ready plot. Idempotent: the plot is emptied in the same save that counts the harvest,
    /// so a second call (double tap, relaunch) returns nil and grants nothing.
    @discardableResult
    func harvest(_ index: Int) -> Harvest? {
        guard isReady(index), let id = plots[index].plant, let p = GreenhouseCatalog.plant(id) else { return nil }
        let cfg = config
        let t = cfg.tier(p.tier)
        let before = harvests(id)
        let nectar = max(0, t.nectar)
        let petals = max(0, Int((Double(t.petals) * max(0, cfg.petalMult)).rounded()))
        let visitor: WeightedReward? = (t.visitor > 0 && random() < t.visitor)
            ? WeightedPick.index(cfg.visitorPool, unit: random()).map { cfg.visitorPool[$0] } : nil
        var took = false
        store.update { s in
            guard index < s.greenhouse.plots.count, s.greenhouse.plots[index].plant == id else { return }
            s.greenhouse.plots[index] = GreenhousePlot()
            s.greenhouse.harvests[id, default: 0] += 1
            s.greenhouse.harvestsTotal += 1
            s.greenhouse.nectar += nectar
            s.greenhouse.petals += petals
            if visitor != nil { s.greenhouse.visitorsTotal += 1 }
            took = true
        }
        guard took else { return nil }
        if let v = visitor { economy.grant(v.reward, source: .museum) }
        let page = before < t.need && before + 1 >= t.need
        let ms = grantMilestones()
        Analytics.log(name: "greenhouse_harvest", params: ["plant": id, "tier": p.tier, "page": page ? 1 : 0,
                                                           "visitor": visitor == nil ? 0 : 1, "nectar": nectar,
                                                           "petals": petals, "pages_done": pagesDone])
        DailyTaskHook.report(.greenhouse)
        objectWillChange.send()
        return Harvest(plant: id, nectar: nectar, petals: petals, pageCompleted: page, visitor: visitor, milestones: ms)
    }

    // MARK: Herbarium

    var pagesDone: Int { GreenhouseRules.totalPages(harvests: state.harvests, config: config) }
    var pagesTotal: Int { GreenhouseCatalog.plants.count }

    var nextMilestone: GreenhouseMilestone? { config.ladder.first { !state.milestones.contains($0.pages) } }

    /// Grants every reached milestone not granted yet (saved first, then granted: never twice).
    @discardableResult
    func grantMilestones() -> [GreenhouseMilestone] {
        let pages = pagesDone
        let due = config.ladder.filter { $0.pages <= pages && !state.milestones.contains($0.pages) }
        guard !due.isEmpty else { return [] }
        store.update { s in
            for m in due where !s.greenhouse.milestones.contains(m.pages) { s.greenhouse.milestones.append(m.pages) }
        }
        for m in due {
            economy.grant(m.reward, source: .museum)
            Analytics.log(name: "greenhouse_milestone", params: ["pages": m.pages])
        }
        return due
    }

    // MARK: Nectar & petals

    var canNectarLife: Bool {
        state.nectar >= max(1, config.nectarPerLife) && economy.lives < economy.maxLives
    }

    @discardableResult
    func nectarToLife() -> Bool {
        guard canNectarLife else { return false }
        let price = max(1, config.nectarPerLife)
        store.update { $0.greenhouse.nectar -= price }
        economy.earn(.lives, 1, source: .museum)
        Analytics.log(.greenhouseNectarLife(cost: price))
        objectWillChange.send()
        return true
    }

    @discardableResult
    func exchangePetals(_ offer: GreenhousePetalPack) -> Bool {
        guard offer.petals > 0, state.petals >= offer.petals, PackType(rawValue: offer.pack) != nil else { return false }
        store.update { $0.greenhouse.petals -= offer.petals }
        var bundle = RewardBundle()
        bundle.packs = [offer.pack: 1]
        economy.grant(bundle, source: .museum)
        Analytics.log(name: "greenhouse_petals", params: ["pack": offer.pack])
        objectWillChange.send()
        return true
    }

    // MARK: Daily gift

    var dailyGiftAvailable: Bool {
        guard isUnlocked, config.dailyGift else { return false }
        return state.dayKey != dayKey || !state.dailyGiftClaimed
    }

    /// The free seed of the day: a plant of the highest open tier whose page is not complete (else tier 1).
    func dailyGiftPlant() -> GreenhousePlant? {
        let open = (1...GreenhouseCatalog.tiers).filter { isTierOpen($0) }
        for t in open.reversed() {
            let todo = GreenhouseCatalog.plants(tier: t).filter { !isPageDone($0) }
            if !todo.isEmpty {
                let i = min(todo.count - 1, Int(random() * Double(todo.count)))
                return todo[i]
            }
        }
        return GreenhouseCatalog.plants(tier: 1).first
    }

    @discardableResult
    func claimDailyGift() -> GreenhousePlant? {
        rollover()
        guard dailyGiftAvailable, let p = dailyGiftPlant() else { return nil }
        store.update { s in
            s.greenhouse.dailyGiftClaimed = true
            s.greenhouse.seeds[p.id, default: 0] += 1
        }
        Analytics.log(name: "greenhouse_daily_gift", params: ["plant": p.id])
        DailyTaskHook.report(.greenhouse)
        objectWillChange.send()
        return p
    }

    // MARK: Gardener's kit (IAP greenhouse_kit)

    /// The kit's seeds as granted: a seed of a tier that is not open yet becomes a seed of the highest open tier
    /// (plants whose herbarium page is not complete first), so every seed can be planted right away.
    /// Same number of seeds; deterministic (no re-roll on restore).
    func kitSeeds(_ seeds: [String: Int]) -> [String: Int] {
        let top = (1...GreenhouseCatalog.tiers).last { isTierOpen($0) } ?? 1
        let pool = GreenhouseCatalog.plants(tier: top)
        let todo = pool.filter { !isPageDone($0) }
        let candidates = todo.isEmpty ? pool : todo
        var out: [String: Int] = [:]
        var next = 0
        for id in seeds.keys.sorted() {
            let n = max(0, seeds[id] ?? 0)
            guard n > 0, let p = GreenhouseCatalog.plant(id) else { continue }
            if isTierOpen(p.tier) {
                out[id, default: 0] += n
                continue
            }
            for _ in 0..<n where !candidates.isEmpty {
                out[candidates[next % candidates.count].id, default: 0] += 1
                next += 1
            }
        }
        return out
    }

    func markIntroSeen() {
        guard !state.introSeen else { return }
        store.update { $0.greenhouse.introSeen = true }
    }

    /// Home badge: something to harvest, a gift, or an empty plot with coins for a seed.
    var hasAction: Bool {
        guard isUnlocked else { return false }
        if readyCount > 0 || dailyGiftAvailable || !state.introSeen { return true }
        return emptyCount > 0 && economy.coins >= config.tier(1).seed * 3
    }
}
