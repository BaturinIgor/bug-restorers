//
//  Album.swift
//  GameCore
//
//  Card album: season, 12 sets x 9 cards (+ weekly ad-exclusive cards),
//  packs with Remote Config odds and guarantees, gold-card block in the last
//  days of a season, duplicates -> collection stars, set / album completion
//  rewards, the star chest, species levels and equipped looks.
//  Content comes from cards_bugs.json in the app bundle.
//

import Foundation
import Combine

// MARK: - Content model (cards_bugs.json)

enum CardPattern: String, Codable, CaseIterable { case none, dots, stripes, spots, zigzag, stars }
enum CardEyes: String, Codable, CaseIterable { case round, sleepy, big }
enum CardAccessory: String, Codable, CaseIterable { case none, crown, hat, bow, glasses, flower, horn }

/// Procedural look of a bug card (drawn by UI/BugShape).
struct CardArt: Codable, Equatable, Hashable {
    /// Main shell color "#RRGGBB".
    var shell: String
    /// Secondary shell color (gradient / pattern).
    var shell2: String
    var pattern: String
    var eyes: String
    var accessory: String
    var glow: Bool

    var patternKind: CardPattern { CardPattern(rawValue: pattern) ?? .none }
    var eyesKind: CardEyes { CardEyes(rawValue: eyes) ?? .round }
    var accessoryKind: CardAccessory { CardAccessory(rawValue: accessory) ?? .none }

    static let placeholder = CardArt(shell: "#C8553D", shell2: "#7A2E22", pattern: "none",
                                     eyes: "round", accessory: "none", glow: false)
}

struct CardDef: Codable, Identifiable, Equatable, Hashable {
    var id: String
    var setId: String
    /// Species id ("ant", "longhorn", "bee", "caterpillar", "scarab", "ladybug").
    var species: String
    /// 1...5 stars.
    var rarity: Int
    var nameEn: String
    var nameRu: String
    var factEn: String
    var factRu: String
    var art: CardArt
    /// Weekly ad-ladder exclusive (not part of the 108 album cards).
    var exclusive: Bool = false
    /// Week number 1...8 for exclusives.
    var week: Int? = nil
    /// Card scene override: "winter_garden" -> card_bg_winter_garden (else card_bg_<setId>).
    var bg: String? = nil

    /// UIArt name of the card's background scene.
    var bgImageName: String { "card_bg_\(bg ?? setId)" }

    /// xcstrings `card.<id>.name` / `card.<id>.fact` when present, else en / ru field.
    var name: String { CoreLocale.content(key: "card.\(id).name", en: nameEn, ru: nameRu) }
    var fact: String { CoreLocale.content(key: "card.\(id).fact", en: factEn, ru: factRu) }
}

extension CardDef {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        setId = c.value(.setId, "")
        species = c.value(.species, "ant")
        rarity = max(1, min(5, c.value(.rarity, 1)))
        nameEn = c.value(.nameEn, id)
        nameRu = c.value(.nameRu, nameEn)
        factEn = c.value(.factEn, "")
        factRu = c.value(.factRu, factEn)
        art = c.value(.art, CardArt.placeholder)
        exclusive = c.value(.exclusive, false)
        week = c.value(.week, nil)
        bg = c.value(.bg, nil)
    }
}

struct CardSetDef: Codable, Identifiable, Equatable {
    var id: String
    var nameEn: String
    var nameRu: String
    /// Theme color "#RRGGBB" for the set tile.
    var color: String
    /// SF Symbol for the set tile.
    var symbol: String
    var reward: RewardBundle

    /// xcstrings `cardset.<id>.name` when present, else en / ru field.
    var name: String { CoreLocale.content(key: "cardset.\(id).name", en: nameEn, ru: nameRu) }
}

struct CardsFile: Codable {
    var season: String
    var seasonNameEn: String
    var seasonNameRu: String
    var sets: [CardSetDef]
    var cards: [CardDef]
}

/// Remote Config `pack_odds`.
struct PackOdds: Codable, Equatable {
    struct Rule: Codable, Equatable {
        var cards: Int
        /// One card of the pack is guaranteed to be at least this rarity.
        var minRarity: Int
        enum CodingKeys: String, CodingKey {
            case cards
            case minRarity = "min_rarity"
        }
    }
    /// Weights for rarity 1...5 (55, 27, 12, 5, 1).
    var rarityWeights: [Double]
    var packs: [String: Rule]

    enum CodingKeys: String, CodingKey {
        case rarityWeights = "rarity_weights"
        case packs
    }

    static let fallback = PackOdds(
        rarityWeights: [55, 27, 12, 5, 1],
        packs: ["single": Rule(cards: 1, minRarity: 1), "common": Rule(cards: 2, minRarity: 1),
                "rare": Rule(cards: 4, minRarity: 3), "gold": Rule(cards: 6, minRarity: 4)])

    func rule(_ p: PackType) -> Rule {
        packs[p.rawValue] ?? PackOdds.fallback.packs[p.rawValue] ?? Rule(cards: 2, minRarity: 1)
    }
}

// MARK: - Results

struct PackCardResult: Identifiable, Equatable {
    var id: String
    var card: CardDef
    var isNew: Bool
    /// Collection stars gained (duplicates only).
    var starsGained: Int
    /// Drawn as a foil copy (Treats.swift, cosmetic shine + blestki).
    var foil: Bool = false
}

struct PackOpenResult: Equatable {
    var packType: PackType
    var source: String
    var cards: [PackCardResult]
    /// Set ids completed by this pack (their rewards are already granted).
    var completedSets: [String]
    var albumCompleted: Bool
    /// Sum of set / album rewards granted by this pack.
    var bonusReward: RewardBundle
}

enum StarChestKind: String, CaseIterable {
    case small, big
    var cost: Int { self == .small ? 300 : 800 }
    var reward: RewardBundle {
        switch self {
        case .small:
            var r = RewardBundle.pack(.rare)
            for b in BoosterID.legacy { r.boosters[b.rawValue] = 1 }
            return r
        case .big:
            var r = RewardBundle.pack(.gold)
            for b in BoosterID.legacy { r.boosters[b.rawValue] = 2 }
            return r
        }
    }
}

// MARK: - Album

@MainActor
final class Album: ObservableObject {
    static let shared = Album()

    private let store: SaveStore
    private let rc: RemoteConfigService
    private let economyRef: Economy?
    private var economy: Economy { economyRef ?? Economy.shared }
    private var cancellables = Set<AnyCancellable>()

    /// Season content.
    private(set) var seasonContentId: String = "spring"
    private(set) var seasonNameEn: String = "Spring"
    private(set) var seasonNameRu: String = "Весна"
    private(set) var sets: [CardSetDef] = []
    /// The 108 album cards (no exclusives).
    private(set) var albumCards: [CardDef] = []
    /// All exclusive cards (weekly ad-exclusives + Winter Tale), weekly ones ordered by week.
    private(set) var exclusives: [CardDef] = []
    /// Set id of the Winter Tale exclusives: event rewards only, never in the weekly ad rotation.
    static let winterSetId = "winter"
    /// Weekly ad-exclusive cards ordered by week (no Winter Tale cards).
    var weeklyExclusives: [CardDef] { exclusives.filter { $0.setId != Album.winterSetId } }
    /// Winter Tale exclusive cards (winter-themed event rewards).
    var winterExclusives: [CardDef] { exclusives.filter { $0.setId == Album.winterSetId } }
    private var byId: [String: CardDef] = [:]

    /// Random source for packs (tests set a seeded generator).
    var rng: CoreRNG = CoreRNG(seed: UInt64.random(in: 0...UInt64.max))
    /// Whether the "double cards" live event is active. Tests may replace it.
    var doubleCardsActive: @MainActor () -> Bool = { false }
    /// Album completion reward (plus a profile frame).
    let albumCompleteReward: RewardBundle = RewardBundle.coins(10_000) + .pack(.gold, 2)

    /// - Parameters:
    ///   - file: content; nil loads cards_bugs.json from Bundle.main.
    ///   - economy: nil uses Economy.shared.
    init(store: SaveStore? = nil, rc: RemoteConfigService? = nil, economy: Economy? = nil, file: CardsFile? = nil) {
        self.store = store ?? SaveStore.shared
        self.rc = rc ?? RemoteConfigService.shared
        self.economyRef = economy
        if store == nil {
            doubleCardsActive = { LiveEvents.shared.isDoubleCardsActive }
        }
        load(file ?? Album.loadBundleFile())
        self.store.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        ensureSeason()
        reconcileCompletedSets()
    }

    // MARK: Loading

    /// Reads cards_bugs.json (or cards_bugs_<season>.json if present) from the main bundle.
    static func loadBundleFile() -> CardsFile? {
        let season = RemoteConfigService.shared.string(.albumSeasonId)
        let names = ["cards_bugs_\(season)", "cards_bugs"]
        for n in names {
            if let url = Bundle.main.url(forResource: n, withExtension: "json"),
               let data = try? Data(contentsOf: url) {
                do {
                    return try JSONDecoder().decode(CardsFile.self, from: data)
                } catch {
                    print("[Album] \(n).json decode error: \(error)")
                }
            }
        }
        print("[Album] cards_bugs.json not found in bundle; album is empty")
        return nil
    }

    private func load(_ file: CardsFile?) {
        guard let file else { return }
        seasonContentId = file.season
        seasonNameEn = file.seasonNameEn
        seasonNameRu = file.seasonNameRu
        sets = file.sets
        albumCards = file.cards.filter { !$0.exclusive }
        exclusives = file.cards.filter { $0.exclusive }.sorted { ($0.week ?? Int.max, $0.id) < ($1.week ?? Int.max, $1.id) }
        var map: [String: CardDef] = [:]
        for c in file.cards { map[c.id] = c }
        byId = map
    }

    // MARK: Season

    var seasonName: String {
        if let t = displayTheme {
            return CoreLocale.content(key: "season.\(t.theme).name", en: t.en, ru: t.ru)
        }
        return CoreLocale.content(key: "season.\(seasonContentId).name", en: seasonNameEn, ru: seasonNameRu)
    }

    /// Display theme that overrides the content file's season name. Season ids are persisted (`album.seasonId`;
    /// a new id wipes album progress, and the year album counts sets by id), so the first season keeps the id
    /// "spring" and its cards_bugs.json content but is shown as "Winter": it runs ~8 weeks from install-season
    /// start (2026-12-14) to `firstSeasonEnd` (2027-02-08). A later season with the same id and a later end
    /// date shows its own content name again.
    static let firstSeasonEnd = ISODate.parse("2027-02-08T00:00:00Z")
    static let firstSeasonThemes: [String: (theme: String, en: String, ru: String)] = ["spring": ("winter", "Winter", "Зима")]

    var displayTheme: (theme: String, en: String, ru: String)? {
        guard let t = Album.firstSeasonThemes[seasonId], let end = seasonEnd, let first = Album.firstSeasonEnd,
              end <= first else { return nil }
        return t
    }
    var seasonId: String { rc.string(.albumSeasonId) }

    /// Scene behind the season header: the spring garden (card_bg_spring, art 308) while the "spring" content is
    /// shown as spring (not during the first season's winter display). Nil for other seasons.
    var seasonBackgroundName: String? {
        displayTheme == nil && seasonContentId == "spring" ? "card_bg_spring" : nil
    }
    var seasonEnd: Date? { rc.date(.albumSeasonEnd) }
    var seasonStart: Date? {
        seasonEnd.map { $0.addingTimeInterval(-Double(max(1, rc.int(.albumSeasonWeeks))) * 7 * 86_400) }
    }

    func daysSinceSeasonStart(now: Date = Date()) -> Int {
        guard let s = seasonStart else { return 0 }
        return max(0, Int(now.timeIntervalSince(s) / 86_400))
    }

    /// Seconds left in the season (0 when ended or unknown).
    func secondsLeftInSeason(now: Date = Date()) -> TimeInterval {
        guard let e = seasonEnd else { return 0 }
        return max(0, e.timeIntervalSince(now))
    }

    /// Gold cards (4-5 stars) cannot drop from single/common packs in the last `gold_block_last_days`.
    func isGoldBlocked(now: Date = Date()) -> Bool {
        guard seasonEnd != nil else { return false }
        let left = secondsLeftInSeason(now: now)
        return left > 0 && left <= Double(rc.int(.goldBlockLastDays)) * 86_400
    }

    /// Records sets that are complete by their cards but missing from `completedSets` (cards granted outside
    /// `applyCard`, e.g. older saves or a seeded save). Round-12 review: "First set 0/1" while three sets were
    /// 9/9 in the album, because the achievement reads `completedSets` and the album reads the cards.
    /// Only the record (no set rewards are paid here, so nothing can be paid twice). Returns the added set ids.
    @discardableResult
    func reconcileCompletedSets() -> [String] {
        let done = store.state.album.completedSets
        let missing = sets.map(\.id).filter { !done.contains($0) && isSetComplete($0) }
        guard !missing.isEmpty else { return [] }
        store.update { s in
            for id in missing where !s.album.completedSets.contains(id) { s.album.completedSets.append(id) }
        }
        return missing
    }

    /// Resets per-season progress when Remote Config switches to a new season id.
    func ensureSeason() {
        let id = seasonId
        guard store.state.album.seasonId != id else { return }
        store.update { s in
            s.album.seasonId = id
            s.album.cards = [:]
            s.album.completedSets = []
            s.album.albumCompleted = false
            s.album.unseenCards = []
        }
    }

    // MARK: Queries

    func card(id: String) -> CardDef? { byId[id] }
    func cards(inSet setId: String) -> [CardDef] { albumCards.filter { $0.setId == setId } }
    func copies(of cardId: String) -> Int { store.state.album.cards[cardId] ?? 0 }
    func isOwned(_ cardId: String) -> Bool { copies(of: cardId) > 0 }
    func ownedCount(inSet setId: String) -> Int { cards(inSet: setId).filter { isOwned($0.id) }.count }
    func isSetComplete(_ setId: String) -> Bool {
        let c = cards(inSet: setId)
        return !c.isEmpty && c.allSatisfy { isOwned($0.id) }
    }
    var uniqueOwnedCount: Int { albumCards.filter { isOwned($0.id) }.count }
    var totalCards: Int { albumCards.count }
    /// 0...1 album completion.
    var progress: Double { totalCards == 0 ? 0 : Double(uniqueOwnedCount) / Double(totalCards) }
    var isAlbumComplete: Bool { store.state.album.albumCompleted }
    var unseenCount: Int { store.state.album.unseenCards.count }
    func isUnseen(_ cardId: String) -> Bool { store.state.album.unseenCards.contains(cardId) }

    /// Removes the "NEW" badge.
    func markSeen(_ cardId: String) {
        guard isUnseen(cardId) else { return }
        store.update { $0.album.unseenCards.removeAll { $0 == cardId } }
    }

    // MARK: Odds

    var odds: PackOdds { rc.json(.packOdds, as: PackOdds.self) ?? PackOdds.fallback }

    /// Percent per rarity (1...5) for a normal slot of this pack type (shown by the "Odds" button).
    func oddsTable(for type: PackType, now: Date = Date()) -> [(rarity: Int, percent: Double)] {
        let w = effectiveWeights(for: type, minRarity: 1, now: now)
        let total = w.reduce(0, +)
        var table: [(rarity: Int, percent: Double)] = []
        for r in 1...5 {
            table.append((rarity: r, percent: total > 0 ? w[r - 1] / total * 100 : 0))
        }
        return table
    }

    /// Cards in a pack of this type (x2 during the "double" event).
    func cardsPerPack(_ type: PackType) -> Int {
        let n = max(1, odds.rule(type).cards)
        return doubleCardsActive() ? n * 2 : n
    }

    /// Minimum rarity guaranteed for one card of the pack.
    func guaranteedRarity(_ type: PackType) -> Int { odds.rule(type).minRarity }

    /// Call when the "Odds" sheet opens.
    func logOddsView(_ type: PackType) { Analytics.log(.packOddsView(packType: type.rawValue)) }

    // MARK: Packs

    /// Opens a pending pack (from rewards / IAP). Returns nil if there is none of that type.
    func openPendingPack(_ type: PackType, source: String = "pending") -> PackOpenResult? {
        guard economy.takePendingPack(type) else { return nil }
        return openPack(type, source: source)
    }

    /// The first pending pack type (best first), if any.
    var nextPendingPack: PackType? {
        for t in [PackType.gold, .rare, .common, .single] where economy.pendingPackCount(t) > 0 { return t }
        return nil
    }

    /// Opens a pack immediately (draws, applies, grants set/album rewards, logs pack_open & card_received).
    @discardableResult
    func openPack(_ type: PackType, source: String, now: Date = Date()) -> PackOpenResult {
        ensureSeason()
        Analytics.log(.packOpen(packType: type.rawValue, source: source))
        let drawn = drawCards(type, now: now)
        var results: [PackCardResult] = []
        var completed: [String] = []
        var albumDone = false
        var bonus = RewardBundle()
        for (i, card) in drawn.enumerated() {
            let r = applyCard(card, source: source, index: i)
            var res = r.result
            res.foil = Foil.roll(card: card, store: store, economy: economy)
            results.append(res)
            completed += r.completedSets
            albumDone = albumDone || r.albumCompleted
            bonus = bonus + r.bonus
        }
        updateAlbumUserProperty()
        CoreBus.send(.cardsChanged)
        DailyTaskHook.report(.openPack)
        return PackOpenResult(packType: type, source: source, cards: results, completedSets: completed,
                              albumCompleted: albumDone, bonusReward: bonus)
    }

    /// Draws the cards of a pack without applying them (pure apart from the RNG).
    func drawCards(_ type: PackType, now: Date = Date()) -> [CardDef] {
        guard !albumCards.isEmpty else { return [] }
        let count = cardsPerPack(type)
        let minR = guaranteedRarity(type)
        var out: [CardDef] = []
        for i in 0..<count {
            // The guaranteed card is the last one (best reveal at the end).
            let isGuaranteedSlot = (i == count - 1) && minR > 1
            let rarity = rollRarity(type: type, minRarity: isGuaranteedSlot ? minR : 1, now: now)
            out.append(pickCard(rarity: rarity))
        }
        // Common packs always bring at least one card of a set the player has not completed yet.
        if type == .common { ensureIncompleteSetCard(&out, now: now) }
        return out
    }

    /// Replaces the first card with a card (same rarity, else the nearest lower, else higher unless gold-blocked)
    /// from a set that is not complete yet, when no drawn card is from such a set. No-op when every set is done.
    func ensureIncompleteSetCard(_ cards: inout [CardDef], now: Date = Date()) {
        guard !cards.isEmpty else { return }
        let open = Set(sets.map { $0.id }.filter { !isSetComplete($0) })
        guard !open.isEmpty, !cards.contains(where: { open.contains($0.setId) }) else { return }
        let pool = albumCards.filter { open.contains($0.setId) }
        let r0 = cards[0].rarity
        let goldBlocked = isGoldBlocked(now: now)
        for delta in [0, -1, -2, -3, -4, 1, 2, 3, 4] {
            let r = r0 + delta
            if delta > 0 && goldBlocked && r >= 4 { continue }
            let c = pool.filter { $0.rarity == r }
            if !c.isEmpty { cards[0] = c[rng.int(c.count)]; return }
        }
    }

    /// Grants a specific card (event / ladder rewards). Returns the result, nil if unknown id.
    @discardableResult
    func grantCard(_ cardId: String, source: String) -> PackCardResult? {
        guard let card = byId[cardId] else { return nil }
        let r = applyCard(card, source: source, index: 0)
        updateAlbumUserProperty()
        CoreBus.send(.cardsChanged)
        return r.result
    }

    /// The ad-exclusive card of the current season week.
    func weeklyExclusive(now: Date = Date()) -> CardDef? {
        let weekly = weeklyExclusives
        guard !weekly.isEmpty else { return nil }
        let week = min(weekly.count - 1, daysSinceSeasonStart(now: now) / 7)
        return weekly[max(0, week)]
    }

    /// Grants this week's exclusive card (ad ladder step 25).
    @discardableResult
    func grantWeeklyExclusive(source: String) -> PackCardResult? {
        guard let c = weeklyExclusive() else { return nil }
        return grantCard(c.id, source: source)
    }

    /// Grants the first exclusive the player does not own yet (event rewards), else this week's.
    /// A winter-themed event (`theme == EventCalendar.winterTheme`) prefers an unowned Winter Tale card;
    /// other events never give Winter Tale cards.
    @discardableResult
    func grantEventExclusive(source: String, theme: String? = nil) -> PackCardResult? {
        if theme == EventCalendar.winterTheme, let c = winterExclusives.first(where: { !isOwned($0.id) }) {
            return grantCard(c.id, source: source)
        }
        if let c = weeklyExclusives.first(where: { !isOwned($0.id) }) { return grantCard(c.id, source: source) }
        return grantWeeklyExclusive(source: source)
    }

    // MARK: Star chest

    /// When the next star chest can be opened (nil = now).
    var starChestAvailableAt: Date? {
        guard let last = store.state.album.lastStarChestAt else { return nil }
        let next = last.addingTimeInterval(86_400)
        return next > Date() ? next : nil
    }

    /// Gems to skip the 24 h star chest timer now (nil when the chest is not on a timer).
    /// RC `gems_star_chest_skip_per_hour` per started hour, at least 5.
    func starChestSkipCostGems(now: Date = Date()) -> Int? {
        guard let last = store.state.album.lastStarChestAt else { return nil }
        let left = last.addingTimeInterval(86_400).timeIntervalSince(now)
        guard left > 0 else { return nil }
        let hours = Int(ceil(left / 3_600))
        return max(5, hours * max(1, rc.int(.gemsStarChestSkipPerHour)))
    }

    /// Skips the star chest timer for gems. False if nothing to skip or not enough gems.
    @discardableResult
    func skipStarChestTimerWithGems(now: Date = Date()) -> Bool {
        guard let cost = starChestSkipCostGems(now: now) else { return false }
        guard economy.spend(.gems, cost, item: "star_chest_skip") else { return false }
        store.update { $0.album.lastStarChestAt = nil }
        return true
    }

    func canOpenStarChest(_ kind: StarChestKind) -> Bool {
        starChestAvailableAt == nil && economy.collectionStars >= kind.cost
    }

    /// Spends stars and grants the chest (packs go to pending packs). Once per 24 h.
    func openStarChest(_ kind: StarChestKind) -> RewardBundle? {
        guard canOpenStarChest(kind) else { return nil }
        guard economy.spend(.stars, kind.cost, item: "star_chest_\(kind.rawValue)") else { return nil }
        store.update { s in
            s.album.lastStarChestAt = Date()
            s.album.starChestsOpened += 1
        }
        var reward = kind.reward
        // docs/09 1.4: every other big chest adds a silver joker.
        if kind == .big {
            let bigOpened = store.state.album.bigStarChestsOpened + 1
            store.update { $0.album.bigStarChestsOpened = bigOpened }
            if bigOpened % 2 == 0 { reward.jokers[JokerKind.silver.rawValue] = 1 }
        }
        economy.grant(reward, source: .chest)
        Analytics.log(.starChestOpen(chest: kind.rawValue, starsSpent: kind.cost))
        return reward
    }

    // MARK: Species levels & looks

    /// Unique owned cards of a species (album + exclusives).
    func uniqueCards(ofSpecies species: String) -> Int {
        (albumCards + exclusives).filter { $0.species == species && isOwned($0.id) }.count
    }

    /// Level 1...5 from unique cards: 0-2 -> 1, 3-5 -> 2, 6-9 -> 3, 10-14 -> 4, 15+ -> 5.
    nonisolated static func speciesLevel(forUniqueCount n: Int) -> Int {
        switch n {
        case ..<3: return 1
        case 3...5: return 2
        case 6...9: return 3
        case 10...14: return 4
        default: return 5
        }
    }

    func speciesLevel(_ species: String) -> Int { Album.speciesLevel(forUniqueCount: uniqueCards(ofSpecies: species)) }

    /// The single species that gets +1 charge on a level (level >= 3, highest level wins),
    /// or nil. Respects RC `species_bonus_enabled`. `among` = species present on the level.
    func bonusChargeSpecies(among species: [String]) -> String? {
        guard rc.bool(.speciesBonusEnabled) else { return nil }
        var best: (String, Int)? = nil
        for sp in species {
            let lvl = speciesLevel(sp)
            guard lvl >= 3 else { continue }
            if let b = best, b.1 >= lvl { continue }
            best = (sp, lvl)
        }
        return best?.0
    }

    /// Level 5 species use the golden look with a special animation.
    func isGoldenLook(_ species: String) -> Bool {
        rc.bool(.speciesBonusEnabled) && speciesLevel(species) >= 5
    }

    /// "Take into squad": equips an owned card as the active look of its species.
    @discardableResult
    func equip(_ cardId: String) -> Bool {
        guard let card = byId[cardId], isOwned(cardId) else { return false }
        store.update { $0.equippedSkins[card.species] = cardId }
        Analytics.log(.cardEquip(cardId: cardId, species: card.species))
        return true
    }

    func equippedCard(for species: String) -> CardDef? {
        guard let id = store.state.equippedSkins[species] else { return nil }
        return byId[id]
    }

    /// Equipped exclusive skin (VIP / pass / shop / legend) of a species, if any.
    func equippedSkin(for species: String) -> SkinDef? {
        guard let id = store.state.equippedSkins[species], let def = SkinCatalog.skin(id),
              def.speciesList.contains(species) else { return nil }
        return def
    }

    /// Look to draw for a species: equipped card or skin art, or nil for the default look.
    func equippedArt(for species: String) -> CardArt? {
        equippedCard(for: species)?.art ?? equippedSkin(for: species)?.art
    }

    /// Equips an owned exclusive skin as the active look of its species. Logs card_equip.
    @discardableResult
    func equipSkin(_ skinId: String) -> Bool {
        guard let def = SkinCatalog.skin(skinId), store.state.ownedSkins.contains(skinId) else { return false }
        // v2: a mythic skin equips on every species it has a look for.
        store.update { s in for sp in def.speciesList { s.equippedSkins[sp] = skinId } }
        Analytics.log(.cardEquip(cardId: skinId, species: def.species))
        Analytics.log(.skinEquipped(skin: skinId, rarity: def.rarity.rawValue))
        return true
    }

    // MARK: Analytics helpers

    func logAlbumOpen(setId: String = "all") { Analytics.log(.albumOpen(setId: setId)) }
    func logCardView(_ cardId: String) { Analytics.log(.cardView(cardId: cardId)) }

    // MARK: Private

    private func effectiveWeights(for type: PackType, minRarity: Int, now: Date) -> [Double] {
        var w = odds.rarityWeights
        if w.count < 5 { w += Array(repeating: 0, count: 5 - w.count) }
        w = Array(w.prefix(5)).map { max(0, $0) }
        for r in 1...5 where r < minRarity { w[r - 1] = 0 }
        if (type == .common || type == .single) && minRarity < 4 && isGoldBlocked(now: now) {
            w[3] = 0
            w[4] = 0
        }
        if w.reduce(0, +) <= 0 {
            // Degenerate config: fall back to the minimum rarity.
            w = [0, 0, 0, 0, 0]
            w[max(0, min(4, minRarity - 1))] = 1
        }
        return w
    }

    private func rollRarity(type: PackType, minRarity: Int, now: Date) -> Int {
        let w = effectiveWeights(for: type, minRarity: minRarity, now: now)
        let total = w.reduce(0, +)
        var x = rng.nextDouble() * total
        for r in 1...5 {
            x -= w[r - 1]
            if x < 0 { return r }
        }
        return max(1, minRarity)
    }

    private func pickCard(rarity: Int) -> CardDef {
        // Exact rarity first, then the nearest available (lower first so guarantees never exceed config).
        for delta in [0, -1, 1, -2, 2, -3, 3, -4, 4] {
            let r = rarity + delta
            let pool = albumCards.filter { $0.rarity == r }
            if !pool.isEmpty { return pool[rng.int(pool.count)] }
        }
        return albumCards[rng.int(albumCards.count)]
    }

    private struct ApplyResult {
        var result: PackCardResult
        var completedSets: [String]
        var albumCompleted: Bool
        var bonus: RewardBundle
    }

    private func applyCard(_ card: CardDef, source: String, index: Int) -> ApplyResult {
        let before = copies(of: card.id)
        let isNew = before == 0
        store.update { s in
            s.album.cards[card.id, default: 0] += 1
            if isNew && !s.album.unseenCards.contains(card.id) { s.album.unseenCards.append(card.id) }
        }
        var stars = 0
        if !isNew {
            stars = card.rarity
            economy.earn(.stars, stars, source: .album)
        }
        Analytics.log(.cardReceived(cardId: card.id, setId: card.setId, rarity: card.rarity, isNew: isNew, source: source))

        var completed: [String] = []
        var albumDone = false
        var bonus = RewardBundle()
        if isNew && !card.exclusive,
           !store.state.album.completedSets.contains(card.setId),
           isSetComplete(card.setId) {
            store.update { $0.album.completedSets.append(card.setId) }
            completed.append(card.setId)
            if let set = sets.first(where: { $0.id == card.setId }) {
                economy.grant(set.reward, source: .album)
                bonus = bonus + set.reward
            }
            // Gems for a set (RC `gems_album_set`).
            let setGems = max(0, rc.int(.gemsAlbumSet))
            if setGems > 0 {
                economy.earn(.gems, setGems, source: .album)
                bonus = bonus + .gems(setGems)
            }
            Analytics.log(.setComplete(setId: card.setId, daysSinceSeasonStart: daysSinceSeasonStart()))
            CoreBus.send(.setCompleted(seasonId: seasonId, setId: card.setId))
            if !store.state.album.albumCompleted, !sets.isEmpty, sets.allSatisfy({ isSetComplete($0.id) }) {
                let frame = "frame_\(seasonId)"
                store.update { s in
                    s.album.albumCompleted = true
                    if !s.album.profileFrames.contains(frame) { s.album.profileFrames.append(frame) }
                }
                economy.grant(albumCompleteReward, source: .album)
                bonus = bonus + albumCompleteReward
                let albumGems = max(0, rc.int(.gemsAlbumComplete))
                if albumGems > 0 {
                    economy.earn(.gems, albumGems, source: .album)
                    bonus = bonus + .gems(albumGems)
                }
                albumDone = true
                Analytics.log(.albumComplete(seasonId: seasonId, daysSinceSeasonStart: daysSinceSeasonStart()))
            }
        }
        let result = PackCardResult(id: "\(index)-\(card.id)-\(before)", card: card, isNew: isNew, starsGained: stars)
        return ApplyResult(result: result, completedSets: completed, albumCompleted: albumDone, bonus: bonus)
    }

    private func updateAlbumUserProperty() {
        Analytics.setUserProperty(.albumProgress, Analytics.albumBucket(percent: progress * 100))
    }
}

// MARK: - Locale

/// Languages shipped in Localizable.xcstrings (+ "system" = follow the device).
/// Raw values are the .lproj / xcstrings codes.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case en, ru, de, fr, es, it
    case ptBR = "pt-BR"
    case nl, ja, ko
    case zhHans = "zh-Hans"
    case zhHant = "zh-Hant"
    case tr, pl, sv
    case indonesian = "id"
    case th, vi, uk, ar

    var id: String { rawValue }

    /// The 20 real languages (no `.system`), in Settings order.
    static var supported: [AppLanguage] { allCases.filter { $0 != .system } }

    /// Name of the language in that language (Settings picker). `.system` is localized by the UI.
    var nativeName: String {
        switch self {
        case .system: return "System"
        case .en: return "English"
        case .ru: return "Русский"
        case .de: return "Deutsch"
        case .fr: return "Français"
        case .es: return "Español"
        case .it: return "Italiano"
        case .ptBR: return "Português (Brasil)"
        case .nl: return "Nederlands"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .zhHans: return "简体中文"
        case .zhHant: return "繁體中文"
        case .tr: return "Türkçe"
        case .pl: return "Polski"
        case .sv: return "Svenska"
        case .indonesian: return "Bahasa Indonesia"
        case .th: return "ไทย"
        case .vi: return "Tiếng Việt"
        case .uk: return "Українська"
        case .ar: return "العربية"
        }
    }

    var isRightToLeft: Bool { self == .ar }

    /// Best supported language for a BCP-47 identifier ("pt-PT" -> pt-BR, "zh-HK" -> zh-Hant,
    /// "zh-Hans-CN" / "zh-CN" -> zh-Hans, "nb" -> nil). Nil when nothing matches.
    static func match(_ identifier: String) -> AppLanguage? {
        let id = identifier.replacingOccurrences(of: "_", with: "-")
        let parts = id.split(separator: "-").map { String($0) }
        guard let lang = parts.first?.lowercased(), !lang.isEmpty else { return nil }
        let rest = parts.dropFirst().map { $0.lowercased() }
        switch lang {
        case "zh":
            if rest.contains("hant") { return .zhHant }
            if rest.contains("hans") { return .zhHans }
            if rest.contains(where: { ["tw", "hk", "mo"].contains($0) }) { return .zhHant }
            return .zhHans
        case "pt": return .ptBR
        case "in": return .indonesian      // legacy code for Indonesian
        default:
            guard let l = AppLanguage(rawValue: lang), l != .system else { return nil }
            return l
        }
    }

    /// First match in the device's preferred languages, else English.
    static func bestSystemMatch(_ preferred: [String] = Locale.preferredLanguages) -> AppLanguage {
        for p in preferred { if let l = match(p) { return l } }
        return .en
    }
}

/// Language choice shared by content models (nonisolated; stored in UserDefaults).
enum CoreLocale {
    private static let key = "GameCore.languageOverride"

    /// "system" or an `AppLanguage` code. Settings writes it (see `SettingsStore`).
    static var languageOverride: String {
        get { UserDefaults.standard.string(forKey: key) ?? "system" }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    /// Effective language: the in-app choice, else the best match of `Locale.preferredLanguages`.
    /// An unknown stored code is treated as "system".
    static var language: AppLanguage {
        if let l = AppLanguage(rawValue: languageOverride), l != .system { return l }
        return AppLanguage.bestSystemMatch()
    }

    /// Code of the effective language ("en", "ru", "pt-BR", "zh-Hant", "ar", ...): .lproj name.
    static var languageCode: String { language.rawValue }

    /// Locale for formatting (numbers, dates) in the effective language.
    static var locale: Locale { Locale(identifier: languageCode) }

    static var isRightToLeft: Bool { language.isRightToLeft }

    /// True only when the effective language is Russian.
    @available(*, deprecated, message: "Use CoreLocale.language / L() / CoreLocale.content(key:en:ru:)")
    static var isRussian: Bool { language == .ru }

    // MARK: Bundles

    private static let bundleLock = NSLock()
    private static var bundleCache: [String: Bundle] = [:]

    /// `<code>.lproj` bundle of `code` (nil when the app does not ship it).
    static func lprojBundle(for code: String) -> Bundle? {
        bundleLock.lock(); defer { bundleLock.unlock() }
        if let b = bundleCache[code] { return b }
        guard let path = Bundle.main.path(forResource: code, ofType: "lproj"), let b = Bundle(path: path) else { return nil }
        bundleCache[code] = b
        return b
    }

    /// Bundle of the effective language, else en.lproj, else the main bundle.
    static var bundle: Bundle { lprojBundle(for: languageCode) ?? lprojBundle(for: "en") ?? Bundle.main }

    /// Localizable string of `key` in the effective language, then English; nil when neither has it.
    static func lookup(_ key: String) -> String? {
        guard !key.isEmpty else { return nil }
        for code in [languageCode, "en"] {
            guard let b = lprojBundle(for: code) else { continue }
            let s = b.localizedString(forKey: key, value: nil, table: "Localizable")
            if s != key { return s }
        }
        let s = Bundle.main.localizedString(forKey: key, value: nil, table: "Localizable")
        return s == key ? nil : s
    }

    /// Content text (cards, sets, paintings): the xcstrings key when the catalog has it,
    /// else the `ru` field in Russian and the `en` field in every other language.
    /// Order: key in the effective language; `ru` field (Russian only); key in English; `en` field.
    static func content(key: String, en: String, ru: String?) -> String {
        if let b = lprojBundle(for: languageCode) {
            let s = b.localizedString(forKey: key, value: nil, table: "Localizable")
            if s != key { return s }
        }
        if language == .ru, let ruText = ru, !ruText.isEmpty { return ruText }
        return lookup(key) ?? en
    }
}
