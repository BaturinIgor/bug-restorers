//
//  Economy.swift
//  GameCore
//
//  Coins, lives, boosters, collection stars, event tokens, pending packs and
//  level progress. Every change is persisted immediately (SaveStore.update)
//  and logged as earn_virtual_currency / spend_virtual_currency.
//

import Foundation
import Combine

// MARK: - Basic types

/// In-level boosters.
enum BoosterID: String, Codable, CaseIterable, Identifiable {
    case ladybug, magnifier, undo
    /// docs/09 2.1: pre-level "Net" (+1 move to par), "Anthill" (+2 charges), in-level "X-ray magnifier",
    /// "Vacuum" (3x3 top layer), "Rainbow" (one color off the board).
    case net, anthill, xray, vacuum, rainbow
    var id: String { rawValue }
    /// The three boosters of v1 (old 3-slot UIs, legacy reward pools).
    static let legacy: [BoosterID] = [.ladybug, .magnifier, .undo]
    /// Used during a level.
    static let inLevel: [BoosterID] = [.ladybug, .magnifier, .undo, .xray, .vacuum, .rainbow]
    /// Chosen on the level-start screen (max RC level_start_max_boosters).
    static let preLevel: [BoosterID] = [.net, .anthill]
    var isPreLevel: Bool { BoosterID.preLevel.contains(self) }
    var nameKey: String { "booster.\(rawValue).name" }
    var ruleKey: String { "booster.\(rawValue).rule" }
    /// SF Symbol for UI.
    var symbolName: String {
        switch self {
        case .ladybug: return "ladybug.fill"
        case .magnifier: return "magnifyingglass"
        case .undo: return "arrow.uturn.backward"
        case .net: return "circle.grid.cross"
        case .anthill: return "triangle.fill"
        case .xray: return "eye.circle"
        case .vacuum: return "wind"
        case .rainbow: return "rainbow"
        }
    }
}

/// Pack kinds. `single` is the one-card pack from the ad ladder.
enum PackType: String, Codable, CaseIterable, Identifiable {
    case single, common, rare, gold
    var id: String { rawValue }
}

/// Things that can be earned or spent (analytics `virtual_currency_name`).
enum Currency: Hashable {
    case coins
    case lives
    case booster(BoosterID)
    case stars
    case eventTokens
    /// Hard currency "Кристаллы" (gems).
    case gems
    /// "Блёстки" (sparkles): the same balance as `.stars` (`collectionStars`), logged as "blestki".
    case blestki
    /// Museum stars (decor tasks), `PlayerState.museum.stars`.
    case museumStars

    var analyticsName: String {
        switch self {
        case .coins: return "coins"
        case .lives: return "lives"
        case .booster(let b): return "booster_\(b.rawValue)"
        // docs/10 change 23: collection stars are "blestki" in analytics.
        case .stars: return "blestki"
        case .eventTokens: return "event_tokens"
        case .gems: return "gems"
        case .blestki: return "blestki"
        case .museumStars: return "museum_stars"
        }
    }
}

/// `source` values of earn_virtual_currency.
enum EarnSource: String {
    case level, chest, ad, iap, event, daily, album, start, crumbs, refund, other
    /// VIP daily gems / VIP perks.
    case vip
    case achievement
    /// Season pass, monthly pass, yearly album rewards.
    case pass
    /// Bought with gems (gold packs, boosters for gems, gem offers).
    case exchange
    /// docs/09 + 10 sources.
    case boss, museum, photo, joker, gift, parcel
    case raceTutorial = "race_tutorial"
}

/// A bundle of rewards. JSON keys are snake_case (Remote Config: ad_ladder, economy_start).
struct RewardBundle: Codable, Equatable {
    var coins: Int = 0
    var lives: Int = 0
    var unlimitedLivesMinutes: Int = 0
    /// BoosterID.rawValue -> count
    var boosters: [String: Int] = [:]
    /// PackType.rawValue -> count (added to pending packs)
    var packs: [String: Int] = [:]
    var stars: Int = 0
    var eventTokens: Int = 0
    /// Specific card ids to grant directly.
    var cards: [String] = []
    /// Grants the current week's ad-exclusive card.
    var exclusiveCard: Bool = false
    /// Hard currency (gems).
    var gems: Int = 0
    /// Bug skin ids (SkinCatalog) to unlock.
    var skins: [String] = []
    /// v2: blestki (added to the `collectionStars` balance, logged as "blestki").
    var blestki: Int = 0
    /// v2: JokerKind raw value ("silver" / "gold") -> count.
    var jokers: [String: Int] = [:]
    /// v2: extra photo credits (photo studio).
    var photos: Int = 0
    /// v2: legendary frame / pedestal ids (showcase cosmetics).
    var frames: [String] = []
    /// v2: a decor gift id (e.g. "poster_starry_night" of the day-2 parcel).
    var decor: String? = nil
    /// v2: a chest to open now: "ad_goal" (ad ladder step 3) or "ad_chest".
    var chest: String? = nil
    /// v2: week seals of the ad ladder (3 per week -> exclusive card).
    var weekSeal: Int = 0
    /// Greenhouse free seeds: plant id -> count (added to the seed pouch).
    var seeds: [String: Int] = [:]
    /// Greenhouse nectar.
    var nectar: Int = 0
    /// Dice rolls of the active board event. NOT applied by `Economy.grant` (it needs the live event):
    /// StoreService adds them through `LiveEvents.grantPurchasedBoardRolls` (gems when no board event runs).
    var boardRolls: Int = 0

    enum CodingKeys: String, CodingKey {
        case coins, lives, boosters, packs, stars, cards, gems, skins
        case unlimitedLivesMinutes = "unlimited_lives_min"
        case eventTokens = "event_tokens"
        case exclusiveCard = "exclusive_card"
        case blestki, jokers, photos, frames, decor, chest
        case weekSeal = "week_seal"
        case seeds, nectar
        case boardRolls = "board_rolls"
    }

    static let empty = RewardBundle()

    var isEmpty: Bool { self == RewardBundle.empty }

    func boosterCount(_ b: BoosterID) -> Int { boosters[b.rawValue] ?? 0 }
    func packCount(_ p: PackType) -> Int { packs[p.rawValue] ?? 0 }

    /// Short machine-readable summary for analytics ("coins:50,pack_rare:1").
    var summary: String {
        var parts: [String] = []
        if coins > 0 { parts.append("coins:\(coins)") }
        if lives > 0 { parts.append("lives:\(lives)") }
        if unlimitedLivesMinutes > 0 { parts.append("unlimited_min:\(unlimitedLivesMinutes)") }
        for k in boosters.keys.sorted() where (boosters[k] ?? 0) > 0 { parts.append("booster_\(k):\(boosters[k] ?? 0)") }
        for k in packs.keys.sorted() where (packs[k] ?? 0) > 0 { parts.append("pack_\(k):\(packs[k] ?? 0)") }
        if stars > 0 { parts.append("stars:\(stars)") }
        if eventTokens > 0 { parts.append("tokens:\(eventTokens)") }
        if !cards.isEmpty { parts.append("cards:\(cards.count)") }
        if exclusiveCard { parts.append("exclusive_card") }
        if gems > 0 { parts.append("gems:\(gems)") }
        if !skins.isEmpty { parts.append("skins:\(skins.count)") }
        if blestki > 0 { parts.append("blestki:\(blestki)") }
        for k in jokers.keys.sorted() where (jokers[k] ?? 0) > 0 { parts.append("joker_\(k):\(jokers[k] ?? 0)") }
        if photos > 0 { parts.append("photos:\(photos)") }
        if !frames.isEmpty { parts.append("frames:\(frames.count)") }
        if let decor { parts.append("decor:\(decor)") }
        if let chest { parts.append("chest:\(chest)") }
        if weekSeal > 0 { parts.append("week_seal:\(weekSeal)") }
        let seedCount = seeds.values.reduce(0, +)
        if seedCount > 0 { parts.append("seeds:\(seedCount)") }
        if nectar > 0 { parts.append("nectar:\(nectar)") }
        if boardRolls > 0 { parts.append("board_rolls:\(boardRolls)") }
        return parts.isEmpty ? "none" : parts.joined(separator: ",")
    }

    static func + (a: RewardBundle, b: RewardBundle) -> RewardBundle {
        var r = a
        r.coins += b.coins
        r.lives += b.lives
        r.unlimitedLivesMinutes += b.unlimitedLivesMinutes
        for (k, v) in b.boosters { r.boosters[k, default: 0] += v }
        for (k, v) in b.packs { r.packs[k, default: 0] += v }
        r.stars += b.stars
        r.eventTokens += b.eventTokens
        r.cards += b.cards
        r.exclusiveCard = a.exclusiveCard || b.exclusiveCard
        r.gems += b.gems
        for s in b.skins where !r.skins.contains(s) { r.skins.append(s) }
        r.blestki += b.blestki
        for (k, v) in b.jokers { r.jokers[k, default: 0] += v }
        r.photos += b.photos
        for f in b.frames where !r.frames.contains(f) { r.frames.append(f) }
        r.decor = a.decor ?? b.decor
        r.chest = a.chest ?? b.chest
        r.weekSeal += b.weekSeal
        for (k, v) in b.seeds { r.seeds[k, default: 0] += v }
        r.nectar += b.nectar
        r.boardRolls += b.boardRolls
        return r
    }

    /// Every countable amount multiplied by `k` (VIP double ad-ladder rewards). Cards, the
    /// exclusive card, skins and unlimited-lives minutes are not multiplied.
    func multiplied(by k: Int) -> RewardBundle {
        guard k > 1 else { return self }
        var r = self
        r.coins *= k
        r.lives *= k
        r.stars *= k
        r.eventTokens *= k
        r.gems *= k
        r.boosters = boosters.mapValues { $0 * k }
        r.packs = packs.mapValues { $0 * k }
        r.blestki *= k
        return r
    }

    // Convenience builders
    static func coins(_ n: Int) -> RewardBundle { var r = RewardBundle(); r.coins = n; return r }
    static func pack(_ p: PackType, _ n: Int = 1) -> RewardBundle { var r = RewardBundle(); r.packs[p.rawValue] = n; return r }
    static func booster(_ b: BoosterID, _ n: Int) -> RewardBundle { var r = RewardBundle(); r.boosters[b.rawValue] = n; return r }
    static func tokens(_ n: Int) -> RewardBundle { var r = RewardBundle(); r.eventTokens = n; return r }
    static func gems(_ n: Int) -> RewardBundle { var r = RewardBundle(); r.gems = n; return r }
    static func skin(_ id: String) -> RewardBundle { var r = RewardBundle(); r.skins = [id]; return r }
}

extension RewardBundle {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        coins = c.value(.coins, 0)
        lives = c.value(.lives, 0)
        unlimitedLivesMinutes = c.value(.unlimitedLivesMinutes, 0)
        boosters = c.value(.boosters, [:])
        packs = c.value(.packs, [:])
        stars = c.value(.stars, 0)
        eventTokens = c.value(.eventTokens, 0)
        cards = c.value(.cards, [])
        exclusiveCard = c.value(.exclusiveCard, false)
        gems = c.value(.gems, 0)
        skins = c.value(.skins, [])
        blestki = c.value(.blestki, 0)
        jokers = c.value(.jokers, [:])
        photos = c.value(.photos, 0)
        frames = c.value(.frames, [])
        decor = c.value(.decor, nil)
        chest = c.value(.chest, nil)
        weekSeal = c.value(.weekSeal, 0)
        seeds = c.value(.seeds, [:])
        nectar = c.value(.nectar, 0)
        boardRolls = c.value(.boardRolls, 0)
    }
}

// MARK: - Internal signal bus

/// Cross-service signals so services stay decoupled (DailySystems, LiveEvents, GameCenter listen).
enum CoreSignal {
    /// A win that counts: a first win, or a replay that raised the level's best stars.
    /// Not sent for a replay without a star gain (see `levelReplayed`), so races, daily tasks,
    /// puzzle / stamp events, weekly counters and cloud progress can't be farmed by replays.
    case levelWon(level: Int, stars: Int, hardness: Int)
    /// A replay win that did not raise the best stars: pays nothing and progresses nothing.
    case levelReplayed(level: Int, stars: Int)
    case levelFailed(level: Int)
    case boosterUsed(BoosterID)
    case tokensEarned(Int)
    case rewardedWatched(countToday: Int)
    case purchaseCompleted(productId: String)
    case cardsChanged
    case dailyPuzzleDone
    /// An album set was completed (yearly album progress).
    case setCompleted(seasonId: String, setId: String)
    /// The VIP entitlement changed (active / inactive).
    case vipChanged(active: Bool)
    /// v2: a museum task was done (badges, daily tasks).
    case museumTaskDone(roomId: String)
}

@MainActor
enum CoreBus {
    static let signals = PassthroughSubject<CoreSignal, Never>()
    static func send(_ s: CoreSignal) { signals.send(s) }
}

// MARK: - Level results

/// What a level win produced. `reward` is already granted.
struct LevelWinResult: Equatable {
    var level: Int
    var stars: Int
    var isFirstCompletion: Bool
    var isNewBestStars: Bool
    /// Coins included in `reward` from the level itself (before any x2 video).
    var levelCoins: Int
    /// Full reward granted (level coins + 10th-level chest + event tokens).
    var reward: RewardBundle
    /// Non-nil every 10th level: the chest part of `reward`.
    var chest: RewardBundle?
    var firstTryStreak: Int
    // v2 (docs/09 + 10)
    var isBoss: Bool = false
    var museumStarsGained: Int = 0
    var blestkiGained: Int = 0
    var boosterGifts: [BoosterID] = []
    /// "x2 for video" is offered (ads_double_rule / ads_double_daily_cap).
    var canDoubleForAd: Bool = false
    /// A try-on launch: no coins, no lives, no progress.
    var isTryOn: Bool = false
    /// A replay of an already-won level that did not raise its best stars: 0 coins, 0 tokens,
    /// no event / daily-task progress (`.levelReplayed` is sent instead of `.levelWon`).
    var isReplayNoGain: Bool = false
    /// Gems this win dropped into the paid gem piggy bank (0 when disabled or full; GemPiggy.swift).
    var piggyGemsAdded: Int = 0
}

// MARK: - Economy

@MainActor
final class Economy: ObservableObject {
    static let shared = Economy()

    let store: SaveStore
    let rc: RemoteConfigService
    /// Album used to grant cards inside rewards. Tests may replace it.
    lazy var album: Album = Album.shared
    private var cancellables = Set<AnyCancellable>()
    private var livesTimer: Timer?
    /// v2: last booster grant that hit the stock cap (UI toast "Склад полон: +50 монет"); UI sets it to nil.
    @Published var lastBoosterOverflow: BoosterAddResult?

    init(store: SaveStore? = nil, rc: RemoteConfigService? = nil) {
        self.store = store ?? SaveStore.shared
        self.rc = rc ?? RemoteConfigService.shared
        self.store.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    // MARK: Balances (read-only for UI)

    var coins: Int { store.state.coins }
    /// Hard currency balance.
    var gems: Int { store.state.gems }
    var collectionStars: Int { store.state.collectionStars }
    var eventTokens: Int { store.state.eventTokens }
    func boosterCount(_ b: BoosterID) -> Int { store.state.boosters[b.rawValue] ?? 0 }
    var boosters: [BoosterID: Int] {
        var out: [BoosterID: Int] = [:]
        for b in BoosterID.allCases { out[b] = boosterCount(b) }
        return out
    }
    func pendingPackCount(_ p: PackType) -> Int { store.state.pendingPacks[p.rawValue] ?? 0 }
    var totalPendingPacks: Int { store.state.pendingPacks.values.reduce(0, +) }
    var maxLevel: Int { store.state.maxLevel }
    func stars(forLevel level: Int) -> Int { store.state.levelStars[level] ?? 0 }
    var continueCostCoins: Int { rc.int(.continueCostCoins) }

    // MARK: Start

    /// Grants `economy_start` once on first launch. Safe to call every launch.
    func bootstrapIfNeeded() {
        guard !store.state.economyInitialized else {
            startLivesTimer()
            return
        }
        let start = rc.json(.economyStart, as: RewardBundle.self) ?? RewardBundle()
        store.update { s in
            s.economyInitialized = true
            s.lives = 0
            s.lifeRegenAnchor = Date()
        }
        grant(start, source: .start)
        startLivesTimer()
    }

    // MARK: Earn / spend

    /// Adds currency, saves, logs earn_virtual_currency.
    func earn(_ currency: Currency, _ amount: Int, source: EarnSource) {
        guard amount > 0 else { return }
        if currency == .lives { refreshLives() }
        store.update { s in
            switch currency {
            case .coins: s.coins += amount
            case .lives: s.lives += amount
            case .booster(let b): s.boosters[b.rawValue, default: 0] += amount
            case .stars:
                s.collectionStars += amount
                s.blestkiHistory[DayKey.key(for: Date()), default: 0] += amount
            case .eventTokens:
                s.eventTokens += amount
                // The player's own pace for the pass forecast (PassSaleGuard.swift): the keys of the daily
                // tasks are counted there separately, so they stay out of this history.
                if source != .daily { s.passKeyDays = PassReach.recording(amount, into: s.passKeyDays, today: Date()) }
            case .gems: s.gems += amount
            case .blestki:
                s.collectionStars += amount
                s.blestkiHistory[DayKey.key(for: Date()), default: 0] += amount
            case .museumStars:
                s.museum.stars += amount
                s.museum.earnedTotal += amount
            }
        }
        Analytics.log(.earnVirtualCurrency(currency: currency.analyticsName, value: amount, source: source.rawValue))
        if case .eventTokens = currency { CoreBus.send(.tokensEarned(amount)) }
        // Update 1.1: coins / gems granted outside a level fly into the HUD counter (UI/LiveJuice.swift).
        if self === Economy.shared { RewardFlight.shared.earned(currency, amount, source: source) }
    }

    /// Spends currency if affordable. Returns false (and changes nothing) otherwise.
    @discardableResult
    func spend(_ currency: Currency, _ amount: Int, item: String) -> Bool {
        guard amount > 0 else { return true }
        if currency == .lives { refreshLives() }
        guard balance(currency) >= amount else { return false }
        store.update { s in
            switch currency {
            case .coins: s.coins -= amount
            case .lives:
                // Clock-tamper guard: a full bar spent with the clock moved back starts regenerating at the
                // high-water mark, so restoring the clock grants nothing extra.
                if s.lives >= self.maxLives { s.lifeRegenAnchor = ClockGuard.regenStart(now: Date(), state: s) }
                s.lives -= amount
            case .booster(let b): s.boosters[b.rawValue, default: 0] -= amount
            case .stars: s.collectionStars -= amount
            case .eventTokens: s.eventTokens -= amount
            case .gems: s.gems -= amount
            case .blestki: s.collectionStars -= amount
            case .museumStars: s.museum.stars -= amount
            }
        }
        Analytics.log(.spendVirtualCurrency(currency: currency.analyticsName, value: amount, itemName: item))
        return true
    }

    func balance(_ currency: Currency) -> Int {
        switch currency {
        case .coins: return coins
        case .lives: return lives
        case .booster(let b): return boosterCount(b)
        case .stars: return collectionStars
        case .eventTokens: return eventTokens
        case .gems: return gems
        case .blestki: return collectionStars
        case .museumStars: return store.state.museum.stars
        }
    }

    func canAfford(_ currency: Currency, _ amount: Int) -> Bool { balance(currency) >= amount }

    /// Grants every part of a reward bundle. Packs go to pending packs (open them via `Album`).
    func grant(_ reward: RewardBundle, source: EarnSource) {
        if reward.coins > 0 { earn(.coins, reward.coins, source: source) }
        if reward.lives > 0 {
            earn(.lives, reward.lives, source: source)
        }
        if reward.unlimitedLivesMinutes > 0 { addUnlimitedLives(minutes: reward.unlimitedLivesMinutes) }
        for key in reward.boosters.keys.sorted() {
            let n = reward.boosters[key] ?? 0
            guard n > 0 else { continue }
            if key == "random" {
                for i in 0..<n {
                    let seed = UInt64(truncatingIfNeeded: store.state.levelsCompletedTotal &* 7919 &+ i &+ coins)
                    addBoosters(randomFreeBooster(seed: seed), 1, source: source)
                }
            } else if let b = BoosterID(rawValue: key) {
                addBoosters(b, n, source: source)
            }
        }
        if reward.stars > 0 { earn(.stars, reward.stars, source: source) }
        if reward.eventTokens > 0 { earn(.eventTokens, reward.eventTokens, source: source) }
        let packs = reward.packs.filter { PackType(rawValue: $0.key) != nil && $0.value > 0 }
        if !packs.isEmpty {
            store.update { s in
                for (k, v) in packs { s.pendingPacks[k, default: 0] += v }
            }
        }
        for cardId in reward.cards {
            album.grantCard(cardId, source: source.rawValue)
        }
        if reward.exclusiveCard {
            album.grantWeeklyExclusive(source: source.rawValue)
        }
        if reward.gems > 0 { earn(.gems, reward.gems, source: source) }
        for skinId in reward.skins { unlockSkin(skinId, source: source) }
        grantV2Parts(reward, source: source)
    }

    /// Removes one pending pack (used by Album when opening). Returns false if none.
    func takePendingPack(_ p: PackType) -> Bool {
        guard pendingPackCount(p) > 0 else { return false }
        store.update { s in s.pendingPacks[p.rawValue, default: 0] -= 1 }
        return true
    }

    // MARK: Boosters

    /// Uses one booster: logs booster_used (with `source` owned/bought) and spend. Returns false if none.
    @discardableResult
    func useBooster(_ b: BoosterID, level: Int, moveIndex: Int) -> Bool {
        guard spend(.booster(b), 1, item: "booster_\(b.rawValue)") else { return false }
        Analytics.log(.boosterUsed(level: level, booster: b.rawValue, moveIndex: moveIndex, source: "owned"))
        CoreBus.send(.boosterUsed(b))
        return true
    }

    /// Coin price of one booster bought in a level when none is in stock
    /// (RC `booster_price_ladybug` / `booster_price_magnifier` / `booster_price_undo`: 270 / 180 / 180).
    func boosterPrice(_ b: BoosterID) -> Int {
        let key: RCKey
        switch b {
        case .ladybug: key = .boosterPriceLadybug
        case .magnifier: key = .boosterPriceMagnifier
        case .undo: key = .boosterPriceUndo
        case .net: key = .boosterPriceNet
        case .anthill: key = .boosterPriceAnthill
        case .xray: key = .boosterPriceXray
        // docs/09 2.1: only for gems.
        case .vacuum, .rainbow: return 0
        }
        return max(0, rc.int(key))
    }

    /// Buys one booster at the Remote Config price (`boosterPrice(_:)`) and uses it immediately.
    @discardableResult
    func buyAndUseBooster(_ b: BoosterID, level: Int, moveIndex: Int) -> Bool {
        buyAndUseBooster(b, priceCoins: boosterPrice(b), level: level, moveIndex: moveIndex)
    }

    /// Buys one booster for coins and uses it immediately.
    @discardableResult
    func buyAndUseBooster(_ b: BoosterID, priceCoins: Int, level: Int, moveIndex: Int) -> Bool {
        guard priceCoins > 0 else { return false }
        guard spend(.coins, priceCoins, item: "booster_\(b.rawValue)") else { return false }
        Analytics.log(.boosterUsed(level: level, booster: b.rawValue, moveIndex: moveIndex, source: "bought"))
        CoreBus.send(.boosterUsed(b))
        return true
    }

    // MARK: Level flow

    /// Coins for a win: base + perStar * stars (x2 on "very hard" levels).
    func levelRewardCoins(stars: Int, hardness: Int) -> Int {
        let base = rc.int(.rewardLevelCoinsBase) + rc.int(.rewardLevelCoinsPerStar) * max(1, min(3, stars))
        return hardness >= 2 ? base * 2 : base
    }

    /// Round 14 (design review: "rewards are flat for all 1000 levels while prices grow"): extra coins of a
    /// counted win, RC `reward_level_coins_growth` = `per_100_levels` x floor(level / 100), at most `max`.
    /// Flat: added after the very hard x2 and the boss multiplier, so it never multiplies.
    func levelCoinsGrowth(level: Int) -> Int {
        let cfg = rc.object(.rewardLevelCoinsGrowth)
        return Economy.steppedGrowth(level: level, per100: cfg.int("per_100_levels", 0), cap: cfg.int("max", 0))
    }

    /// `per100` x floor(level / 100), never above `cap` and never negative (0 below level 100).
    nonisolated static func steppedGrowth(level: Int, per100: Int, cap: Int) -> Int {
        guard level >= 100, per100 > 0, cap > 0 else { return 0 }
        return min(cap, (level / 100) * per100)
    }

    /// The every-10th-level chest (RC `level_chest`: 50 coins + 1 booster + 1 common pack, docs/09 9.1).
    /// The booster rotates through the unlocked free-drop boosters (never Rainbow).
    /// Round 14: the coins grow by `coins_per_100_levels` per 100 levels, at most `coins_growth_max` on top.
    func chestReward(forLevel level: Int) -> RewardBundle? {
        let cfg = rc.object(.levelChest)
        let every = max(1, cfg.int("every", 10))
        guard level > 0, level % every == 0 else { return nil }
        let growth = Economy.steppedGrowth(level: level, per100: cfg.int("coins_per_100_levels", 0),
                                           cap: cfg.int("coins_growth_max", 0))
        var r = RewardBundle.coins(cfg.int("coins", 50) + growth)
        for (k, v) in cfg.intMap("packs") where v > 0 { r.packs[k] = v }
        if cfg["packs"] == nil { r.packs[PackType.common.rawValue] = 1 }
        let n = cfg.int("boosters", 1)
        if n > 0 {
            let pool = freeBoosterPool(maxLevel: max(level, store.state.maxLevel))
            let b = pool[(level / every) % pool.count]
            r.boosters[b.rawValue] = n
        }
        return r
    }

    /// Call when "Play" is pressed. Returns the attempt number, or nil if there are no lives.
    /// Lives are taken only on fail/quit (see `loseLife`).
    func startLevel(_ level: Int) -> Int? {
        refreshLives()
        guard hasUnlimitedLives || lives > 0 else {
            Analytics.log(.livesEmpty(level: level, minutesToNext: Int(ceil(Double(secondsToNextLife() ?? 0) / 60))))
            return nil
        }
        var attempt = 1
        store.update { s in
            s.levelAttempts[level, default: 0] += 1
            attempt = s.levelAttempts[level] ?? 1
            s.freeUndosUsed = 0
            s.gemContinuesThisAttempt = 0
            s.attempt = AttemptState(level: level)
            // A paid attempt is in progress until win / fail / quit clears it (kill mid-level, see below).
            s.pendingAttemptLevel = level
        }
        return attempt
    }

    // MARK: Pending attempt (app killed mid-level)

    /// Clears the "paid attempt in progress" marker. Called on every way out of a level (win / fail / quit).
    func clearPendingAttempt() {
        guard store.state.pendingAttemptLevel != nil else { return }
        store.update { $0.pendingAttemptLevel = nil }
    }

    /// Cold launch: a paid attempt still pending means the app was force-quit mid-level. Charges it like a fail
    /// (-1 life, -2 on a boss level via `loseLives(forFailOf:)`, so killing the app never costs less than a fail;
    /// streaks reset; nothing under unlimited lives) and clears the marker.
    /// Free attempts never set the marker, and the normal fail / quit paths clear it, so nothing is charged twice.
    func settlePendingAttemptOnLaunch() {
        guard let level = store.state.pendingAttemptLevel else { return }
        store.update { s in
            s.pendingAttemptLevel = nil
            s.firstTryStreak = 0
            s.failStreak += 1
        }
        loseLives(forFailOf: level)
    }

    /// Whether the start-of-level streak booster is active (3 first-try wins in a row).
    /// v2: the free streak booster is a Net (`streakNetActive`), see Boosters.swift.
    @available(*, deprecated, message: "Use streakNetActive (the streak gift is a Net since v2)")
    var streakBoosterActive: Bool { streakNetActive }

    /// Records a win, grants coins (+ chest, + event tokens), updates progress, stars, streaks and milestones.
    /// Does NOT log level_complete (GameSession does, using `result.levelCoins`).
    @discardableResult
    func completeLevel(level: Int, stars: Int, attempt: Int, durationSec: Int, hardness: Int) -> LevelWinResult {
        completeLevel(level: level, stars: stars, attempt: attempt, durationSec: durationSec, hardness: hardness,
                      options: currentLaunchOptions(level: level))
    }

    /// New stars of the last win over the level's previous best (0 on a plain replay). The weekly
    /// leaderboard counts only these, so replaying easy levels can't farm the weekly gem prize.
    private(set) var lastWinStarGain = 0

    /// v1 body of the win (coins, chest, tokens, progress). `completeLevel(...options:)` wraps it.
    func completeLevelCore(level: Int, stars: Int, attempt: Int, durationSec: Int, hardness: Int,
                           coinsMultiplier: Int, extraTokens: Int) -> LevelWinResult {
        let st = max(1, min(3, stars))
        let previousStars = store.state.levelStars[level] ?? 0
        let firstCompletion = previousStars == 0
        // Replay farm guard: a win that doesn't raise the best stars pays and progresses nothing.
        // Replay crumbs were banked (see `addCrumbCoins`): paid only when this win raises the best stars.
        let bankedCrumbCoins = firstCompletion ? 0 : takeBankedCrumbs(level: level)
        if !firstCompletion && st <= previousStars {
            store.update { s in
                s.pendingAttemptLevel = nil
                s.failStreak = 0
                s.firstTryStreak = attempt == 1 ? s.firstTryStreak + 1 : 0
                s.recentLevelDurations.append(Double(max(1, durationSec)))
                if s.recentLevelDurations.count > 10 {
                    s.recentLevelDurations.removeFirst(s.recentLevelDurations.count - 10)
                }
            }
            lastWinStarGain = 0
            CoreBus.send(.levelReplayed(level: level, stars: st))
            var r = LevelWinResult(level: level, stars: st, isFirstCompletion: false, isNewBestStars: false,
                                   levelCoins: 0, reward: .empty, chest: nil, firstTryStreak: store.state.firstTryStreak)
            r.isReplayNoGain = true
            return r
        }
        let coins = levelRewardCoins(stars: st, hardness: hardness) * max(1, coinsMultiplier)
            + levelCoinsGrowth(level: level)
        var reward = RewardBundle.coins(coins)
        let chest = firstCompletion ? chestReward(forLevel: level) : nil
        if let chest { reward = reward + chest }
        // Event tokens: 1 per win, 2 on hard levels (feeds the pass and daily tasks); bosses +3 on the first win.
        reward = reward + .tokens((hardness >= 1 ? 2 : 1) + max(0, extraTokens))

        var streak = 0
        store.update { s in
            s.pendingAttemptLevel = nil
            s.levelStars[level] = max(previousStars, st)
            if level >= s.maxLevel { s.maxLevel = level + 1 }
            s.levelsCompletedTotal += 1
            s.failStreak = 0
            s.firstTryStreak = attempt == 1 ? s.firstTryStreak + 1 : 0
            streak = s.firstTryStreak
            s.recentLevelDurations.append(Double(max(1, durationSec)))
            if s.recentLevelDurations.count > 10 {
                s.recentLevelDurations.removeFirst(s.recentLevelDurations.count - 10)
            }
        }
        grant(reward, source: .level)
        if bankedCrumbCoins > 0 { earn(.coins, bankedCrumbCoins, source: .crumbs) }
        logMilestones(completedLevel: level)
        lastWinStarGain = max(0, st - previousStars)
        CoreBus.send(.levelWon(level: level, stars: st, hardness: hardness))
        Analytics.refreshUserProperties()
        return LevelWinResult(level: level, stars: st, isFirstCompletion: firstCompletion,
                              isNewBestStars: st > previousStars, levelCoins: coins, reward: reward,
                              chest: chest, firstTryStreak: streak)
    }

    /// "x2 for video" on the win screen: grants the level coins once more.
    func grantWinDouble(levelCoins: Int) {
        earn(.coins, levelCoins, source: .ad)
    }

    /// Player gave up after failing (or quit): minus one life, streak reset.
    func failLevel(level: Int) {
        failLevel(level: level, options: currentLaunchOptions(level: level))
    }

    /// v1 body of a fail (streaks, lives, signal). A boss fail costs 2 lives when the player has 2+ (`failLifeCost`).
    func failLevelCore(level: Int) {
        bankedCrumbs = nil
        store.update { s in
            s.pendingAttemptLevel = nil
            s.firstTryStreak = 0
            s.failStreak += 1
        }
        loseLives(forFailOf: level)
        CoreBus.send(.levelFailed(level: level))
    }

    /// Continue after a fail for coins (`continue_cost_coins`, only the 1st continue of an attempt,
    /// `continue_coins_max_per_attempt`). Logs level_continue (+ k / package, Rescue.swift).
    func continueWithCoins(level: Int) -> Bool {
        guard let offer = continueOffer(level: level), let cost = offer.coinsPrice else { return false }
        guard spend(.coins, cost, item: "continue") else { return false }
        registerContinue(level: level, method: "coins", cost: cost, offer: offer)
        return true
    }

    /// Continue after a fail for a rewarded video (call after the ad reward). Logs level_continue.
    func continueWithAd(level: Int) {
        let offer = continueOffer(level: level)
        registerContinue(level: level, method: "ad", cost: 0, offer: offer)
    }

    /// Free undos per level attempt: 3 up to level 60, then 1; daily / event levels (0): 1.
    /// Single source of truth: `GameSession.defaultFreeUndos(levelId:)` (the session applies it in play).
    nonisolated static func freeUndos(forLevel level: Int) -> Int {
        GameSession.defaultFreeUndos(levelId: level)
    }

    /// Takes one of the level's free undos (`freeUndos(forLevel:)`, reset by `startLevel`).
    /// Returns true and counts it if one is left. GameSession tracks its own free undos in play; this is
    /// for callers outside a session.
    func consumeFreeUndo(level: Int) -> Bool {
        guard store.state.freeUndosUsed < freeUndosIncludingVIP(forLevel: level) else { return false }
        store.update { $0.freeUndosUsed += 1 }
        return true
    }

    /// Crumbs of a replay attempt held until the win shows whether it raised the best stars
    /// (in memory only: keyed by level + attempt number, so a failed / quit / killed replay pays nothing).
    private var bankedCrumbs: (level: Int, attempt: Int, coins: Int)? = nil

    /// Crumbs (gold coins under grime) collected in a level.
    /// Replay farm guard (like `completeLevelCore`): on a replay of an already-won campaign level the crumbs
    /// pay nothing at 3★, otherwise they are banked and paid only if the win raises the best stars.
    func addCrumbCoins(_ n: Int) {
        guard n > 0 else { return }
        let level = store.state.attempt.level
        let previousStars = level > 0 ? (store.state.levelStars[level] ?? 0) : 0
        if previousStars == 0 {
            earn(.coins, n, source: .crumbs)
            return
        }
        guard previousStars < 3 else { return }
        let attempt = store.state.levelAttempts[level] ?? 0
        if let b = bankedCrumbs, b.level == level, b.attempt == attempt {
            bankedCrumbs = (level: level, attempt: attempt, coins: b.coins + n)
        } else {
            bankedCrumbs = (level: level, attempt: attempt, coins: n)
        }
    }

    /// Takes the banked replay crumbs of this level's current attempt (0 if none); always clears the bank.
    private func takeBankedCrumbs(level: Int) -> Int {
        defer { bankedCrumbs = nil }
        guard let b = bankedCrumbs, b.level == level,
              b.attempt == (store.state.levelAttempts[level] ?? 0) else { return 0 }
        return b.coins
    }

    /// Marks the tutorial done (call on tutorial_complete).
    func markTutorialDone() { store.update { $0.tutorialDone = true } }

    // MARK: Paintings

    /// Records a finished fragment. Returns true when this completed the whole painting (all 4).
    @discardableResult
    func recordPaintingFragment(paintingId: String, fragment: Int, totalFragments: Int = 4) -> Bool {
        var completedNow = false
        store.update { s in
            var frags = Set(s.paintingFragments[paintingId] ?? [])
            frags.insert(fragment)
            s.paintingFragments[paintingId] = frags.sorted()
            if frags.count >= totalFragments && !s.completedPaintings.contains(paintingId) {
                s.completedPaintings.append(paintingId)
                completedNow = true
            }
        }
        // docs/10 4.2: a finished "Masterpiece of the week" gives blestki (masterpiece_done).
        if completedNow && PaintingStore.shared.painting(id: paintingId).isMasterpiece {
            earnBlestki(blestkiSourceAmount("masterpiece_done"), source: "masterpiece_done")
        }
        // Round 10: the painting's reward chest (shown on painting_complete). Granted here, once: a painting
        // enters `completedPaintings` only once, so the chest can never be opened twice.
        if completedNow {
            grant(Economy.paintingReward(isMasterpiece: PaintingStore.shared.painting(id: paintingId).isMasterpiece),
                  source: .museum)
        }
        return completedNow
    }

    /// Reward chest of a restored painting (the climax, F2P review round 11): 400 coins (~ half a save) and a
    /// booster; a "Masterpiece of the week" gives 600 coins, a booster and a rare card pack. Museum fame
    /// (`MuseumFame.pointsPainting`) comes on top through `MuseumFame.syncCounters`.
    nonisolated static func paintingReward(isMasterpiece: Bool) -> RewardBundle {
        isMasterpiece
            ? RewardBundle.coins(600) + .booster(.magnifier, 1) + .pack(.rare)
            : RewardBundle.coins(400) + .booster(.magnifier, 1)
    }

    func fragmentsDone(paintingId: String) -> [Int] { store.state.paintingFragments[paintingId] ?? [] }
    func isPaintingComplete(_ paintingId: String) -> Bool { store.state.completedPaintings.contains(paintingId) }

    /// Marks a gallery hall complete and grants a gold pack once. Returns true the first time.
    @discardableResult
    func completeHall(_ hallId: String) -> Bool {
        guard !store.state.completedHalls.contains(hallId) else { return false }
        store.update { $0.completedHalls.append(hallId) }
        grant(.pack(.gold), source: .album)
        return true
    }

    // MARK: Private

    private func logMilestones(completedLevel level: Int) {
        let days = store.state.daysSinceInstall()
        for m in [10, 30, 50, 100] where level >= m && !store.state.milestonesLogged.contains(m) {
            store.update { $0.milestonesLogged.append(m) }
            switch m {
            case 10: Analytics.log(.level10Reached(daysSinceInstall: days))
            case 30: Analytics.log(.level30Reached(daysSinceInstall: days))
            case 50: Analytics.log(.level50Reached(daysSinceInstall: days))
            default: Analytics.log(.level100Reached(daysSinceInstall: days))
            }
        }
    }

    private func startLivesTimer() {
        guard livesTimer == nil else { return }
        livesTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshLives() }
        }
    }
}
