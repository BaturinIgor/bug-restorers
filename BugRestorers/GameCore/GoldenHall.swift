//
//  GoldenHall.swift
//  GameCore
//
//  docs/10 4.6: the Golden Hall wing behind the lobby's golden doors. Opens free at 12 gold frames
//  (RC golden_hall.gold_frames_required); teaser from level 18. 6 decor tasks paid with blestki or gems,
//  2 variants each; 12 painting slots; a pedestal for a legendary / mythic skin; special visitors after
//  tasks 2, 4, 6; the whole hall gives a gold pack and the "golden_keeper" title; 3 expansions later.
//

import Foundation
import Combine

struct GoldenTask: Equatable, Identifiable {
    let index: Int
    let titleKey: String
    let blestki: Int
    let gems: Int
    let done: Bool
    let variant: Int?
    var id: Int { index }
}

@MainActor
final class GoldenHall: ObservableObject {
    static let shared = GoldenHall()

    private let store: SaveStore
    private let rc: RemoteConfigService
    private let economyRef: Economy?
    private var economy: Economy { economyRef ?? Economy.shared }
    private var cancellables = Set<AnyCancellable>()

    init(store: SaveStore? = nil, rc: RemoteConfigService? = nil, economy: Economy? = nil) {
        self.store = store ?? SaveStore.shared
        self.rc = rc ?? RemoteConfigService.shared
        self.economyRef = economy
        self.store.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    private var cfg: RCObject { rc.object(.goldenHall) }
    private var enabled: Bool { cfg.bool("enabled", true) }

    var isTeaserVisible: Bool { enabled && FeatureGate.shared.isRevealed(.goldenHallTeaser) }

    var progress: (have: Int, need: Int) { (Museum.shared.goldFrameCount, max(1, cfg.int("gold_frames_required", 12))) }

    var isUnlocked: Bool { enabled && (store.state.goldenHall.opened || progress.have >= progress.need) }

    /// Opens the hall once the gold frames are there (logs golden_hall_open). Called after wins.
    func checkOpen() {
        guard enabled, !store.state.goldenHall.opened, progress.have >= progress.need else { return }
        store.update { s in
            s.goldenHall.opened = true
            s.goldenHall.openedAt = Date()
        }
        Analytics.log(.goldenHallOpen(daysSinceInstall: store.state.daysSinceInstall(), goldFrames: progress.have))
    }

    var tasks: [GoldenTask] {
        let bl = cfg.ints("tasks_blestki")
        let gm = cfg.ints("tasks_gems")
        let titles = MuseumContent.shared.file?.goldenHall ?? []
        let n = max(bl.count, gm.count)
        let done = store.state.goldenHall.tasks
        return (0..<n).map { i in
            GoldenTask(index: i, titleKey: i < titles.count ? titles[i].titleKey : "golden.task.\(i)",
                       blestki: i < bl.count ? bl[i] : 0, gems: i < gm.count ? gm[i] : 0,
                       done: done[i] != nil, variant: done[i])
        }
    }

    @discardableResult
    func buy(taskIndex: Int, variant: Int, currency: PayCurrency) -> Bool {
        guard isUnlocked, let t = tasks.first(where: { $0.index == taskIndex }), !t.done else { return false }
        let price: Int
        switch currency {
        case .gems:
            price = t.gems
            guard price > 0, economy.spend(.gems, price, item: "golden_\(taskIndex)") else { return false }
        case .blestki:
            price = t.blestki
            guard price > 0, economy.spendBlestki(price, item: "golden_\(taskIndex)") else { return false }
        }
        store.update { $0.goldenHall.tasks[taskIndex] = max(0, min(1, variant)) }
        Analytics.log(.goldenHallTask(task: taskIndex + 1, currency: currency.rawValue, price: price))
        Analytics.log(.cosmeticBought(item: "golden_task_\(taskIndex + 1)", kind: "golden_task", rarity: SkinRarity.legendary.rawValue,
                                      currency: currency.rawValue, price: price))
        if isComplete && !store.state.goldenHall.completeRewardClaimed {
            store.update { $0.goldenHall.completeRewardClaimed = true }
            let reward = cfg.decode("complete_reward", as: RewardBundle.self) ?? RewardBundle.pack(.gold)
            economy.grant(reward, source: .museum)
        }
        if store === SaveStore.shared { Story.goldenHall(.taskDone) }
        return true
    }

    func setVariant(taskIndex: Int, variant: Int) {
        guard store.state.goldenHall.tasks[taskIndex] != nil else { return }
        store.update { $0.goldenHall.tasks[taskIndex] = max(0, min(1, variant)) }
    }

    /// 12 painting slots: the player's choice, else the latest gold-framed paintings.
    var slots: [String] {
        let n = max(1, cfg.int("slots", 12))
        let gold = store.state.completedPaintings.reversed().filter { Museum.shared.frameTier(paintingId: $0) == .gold }
        var chosen = store.state.goldenHall.slots
        if chosen.count < n { chosen += Array(repeating: "", count: n - chosen.count) }
        var fill = gold.filter { !chosen.contains($0) }.makeIterator()
        return chosen.prefix(n).map { $0.isEmpty ? (fill.next() ?? "") : $0 }
    }

    func setSlot(_ i: Int, paintingId: String) {
        let n = max(1, cfg.int("slots", 12))
        guard i >= 0, i < n, Museum.shared.frameTier(paintingId: paintingId) == .gold else { return }
        store.update { s in
            if s.goldenHall.slots.count < n { s.goldenHall.slots += Array(repeating: "", count: n - s.goldenHall.slots.count) }
            s.goldenHall.slots[i] = paintingId
        }
    }

    var pedestalSkinId: String? {
        get { store.state.goldenHall.pedestalSkinId }
        set {
            guard let id = newValue else { store.update { $0.goldenHall.pedestalSkinId = nil }; return }
            guard let def = SkinCatalog.skin(id), def.rarity >= .legendary, economy.ownsSkin(id) else { return }
            store.update { $0.goldenHall.pedestalSkinId = id }
        }
    }

    var isComplete: Bool { let t = tasks; return !t.isEmpty && t.allSatisfy(\.done) }

    /// Special visitors after tasks 2, 4 and 6 (guide, aristocrat, artist).
    var specialVisitors: [String] {
        let done = store.state.goldenHall.tasks
        var out: [String] = []
        if done[1] != nil { out.append("guide") }
        if done[3] != nil { out.append("aristocrat") }
        if done[5] != nil { out.append("artist") }
        if economy.ownsSkin("myth_leonardo_2027") { out.append("leonardo") }
        return out
    }

    var expansionPrices: (blestki: [Int], gems: [Int]) {
        let e = cfg.object("expansion_prices")
        return (e.ints("blestki"), e.ints("gems"))
    }
}

// MARK: - Display names (impl_ui_v2_requests 4)

extension GoldenHall {
    /// Localized Golden Hall task title: museum.json `golden_hall[].title_key` (= "golden.task.<key>").
    func taskTitle(_ task: GoldenTask) -> String {
        CoreLocale.text(task.titleKey, fallback: fallbackTitle(task.index))
    }

    private func fallbackTitle(_ index: Int) -> String {
        String(format: CoreLocale.text("golden.task_n", fallback: "Task %d"), index + 1)
    }
}
