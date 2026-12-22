//
//  Museum.swift
//  GameCore
//
//  docs/09 1.2 "Мой музей" + docs/10 2.5: museum stars (= stars won on campaign levels, +1 on a boss's first
//  win) pay for repair tasks room by room; each task has 2 free decor variants, "luxury" for coins
//  (250 + 3 x level) and in 3 tasks per room "premium" for 59 gems. Rooms open with their level range.
//  Frames of paintings follow their 4 fragments' stars. Cash desk: 1 coin per visitor per hour, <= 30 a day.
//  Content (task names, templates, colours): Resources/museum.json (tools/museum_content.py).
//

import Foundation
import Combine

enum DecorVariant: String, Codable, CaseIterable {
    case free1, free2, luxury, premium
    var isFree: Bool { self == .free1 || self == .free2 }
}

enum FrameTier: String {
    case none, wood, silver, gold
}

struct MuseumTask: Equatable, Identifiable {
    let roomId: String
    /// 0-based among the room's paid tasks; the lobby intro task is -1.
    let index: Int
    let titleKey: String
    let stars: Int
    let isIntro: Bool
    let hasPremium: Bool
    let template: String
    var id: String { "\(roomId):\(index)" }
}

/// One hall patch just restored by a task (home plays its reveal, then sets `Museum.lastRevealed` back to nil).
struct MuseumReveal: Equatable {
    let roomId: String
    /// 0-based task index = patch index in the hall's reveal order.
    let index: Int
    /// Tasks (= patches) in the hall.
    let total: Int
    let at: Date
}

struct MuseumRoomDef: Equatable {
    let id: String
    let nameKey: String
    let stars: Int
    let taskCosts: [Int]
    let introFree: Bool
    let levels: ClosedRange<Int>
    let paintingHall: String?
}

struct DecorOption: Equatable {
    let variant: DecorVariant
    let template: String
    let params: [String: String]
}

// MARK: - Content (museum.json + RC)

struct MuseumFile: Codable {
    struct Variant: Codable { var template: String; var params: [String: String] }
    struct Task: Codable {
        var key: String
        var titleKey: String
        var variants: [String: Variant]
        enum CodingKeys: String, CodingKey { case key, variants; case titleKey = "title_key" }
    }
    struct Room: Codable {
        var id: String
        var nameKey: String
        var levels: [Int]
        var paintingHall: String?
        var palette: [String: String]
        var tasks: [Task]
        enum CodingKeys: String, CodingKey {
            case id, levels, palette, tasks
            case nameKey = "name_key"
            case paintingHall = "painting_hall"
        }
    }
    struct GoldenTaskDef: Codable {
        var index: Int
        var key: String
        var titleKey: String
        var variants: [Variant]
        enum CodingKeys: String, CodingKey { case index, key, variants; case titleKey = "title_key" }
    }
    struct Gift: Codable { var id: String; var template: String; var params: [String: String] }
    var rooms: [Room]
    var goldenHall: [GoldenTaskDef]
    var decorGifts: [Gift]
    enum CodingKeys: String, CodingKey {
        case rooms
        case goldenHall = "golden_hall"
        case decorGifts = "decor_gifts"
    }
}

/// Parsed museum content; star budgets come from RC `museum_rooms` / `museum_task_weights`.
@MainActor
final class MuseumContent {
    static let shared = MuseumContent()

    private(set) var file: MuseumFile?

    init(bundle: Bundle = .main) {
        if let url = bundle.url(forResource: "museum", withExtension: "json"), let data = try? Data(contentsOf: url) {
            file = try? JSONDecoder().decode(MuseumFile.self, from: data)
        }
    }

    /// Room definitions in order (RC `museum_rooms` decides budgets and order; museum.json the content).
    var rooms: [MuseumRoomDef] {
        let rc = RemoteConfigService.shared
        let weights = rc.json(.museumTaskWeights, as: [Double].self) ?? [0.08, 0.10, 0.11, 0.12, 0.13, 0.14, 0.15, 0.17]
        let list = rc.array(.museumRooms).compactMap { $0 as? RCObject }
        let byId = Dictionary((file?.rooms ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var out: [MuseumRoomDef] = []
        for r in list {
            let id = r.string("id", "")
            guard !id.isEmpty else { continue }
            let content = byId[id]
            let stars = max(1, r.int("stars", 65))
            let taskCount = r.int("tasks", content?.tasks.count ?? 8)
            var costs = r.ints("task_costs")
            if costs.isEmpty {
                costs = (0..<taskCount).map { i in
                    let w = i < weights.count ? weights[i] : 1.0 / Double(max(1, taskCount))
                    return max(1, Int((Double(stars) * w).rounded()))
                }
            }
            let lv = content?.levels ?? [1, 1]
            out.append(MuseumRoomDef(id: id, nameKey: content?.nameKey ?? "museum.room.\(id)", stars: stars,
                                     taskCosts: costs, introFree: r.bool("intro_free", false),
                                     levels: (lv.first ?? 1)...max(lv.first ?? 1, lv.last ?? 1),
                                     paintingHall: content?.paintingHall))
        }
        return out
    }

    func taskContent(roomId: String, index: Int) -> MuseumFile.Task? {
        let cid = contentRoomId(roomId)
        guard let room = file?.rooms.first(where: { $0.id == cid }), index >= 0, index < room.tasks.count else { return nil }
        return room.tasks[index]
    }

    func palette(roomId: String) -> [String: String] {
        let cid = contentRoomId(roomId)
        return file?.rooms.first { $0.id == cid }?.palette ?? [:]
    }

    // MARK: Wings past the bundled rooms (docs/10 5.3: every +50 levels a wing of 2 rooms; 81 and 68 stars were not finishable on pace)

    /// RC `museum_wing` (round 14: 68 -> 56 stars a room = 2.24 stars a level; 68 was 2.72, more than the
    /// average player earns, so the wings never finished on pace). Clamped: 10...500 levels, 8...400 stars.
    static var wingLevels: Int {
        max(10, min(500, RemoteConfigService.shared.object(.museumWing).int("levels", 50)))
    }
    static var wingRoomStars: Int {
        max(8, min(400, RemoteConfigService.shared.object(.museumWing).int("room_stars", 56)))
    }

    /// "wing<k>_a" / "wing<k>_b" reuse the tasks and palette of a bundled room (the lobby excluded), in turn.
    func contentRoomId(_ roomId: String) -> String {
        guard roomId.hasPrefix("wing"), let rooms = file?.rooms, rooms.count > 1 else { return roomId }
        let parts = roomId.dropFirst(4).split(separator: "_")
        guard parts.count == 2, let k = Int(parts[0]), k >= 1 else { return roomId }
        let j = 2 * (k - 1) + (parts[1] == "b" ? 1 : 0)
        return rooms[1 + j % (rooms.count - 1)].id
    }

    /// Wing rooms after `base` up to the wing that holds `maxLevel + wingLevels` (the next wing shows as scaffolding).
    func wings(after base: [MuseumRoomDef], maxLevel: Int) -> [MuseumRoomDef] {
        guard let last = base.last?.levels.upperBound else { return [] }
        let weights = RemoteConfigService.shared.json(.museumTaskWeights, as: [Double].self)
            ?? [0.08, 0.10, 0.11, 0.12, 0.13, 0.14, 0.15, 0.17]
        let stars = MuseumContent.wingRoomStars
        let levels = MuseumContent.wingLevels
        let costs = weights.map { max(1, Int((Double(stars) * $0).rounded())) }
        let half = levels / 2
        var out: [MuseumRoomDef] = []
        var k = 1
        while last + (k - 1) * levels + 1 <= maxLevel + levels && k <= 200 {
            let from = last + (k - 1) * levels + 1
            out.append(MuseumRoomDef(id: "wing\(k)_a", nameKey: "museum.room.wing", stars: stars, taskCosts: costs,
                                     introFree: false, levels: from...(from + half - 1), paintingHall: nil))
            out.append(MuseumRoomDef(id: "wing\(k)_b", nameKey: "museum.room.wing", stars: stars, taskCosts: costs,
                                     introFree: false, levels: (from + half)...(from + 2 * half - 1), paintingHall: nil))
            k += 1
        }
        return out
    }
}

/// RC `museum_room_done_reward` (round 14): the reward of a finished hall, `{"coins":300,"gems":10,"blestki":25,
/// "packs":{"rare":1},"bonus_every":3,"bonus":{"packs":{"gold":1}}}`. Every `bonus_every`-th hall (by its place
/// in the museum: 3rd, 6th...) adds `bonus`. Builds before round 14 read the same value as a plain reward.
struct HallRewardConfig: Equatable {
    var base: RewardBundle
    var bonusEvery: Int
    var bonus: RewardBundle

    init(base: RewardBundle, bonusEvery: Int = 0, bonus: RewardBundle = RewardBundle()) {
        self.base = base
        self.bonusEvery = max(0, bonusEvery)
        self.bonus = bonus
    }

    /// `base`: the RC value decoded as a reward (nil = unreadable: the old common pack); `object`: the same value
    /// as a dictionary, for the bonus fields.
    init(base: RewardBundle?, object: RCObject) {
        self.init(base: base ?? RewardBundle.pack(.common), bonusEvery: object.int("bonus_every", 0),
                  bonus: object.decode("bonus", as: RewardBundle.self) ?? RewardBundle())
    }

    /// Reward of the hall number `ordinal` (1 = the lobby).
    func reward(ordinal: Int) -> RewardBundle {
        guard bonusEvery > 0, ordinal > 0, ordinal % bonusEvery == 0 else { return base }
        return base + bonus
    }
}

// MARK: - Museum

@MainActor
final class Museum: ObservableObject {
    static let shared = Museum()

    /// Room id completed just now (scene "Вестибюль открыт!"); the UI sets it back to nil.
    @Published var lastRoomDone: String?
    /// Hall patch restored just now by `perform` (home pages to the hall and grows the patch); the UI sets it to nil.
    @Published var lastRevealed: MuseumReveal?

    private let store: SaveStore
    private let rc: RemoteConfigService
    private let economyRef: Economy?
    private var economy: Economy { economyRef ?? Economy.shared }
    private let content: MuseumContent
    private var cancellables = Set<AnyCancellable>()

    init(store: SaveStore? = nil, rc: RemoteConfigService? = nil, economy: Economy? = nil, content: MuseumContent? = nil) {
        self.store = store ?? SaveStore.shared
        self.rc = rc ?? RemoteConfigService.shared
        self.economyRef = economy
        self.content = content ?? MuseumContent.shared
        self.store.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        CoreBus.signals
            .sink { [weak self] signal in
                if case .levelWon(let level, _, _) = signal { self?.afterWin(level: level) }
            }
            .store(in: &cancellables)
    }

    // MARK: State

    var isUnlocked: Bool { rc.bool(.museumEnabled) && store.state.maxLevel >= max(1, rc.int(.museumUnlockLevel)) }
    var stars: Int { store.state.museum.stars }
    var starsEarnedTotal: Int { store.state.museum.earnedTotal }
    var roomDefs: [MuseumRoomDef] {
        let base = content.rooms
        return base + content.wings(after: base, maxLevel: store.state.maxLevel)
    }
    var rooms: [MuseumRoomState] { roomDefs.map { state($0.id) } }

    func state(_ roomId: String) -> MuseumRoomState { store.state.museum.rooms[roomId] ?? MuseumRoomState(id: roomId) }

    func isRoomOpen(_ roomId: String) -> Bool {
        guard isUnlocked, let def = roomDefs.first(where: { $0.id == roomId }) else { return false }
        if def.id == roomDefs.first?.id { return true }
        return store.state.maxLevel >= def.levels.lowerBound
    }

    /// The room being repaired: the first open room not completed.
    var currentRoom: MuseumRoomDef? {
        roomDefs.first { isRoomOpen($0.id) && !state($0.id).completed }
    }

    /// The next task (the intro task first).
    var currentTask: MuseumTask? {
        if introTaskPending, let first = roomDefs.first { return introTask(first) }
        guard let room = currentRoom else { return nil }
        let all = tasks(roomId: room.id)
        let done = state(room.id).tasksDone
        return all.indices.contains(done) ? all[done] : nil   // never out of range (corrupt / negative count)
    }

    func tasks(roomId: String) -> [MuseumTask] {
        guard let def = roomDefs.first(where: { $0.id == roomId }) else { return [] }
        return def.taskCosts.enumerated().map { i, cost in
            let c = content.taskContent(roomId: roomId, index: i)
            return MuseumTask(roomId: roomId, index: i, titleKey: c?.titleKey ?? "museum.task.\(roomId).\(i)", stars: cost,
                              isIntro: false, hasPremium: c?.variants["premium"] != nil, template: c?.key ?? "decor")
        }
    }

    private func introTask(_ room: MuseumRoomDef) -> MuseumTask {
        MuseumTask(roomId: room.id, index: -1, titleKey: "museum.task.intro", stars: 0, isIntro: true, hasPremium: false,
                   template: "new_restoration_wall")
    }

    // MARK: Intro (docs/10 2.5 B)

    var introTaskPending: Bool { isUnlocked && !store.state.museum.introDone }

    /// Free intro task: the first painting goes on the "New restoration" wall. Logs tutorial_complete (docs/10 change 21).
    func performIntro() {
        guard introTaskPending else { return }
        store.update { $0.museum.introDone = true }
        OnboardingDirector.shared.tutorialStep(8, name: "painting_hung")
        let seconds = Int(Date().timeIntervalSince(store.state.firstInstallDate))
        if !store.state.tutorialDone {
            economy.markTutorialDone()
            Analytics.log(.tutorialComplete(durationSec: seconds))
        }
        OnboardingDirector.shared.logMoment("first_visitor", level: store.state.maxLevel)
        CoreBus.send(.museumTaskDone(roomId: roomDefs.first?.id ?? "lobby"))
    }

    // MARK: Tasks

    func canPerform(_ t: MuseumTask) -> Bool {
        if t.isIntro { return introTaskPending }
        guard isRoomOpen(t.roomId), !introTaskPending || t.roomId != roomDefs.first?.id else { return false }
        return state(t.roomId).tasksDone == t.index && stars >= t.stars
    }

    /// Does a task: takes the stars, and coins / gems for luxury / premium. False if not possible or not affordable.
    @discardableResult
    func perform(_ t: MuseumTask, variant: DecorVariant) -> Bool {
        if t.isIntro { performIntro(); return true }
        guard canPerform(t), variantAvailable(variant, for: t) else { return false }
        let price = variantPrice(variant)
        if price.coins > 0 && economy.coins < price.coins { return false }
        if price.gems > 0 && economy.gems < price.gems { return false }
        guard economy.spend(.museumStars, t.stars, item: "museum_\(t.id)") else { return false }
        if price.coins > 0 { economy.spend(.coins, price.coins, item: "decor_luxury") }
        if price.gems > 0 { economy.spend(.gems, price.gems, item: "decor_premium") }
        let taskCount = tasks(roomId: t.roomId).count
        var completedNow = false
        store.update { s in
            var r = s.museum.rooms[t.roomId] ?? MuseumRoomState(id: t.roomId)
            r.tasksDone = t.index + 1
            for v in [DecorVariant.free1, .free2, variant] where !r.owned.contains("\(t.index):\(v.rawValue)") {
                r.owned.append("\(t.index):\(v.rawValue)")
            }
            r.chosen[t.index] = variant.rawValue
            if r.tasksDone >= taskCount && !r.completed {
                r.completed = true
                r.completedAt = Date()
                completedNow = true
            }
            s.museum.rooms[t.roomId] = r
        }
        grantDecorFame(variant)
        lastRevealed = MuseumReveal(roomId: t.roomId, index: t.index, total: taskCount, at: Date())
        Analytics.log(.museumTask(room: t.roomId, task: t.index + 1, stars: t.stars, variant: variant.rawValue,
                                  price: price.coins > 0 ? price.coins : price.gems))
        CoreBus.send(.museumTaskDone(roomId: t.roomId))
        if completedNow { roomCompleted(t.roomId) }
        return true
    }

    private func roomCompleted(_ roomId: String) {
        ReviewPrompter.shared.happyMoment("hall")
        // Round 14: the reward waits for the "hall opened" scene (granted when it closes, so the coins fly to
        // the counter: HallOpenReward, UI/HallReveal.swift). An older hall still waiting is paid now.
        settleRoomRewards()
        store.update { s in
            if !s.museum.pendingRoomRewards.contains(roomId) { s.museum.pendingRoomRewards.append(roomId) }
        }
        Analytics.log(.museumRoomDone(room: roomId, daysSinceInstall: store.state.daysSinceInstall()))
        Analytics.setUserProperty(.museumRoom, Analytics.museumRoomProperty(store.state))
        lastRoomDone = roomId
    }

    // MARK: "Hall opened" reward (round 14)

    /// RC `museum_room_done_reward`.
    var roomRewardConfig: HallRewardConfig {
        HallRewardConfig(base: rc.json(.museumRoomDoneReward, as: RewardBundle.self),
                         object: rc.object(.museumRoomDoneReward))
    }

    /// 1-based place of the hall among all halls (the lobby = 1, wings go on counting). Nil for an unknown id.
    func roomOrdinal(_ roomId: String) -> Int? {
        roomDefs.firstIndex { $0.id == roomId }.map { $0 + 1 }
    }

    /// What finishing `roomId` gives: the base reward, plus the bonus on every `bonus_every`-th hall.
    func roomReward(_ roomId: String) -> RewardBundle {
        roomRewardConfig.reward(ordinal: roomOrdinal(roomId) ?? 1)
    }

    /// The reward of `roomId` is waiting for its scene.
    func isRoomRewardPending(_ roomId: String) -> Bool { store.state.museum.pendingRoomRewards.contains(roomId) }

    /// Grants the waiting reward of `roomId` (once: the save drops the hall first). Nil when nothing waits:
    /// halls finished before round 14 were paid on the spot by the old rule and get nothing again.
    @discardableResult
    func claimRoomReward(_ roomId: String) -> RewardBundle? {
        guard isRoomRewardPending(roomId) else { return nil }
        let reward = roomReward(roomId)
        store.update { $0.museum.pendingRoomRewards.removeAll { $0 == roomId } }
        if reward.blestki > 0 { economy.earnBlestki(reward.blestki, source: "room_done") }
        var rest = reward
        rest.blestki = 0
        economy.grant(rest, source: .museum)
        return reward
    }

    /// Pays every waiting hall reward (launch after a kill during the scene; a new hall before the old scene).
    func settleRoomRewards() {
        for id in store.state.museum.pendingRoomRewards { claimRoomReward(id) }
    }

    // MARK: Decor

    func options(for t: MuseumTask) -> [DecorOption] {
        guard let c = content.taskContent(roomId: t.roomId, index: t.index) else {
            return [DecorOption(variant: .free1, template: t.template, params: [:]),
                    DecorOption(variant: .free2, template: t.template, params: [:]),
                    DecorOption(variant: .luxury, template: t.template, params: [:])]
        }
        return DecorVariant.allCases.compactMap { v in
            c.variants[v.rawValue].map { DecorOption(variant: v, template: $0.template, params: $0.params) }
        }
    }

    func ownedVariants(_ t: MuseumTask) -> [DecorVariant] {
        let owned = state(t.roomId).owned
        return DecorVariant.allCases.filter { owned.contains("\(t.index):\($0.rawValue)") }
    }

    func chosenVariant(_ t: MuseumTask) -> DecorVariant? {
        state(t.roomId).chosen[t.index].flatMap { DecorVariant(rawValue: $0) }
    }

    /// Free switch among owned variants.
    @discardableResult
    func choose(_ v: DecorVariant, for t: MuseumTask) -> Bool {
        guard ownedVariants(t).contains(v) else { return false }
        store.update { s in s.museum.rooms[t.roomId, default: MuseumRoomState(id: t.roomId)].chosen[t.index] = v.rawValue }
        return true
    }

    /// Buys a luxury / premium variant later (the task must be done).
    func buyVariant(_ v: DecorVariant, for t: MuseumTask) -> Bool {
        guard !v.isFree, state(t.roomId).tasksDone > t.index, !ownedVariants(t).contains(v),
              variantAvailable(v, for: t) else { return false }
        let price = variantPrice(v)
        if price.coins > 0 { guard economy.spend(.coins, price.coins, item: "decor_luxury") else { return false } }
        if price.gems > 0 { guard economy.spend(.gems, price.gems, item: "decor_premium") else { return false } }
        store.update { s in
            var r = s.museum.rooms[t.roomId] ?? MuseumRoomState(id: t.roomId)
            r.owned.append("\(t.index):\(v.rawValue)")
            r.chosen[t.index] = v.rawValue
            s.museum.rooms[t.roomId] = r
        }
        grantDecorFame(v)
        Analytics.log(.museumTask(room: t.roomId, task: t.index + 1, stars: 0, variant: v.rawValue,
                                  price: price.coins > 0 ? price.coins : price.gems))
        return true
    }

    /// Owner (build 76): "I see no reason to pay". A paid finish is visibly richer in the hall (gold glint that
    /// twinkles over its patch, HallReveal) and adds museum fame on top of the task's own 10: luxury +30 (as much
    /// as a restored painting), premium +60. Fame levels pay coins, packs, boosters and showcase frames.
    nonisolated static func fameBonus(_ v: DecorVariant) -> Int {
        switch v {
        case .free1, .free2: return 0
        case .luxury: return 30
        case .premium: return 60
        }
    }

    /// Paid finishes chosen in a hall: patch index -> variant (luxury / premium only), for the hall's glints.
    func paidDecor(roomId: String) -> [Int: DecorVariant] {
        var out: [Int: DecorVariant] = [:]
        for (i, raw) in state(roomId).chosen {
            if let v = DecorVariant(rawValue: raw), !v.isFree { out[i] = v }
        }
        return out
    }

    private func grantDecorFame(_ v: DecorVariant) {
        let n = Museum.fameBonus(v)
        // Only the live save (unit tests run on their own stores and check fame on their own).
        guard n > 0, store === SaveStore.shared else { return }
        MuseumFame.shared.add(n, source: .task)
    }

    private func variantAvailable(_ v: DecorVariant, for t: MuseumTask) -> Bool {
        switch v {
        case .free1, .free2, .luxury: return true
        case .premium: return t.hasPremium && premiumUnlocked
        }
    }

    private func variantPrice(_ v: DecorVariant) -> (coins: Int, gems: Int) {
        switch v {
        case .free1, .free2: return (0, 0)
        case .luxury: return (luxuryPrice(), 0)
        case .premium: return (0, premiumPrice())
        }
    }

    /// RC `decor_luxury_coins`: base + per_level x level, at most `max` (round 14: the price kept growing,
    /// 3 600 coins on level 500; no "max" or 0 = no ceiling).
    func luxuryPrice() -> Int {
        let cfg = rc.object(.decorLuxuryCoins)
        return Museum.luxuryPrice(base: cfg.int("base", 250), perLevel: cfg.int("per_level", 3),
                                  cap: cfg.int("max", 0), level: store.state.maxLevel)
    }

    nonisolated static func luxuryPrice(base: Int, perLevel: Int, cap: Int, level: Int) -> Int {
        let price = max(0, base + perLevel * max(0, level))
        return cap > 0 ? min(price, max(cap, base)) : price
    }

    func premiumPrice() -> Int { max(1, rc.int(.decorPremiumGems)) }

    /// Premium decor needs gems to be revealed (25).
    var premiumUnlocked: Bool { FeatureGate.shared.isRevealed(.gems) }

    // MARK: Paintings and visitors

    /// Completed paintings hanging in the room.
    func paintings(inRoom roomId: String) -> [String] {
        guard let hall = roomDefs.first(where: { $0.id == roomId })?.paintingHall else { return [] }
        let done = Set(store.state.completedPaintings)
        let all = PaintingStore.shared.paintings + PaintingStore.shared.masterpieces
        return all.filter { $0.hall == hall && done.contains($0.id) }.map(\.id)
    }

    /// `min(8, 1 + tasks / 2 + paintings / 3)`.
    func visitorsCount(roomId: String) -> Int {
        min(8, 1 + state(roomId).tasksDone / 2 + paintings(inRoom: roomId).count / 3)
    }

    /// "New restoration" wall: the last completed painting.
    var featuredPaintingId: String? { store.state.completedPaintings.last }

    /// Sum of the best stars of the painting's 4 campaign levels (0...12).
    func paintingStars(_ paintingId: String) -> Int {
        guard let k = PaintingStore.shared.paintings.firstIndex(where: { $0.id == paintingId }) else { return 0 }
        return (1...4).reduce(0) { $0 + (store.state.levelStars[4 * k + $1] ?? 0) }
    }

    /// 4-7 wood, 8-10 silver, 11-12 gold.
    func frameTier(paintingId: String) -> FrameTier {
        Museum.frameTier(stars: paintingStars(paintingId))
    }

    nonisolated static func frameTier(stars: Int) -> FrameTier {
        switch stars {
        case 11...: return .gold
        case 8...10: return .silver
        case 4...7: return .wood
        default: return .none
        }
    }

    var goldFrameCount: Int {
        PaintingStore.shared.paintings.filter { frameTier(paintingId: $0.id) == .gold }.count
    }

    // MARK: Cash desk

    private var cashConfig: RCObject { rc.object(.museumCash) }
    var cashUnlocked: Bool { isUnlocked && store.state.maxLevel >= cashConfig.int("from_level", 20) }
    var cashCap: Int { max(0, cashConfig.int("cap", 30)) * (economy.isVIP ? max(1, cashConfig.int("vip_mult", 2)) : 1) }
    var cash: Int { store.state.museum.cash }

    /// Visitors of all open rooms.
    var totalVisitors: Int { roomDefs.filter { isRoomOpen($0.id) }.reduce(0) { $0 + visitorsCount(roomId: $1.id) } }

    /// Adds the coins earned since the last accrual (per visitor per hour), at most `cap` per local day.
    func accrueCash(now: Date = Date()) {
        guard cashUnlocked else { return }
        let m = store.state.museum
        guard let anchor = m.cashAnchor else {
            store.update { $0.museum.cashAnchor = now; $0.museum.cashDayKey = DayKey.key(for: now) }
            return
        }
        let hours = Int(now.timeIntervalSince(anchor) / 3_600)
        guard hours >= 1 else { return }
        // Clock-tamper guard: the daily cap resets only on a strictly later day with a trusted clock.
        ClockGuard.note(now, store: store)
        let today = ClockGuard.effectiveKey(calendarKey: DayKey.key(for: now), lastKey: m.cashDayKey,
                                            now: now, state: store.state)
        let accruedToday = m.cashDayKey == today ? m.cashAccruedToday : 0
        let rate = max(0, cashConfig.int("per_visitor_hour", 1)) * totalVisitors
        let add = max(0, min(hours * rate, cashCap - accruedToday))
        store.update { s in
            s.museum.cash += add
            s.museum.cashAnchor = anchor.addingTimeInterval(Double(hours) * 3_600)
            s.museum.cashDayKey = today
            s.museum.cashAccruedToday = accruedToday + add
        }
    }

    @discardableResult
    func collectCash() -> Int {
        accrueCash()
        let n = cash
        guard n > 0 else { return 0 }
        store.update { $0.museum.cash = 0 }
        economy.earn(.coins, n, source: .museum)
        return n
    }

    // MARK: Stars

    /// Grants the museum stars of a win (Economy.completeLevel calls Economy.grantMuseumStars directly).
    @discardableResult
    func grantStars(level: Int, stars: Int, previousStars: Int, isBoss: Bool) -> Int {
        economy.grantMuseumStars(level: level, stars: stars, previousStars: previousStars, isBoss: isBoss)
    }

    // MARK: After a win: gold frames

    private func afterWin(level: Int) {
        guard level > 0 else { return }
        let painting = PaintingStore.shared.painting(forLevel: level)
        guard frameTier(paintingId: painting.id) == .gold,
              !store.state.museum.goldFramesRewarded.contains(painting.id) else { return }
        store.update { $0.museum.goldFramesRewarded.append(painting.id) }
        let n = economy.blestkiSourceAmount("gold_frame")
        if n > 0 { economy.earnBlestki(n, source: "gold_frame") }
        GoldenHall.shared.checkOpen()
    }
}

// MARK: - Display names (impl_ui_v2_requests 4: GameCore owns the key format)

extension Museum {
    /// Localized room name: museum.json `name_key` (= "museum.room.<id>"), else a readable id.
    func roomTitle(_ roomId: String) -> String {
        let key = roomDefs.first(where: { $0.id == roomId })?.nameKey ?? "museum.room.\(roomId)"
        return CoreLocale.text(key, fallback: Museum.readable(roomId))
    }

    /// Localized task title: museum.json `title_key` (= "museum.task.<key>"), else the template name.
    func taskTitle(_ task: MuseumTask) -> String {
        CoreLocale.text(task.titleKey, fallback: Museum.readable(task.template))
    }

    nonisolated static func readable(_ id: String) -> String {
        id.replacingOccurrences(of: "_", with: " ").capitalized
    }
}
