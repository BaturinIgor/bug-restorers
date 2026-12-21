//
//  LiveEventsMerge.swift
//  GameCore
//
//  "Restorer's Workshop" (type `merge`, docs/12 part 12 Г, art 300-309): a 7x9 workbench. Four generators
//  (paint / frame / glass / clock) each spawn a tier-1 item of their chain for 1 gear (event-local token,
//  `EventProgress.tokens`); dragging an item onto the same item makes the next tier (6 tiers, tier 6 is the
//  finished masterpiece item). Three visible orders ask for specific items; delivering one removes them from the
//  board and gives coins + event points (`EventProgress.progress`). Point milestones are the tiers
//  (`merge_k`); the last one gives the spring caterpillar skin (won by play only, never sold).
//  Everything is deterministic: spawns go to the first empty cell, orders come from a seeded table. A fresh
//  workbench starts with 9 tier-1 items (`MergeEngine.starterItems`, four mergeable pairs).
//  Numbers: 3 gears per win + 10 at the start; an item of tier t costs 2^(t-1) gears; an order is worth
//  2 points per gear of its items. The goal (640 points) takes ~320 gears with tidy play (tests: ~105 wins),
//  i.e. day 10-12 at 10 wins/day of the 14-day event. Orders after the goal keep giving coins.
//  Gem pack: 20 gears for 50 gems, max 5 per event (like dig / board); no App Store product, no finish offer.
//

import Foundation

// MARK: - Saved state

struct MergeProgress: Codable, Equatable {
    /// Item code per cell (index y * width + x): 0 = empty, else `MergeItem.code`.
    var cells: [Int] = []
    /// Order indices shown in the order slots (`MergeRules.order(_:seed:)`).
    var orders: [Int] = []
    /// Index of the next order to show.
    var nextOrder: Int = 0
    var delivered: Int = 0
    /// Gears spent on generators (analytics, tests).
    var spawns: Int = 0
    /// Event points earned (not capped at the goal).
    var points: Int = 0

    func item(at cell: Int) -> MergeItem? {
        cell >= 0 && cell < cells.count ? MergeItem(code: cells[cell]) : nil
    }
}

extension MergeProgress {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cells = c.value(.cells, [])
        orders = c.value(.orders, [])
        nextOrder = c.value(.nextOrder, 0)
        delivered = c.value(.delivered, 0)
        spawns = c.value(.spawns, 0)
        points = c.value(.points, 0)
    }
}

// MARK: - Items & orders

enum MergeChain: Int, CaseIterable {
    case paint, frame, glass, clock

    var key: String {
        switch self {
        case .paint: return "paint"
        case .frame: return "frame"
        case .glass: return "glass"
        case .clock: return "clock"
        }
    }

    /// Item art of `tier` (merge_paint_1 ... merge_clock_6).
    func art(_ tier: Int) -> String { "merge_\(key)_\(tier)" }
    var generatorArt: String { "merge_gen_\(key)" }
    var titleKey: String { "merge.chain.\(key)" }
}

struct MergeItem: Equatable, Hashable {
    var chain: MergeChain
    var tier: Int

    init(chain: MergeChain, tier: Int) {
        self.chain = chain
        self.tier = tier
    }

    init?(code: Int) {
        guard code > 0, let ch = MergeChain(rawValue: code / 10 - 1) else { return nil }
        let t = code % 10
        guard t >= 1, t <= MergeRules.maxTier else { return nil }
        chain = ch
        tier = t
    }

    var code: Int { (chain.rawValue + 1) * 10 + tier }
    var art: String { chain.art(tier) }
    /// Tier-1 items needed to build it (= gears).
    var value: Int { 1 << max(0, tier - 1) }
}

struct MergeOrder: Equatable {
    var index: Int
    var items: [MergeItem]
    var value: Int { items.reduce(0) { $0 + $1.value } }
    var points: Int { value * MergeRules.pointsPerValue }
    var coins: Int { value * MergeRules.coinsPerValue }
}

enum MergeRules {
    static let width = 7
    static let height = 9
    static var cellCount: Int { width * height }
    static let maxTier = 6
    static let orderSlots = 3
    static let pointsPerValue = 2
    static let coinsPerValue = 3
    static let springTheme = "spring"
    static let springTitleKey = "event.theme.spring"
    /// Grand prize of the last milestone (skins.json, sellable false).
    static let grandSkin = "leg_spring_caterpillar"
    /// Point thresholds of the milestones; the last one is the goal.
    static let milestones = [20, 50, 90, 140, 200, 260, 330, 400, 470, 540, 600, 640]
    static var goal: Int { milestones.last ?? 1 }

    /// Order tiers per round of 6 orders (the last round repeats). Two-item orders use two chains.
    static let orderTable: [[[Int]]] = [
        [[2], [2], [3], [2, 2], [3], [3]],
        [[3], [4], [3, 2], [4], [3, 3], [4]],
        [[4], [5], [4, 3], [5], [4, 4], [5]],
        [[5], [5, 4], [6], [5], [5, 5], [6]],
        [[6], [5, 4], [6], [5, 5], [6], [6, 5]]
    ]

    static func gearsPerWin(_ e: LiveEventDef) -> Int { max(1, e.int("gears_per_win", 3)) }
    static func startGears(_ e: LiveEventDef) -> Int { max(0, e.int("start_gears", 10)) }
    static func packSize(_ e: LiveEventDef) -> Int { max(1, e.int("pack_gears", 20)) }
    static func packGems(_ e: LiveEventDef) -> Int { max(1, e.int("pack_gems", 50)) }
    static func packLimit(_ e: LiveEventDef) -> Int { max(0, e.int("pack_limit", 5)) }
    static func seedKey(_ e: LiveEventDef) -> String { e.string("layout_seed") ?? "workshop" }

    /// Order number `k` (0-based), the same for everyone with the same seed.
    static func order(_ k: Int, seed: String = "workshop") -> MergeOrder {
        let idx = max(0, k)
        let round = orderTable[min(idx / 6, orderTable.count - 1)]
        let tiers = round[idx % 6]
        let all = MergeChain.allCases
        let c = Int(RaceBots.fnv1a("merge|\(seed)|\(idx)") % UInt64(all.count))
        var items = [MergeItem(chain: all[c], tier: tiers[0])]
        if tiers.count > 1 {
            let c2 = (c + 1 + Int(RaceBots.fnv1a("merge|\(seed)|\(idx)|b") % UInt64(all.count - 1))) % all.count
            items.append(MergeItem(chain: all[c2], tier: tiers[1]))
        }
        return MergeOrder(index: idx, items: items)
    }

    /// Economy reward of milestone `k` (1-based).
    static func milestoneReward(_ k: Int) -> RewardBundle {
        if k >= milestones.count { return RewardBundle.pack(.gold) + .gems(20) + .skin(grandSkin) }
        switch k {
        case 1: return .coins(100)
        case 2: return .booster(.magnifier, 1)
        case 3: return .pack(.common)
        case 4: return .gems(5)
        case 5: return .coins(250)
        case 6: return .pack(.rare)
        case 7: return .booster(.ladybug, 1)
        case 8: return .gems(10)
        case 9: return RewardBundle.coins(400) + .booster(.magnifier, 2)
        case 10: return RewardBundle.pack(.rare) + .gems(10)
        default: return RewardBundle.pack(.common) + .coins(300)
        }
    }
}

/// Result of dragging an item onto a cell.
enum MergeMoveResult: Equatable {
    case merged(MergeItem)
    case moved
    case swapped
    case none
}

/// Pure board rules (no economy): used by LiveEvents and the tests.
enum MergeEngine {
    static func normalized(_ s: MergeProgress, seed: String) -> MergeProgress {
        var out = s
        if out.cells.count != MergeRules.cellCount {
            var cells = Array(out.cells.prefix(MergeRules.cellCount))
            cells += Array(repeating: 0, count: MergeRules.cellCount - cells.count)
            out.cells = cells
        }
        while out.orders.count < MergeRules.orderSlots {
            out.orders.append(out.nextOrder)
            out.nextOrder += 1
        }
        return out
    }

    /// Tier-1 items already on a fresh workbench (review round 8: an empty 7x9 board looked unfinished): four
    /// mergeable pairs + one spare paint in the middle rows. Row 0 stays free, so the first generator taps
    /// fill cells 0, 1, 2 ... as before.
    static let starterItems: [(cell: Int, chain: MergeChain)] = [
        (15, .paint), (23, .paint), (19, .frame), (25, .frame),
        (29, .glass), (37, .glass), (33, .clock), (45, .clock), (47, .paint)
    ]

    /// A fresh workbench: `normalized` plus the starter items (free: they do not count as spawns).
    static func fresh(seed: String) -> MergeProgress {
        var s = normalized(MergeProgress(), seed: seed)
        for (cell, chain) in starterItems where cell < s.cells.count {
            s.cells[cell] = MergeItem(chain: chain, tier: 1).code
        }
        return s
    }

    static func firstEmpty(_ s: MergeProgress) -> Int? { s.cells.firstIndex(of: 0) }

    /// Puts a tier-1 item of `chain` on the first empty cell. Nil when the board is full.
    static func spawn(_ chain: MergeChain, state s: inout MergeProgress) -> Int? {
        guard let cell = firstEmpty(s) else { return nil }
        s.cells[cell] = MergeItem(chain: chain, tier: 1).code
        s.spawns += 1
        return cell
    }

    /// Drags the item of `from` onto `to`: same item (below the top tier) merges into the next tier,
    /// an empty cell takes the item, anything else swaps.
    static func move(from: Int, to: Int, state s: inout MergeProgress) -> MergeMoveResult {
        let n = s.cells.count
        guard from != to, from >= 0, to >= 0, from < n, to < n, let a = MergeItem(code: s.cells[from]) else { return .none }
        guard let b = MergeItem(code: s.cells[to]) else {
            s.cells[to] = s.cells[from]
            s.cells[from] = 0
            return .moved
        }
        if a == b && a.tier < MergeRules.maxTier {
            let up = MergeItem(chain: a.chain, tier: a.tier + 1)
            s.cells[to] = up.code
            s.cells[from] = 0
            return .merged(up)
        }
        s.cells.swapAt(from, to)
        return .swapped
    }

    /// Cells holding the items of `order` (one cell per item), or nil when something is missing.
    static func cellsFor(_ order: MergeOrder, in s: MergeProgress) -> [Int]? {
        var used: [Int] = []
        for item in order.items {
            guard let c = s.cells.indices.first(where: { !used.contains($0) && s.cells[$0] == item.code }) else { return nil }
            used.append(c)
        }
        return used
    }

    /// Removes the items of the order in `slot` and shows the next order there. Nil when not deliverable.
    static func deliver(slot: Int, state s: inout MergeProgress, seed: String) -> MergeOrder? {
        guard slot >= 0, slot < s.orders.count else { return nil }
        let order = MergeRules.order(s.orders[slot], seed: seed)
        guard let cells = cellsFor(order, in: s) else { return nil }
        for c in cells { s.cells[c] = 0 }
        s.orders[slot] = s.nextOrder
        s.nextOrder += 1
        s.delivered += 1
        s.points += order.points
        return order
    }
}

/// What a delivered order gave (toast / animation).
struct MergeDelivery: Equatable {
    var order: MergeOrder
    var coins: Int
    var points: Int
    /// Milestone rewards granted by these points.
    var milestoneRewards: RewardBundle
}

// MARK: - LiveEvents: merge

extension LiveEvents {
    func mergeState(_ e: LiveEventDef) -> MergeProgress {
        let seed = MergeRules.seedKey(e)
        guard let saved = progress(for: e).merge else { return MergeEngine.fresh(seed: seed) }
        return MergeEngine.normalized(saved, seed: seed)
    }

    func mergeOrders(_ e: LiveEventDef) -> [MergeOrder] {
        let seed = MergeRules.seedKey(e)
        return mergeState(e).orders.map { MergeRules.order($0, seed: seed) }
    }

    func mergeTiers(_ e: LiveEventDef) -> [EventTier] {
        MergeRules.milestones.enumerated().map { i, threshold in
            EventTier(id: "merge_\(i + 1)", threshold: threshold, reward: MergeRules.milestoneReward(i + 1), track: "main")
        }
    }

    private func canMerge(_ e: LiveEventDef) -> Bool { e.kind == .merge && e.isActive(at: now) }

    /// Tap on a generator: 1 gear -> a tier-1 item of `chain`. Nil without gears or when the board is full
    /// (no gear is spent then).
    func mergeSpawn(_ e: LiveEventDef, chain: MergeChain) -> Int? {
        guard canMerge(e), eventTokenCount(e) >= 1 else { return nil }
        startTokenEvent(e)
        var s = mergeState(e)
        guard let cell = MergeEngine.spawn(chain, state: &s) else { return nil }
        let updated = s
        mutate(e) { q in
            q.merge = updated
            q.tokens -= 1
        }
        DailyTaskHook.report(.eventPlay)
        return cell
    }

    /// Drag `from` onto `to` (free).
    @discardableResult
    func mergeMove(_ e: LiveEventDef, from: Int, to: Int) -> MergeMoveResult {
        guard canMerge(e) else { return .none }
        var s = mergeState(e)
        let result = MergeEngine.move(from: from, to: to, state: &s)
        if result != .none {
            let updated = s
            mutate(e) { $0.merge = updated }
        }
        if case .merged(let item) = result, item.tier == MergeRules.maxTier {
            Analytics.log(.eventReward(eventId: e.id, tier: "masterpiece", reward: item.chain.key))
        }
        return result
    }

    /// True when the order in `slot` can be delivered now.
    func mergeCanDeliver(_ e: LiveEventDef, slot: Int) -> Bool {
        let s = mergeState(e)
        guard slot >= 0, slot < s.orders.count else { return false }
        return MergeEngine.cellsFor(MergeRules.order(s.orders[slot], seed: MergeRules.seedKey(e)), in: s) != nil
    }

    /// Delivers the order in `slot`: coins at once, points advance the milestones.
    func mergeDeliver(_ e: LiveEventDef, slot: Int) -> MergeDelivery? {
        guard canMerge(e) else { return nil }
        startTokenEvent(e)
        var s = mergeState(e)
        guard let order = MergeEngine.deliver(slot: slot, state: &s, seed: MergeRules.seedKey(e)) else { return nil }
        let updated = s
        mutate(e) { $0.merge = updated }
        economy.earn(.coins, order.coins, source: .event)
        Analytics.log(.mergeOrderDelivered(eventId: e.id, orderIndex: order.index, items: order.items.count,
                                           coins: order.coins, points: order.points))
        let update = advance(e, by: order.points)
        return MergeDelivery(order: order, coins: order.coins, points: order.points,
                             milestoneRewards: update?.rewards ?? .empty)
    }
}
