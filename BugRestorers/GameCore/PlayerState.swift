//
//  PlayerState.swift
//  GameCore
//
//  The single Codable save model. Every field has a default value and every
//  struct decodes missing keys with that default, so adding a field in a later
//  version never breaks an old save file.
//

import Foundation

// MARK: - Tolerant decoding helper

extension KeyedDecodingContainer {
    /// Decodes `key` if present and valid, otherwise returns `fallback`.
    /// A key that is in the JSON but does not decode (its type changed, a nested struct lost a required key) also
    /// gives `fallback`; while a save is being decoded that case is recorded in `SaveDecodeLog`, so the app reports
    /// `save_field_fallback` instead of resetting a piece of progress in silence.
    func value<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        do {
            // Missing key or JSON null: the default (a field added in a later version).
            guard let result = try decodeIfPresent(T.self, forKey: key) else { return fallback }
            return result
        } catch {
            SaveDecodeLog.note(path: codingPath + [key], error: error)
            return fallback
        }
    }
}

/// A save field that was present in the JSON but could not be decoded: its default was used instead.
struct SaveFieldFallback: Equatable {
    /// Dotted path of the field; array indexes and numeric dictionary keys are "#"
    /// ("boosters", "museum.rooms.lobby.chosen", "daily.tasks.#.target"). "_file" = the whole file was unreadable.
    let field: String
    /// type_mismatch / key_missing / value_missing / corrupted / unreadable / other.
    let reason: String
}

/// Collects `SaveFieldFallback`s while a save is decoded (`SaveStore.decodeReporting`). The tolerant
/// `value(_:_:)` helper also decodes Remote Config objects: outside `collect` nothing is recorded.
/// Decoding is synchronous, so the collector lives in the decoding thread's dictionary (no locks, no actor).
enum SaveDecodeLog {
    private static let threadKey = "BugRestorers.SaveDecodeLog"
    /// Distinct fields kept per decode (a broken array would otherwise repeat one path hundreds of times).
    static let maxFields = 20

    private final class Collector {
        var items: [SaveFieldFallback] = []
    }

    /// Runs `body`; returns its result and the fields that fell back to their default meanwhile.
    static func collect<T>(_ body: () -> T) -> (T, [SaveFieldFallback]) {
        let dict = Thread.current.threadDictionary
        let outer = dict[threadKey]
        let collector = Collector()
        dict[threadKey] = collector
        let out = body()
        if let outer { dict[threadKey] = outer } else { dict.removeObject(forKey: threadKey) }
        return (out, collector.items)
    }

    static func note(path: [CodingKey], error: Error) {
        guard let collector = Thread.current.threadDictionary[threadKey] as? Collector else { return }
        let field = path.map { $0.intValue != nil ? "#" : $0.stringValue }.joined(separator: ".")
        guard collector.items.count < maxFields, !collector.items.contains(where: { $0.field == field }) else { return }
        collector.items.append(SaveFieldFallback(field: field, reason: reason(error)))
    }

    static func reason(_ error: Error) -> String {
        guard let e = error as? DecodingError else { return "other" }
        switch e {
        case .typeMismatch: return "type_mismatch"
        case .keyNotFound: return "key_missing"
        case .valueNotFound: return "value_missing"
        case .dataCorrupted: return "corrupted"
        @unknown default: return "other"
        }
    }
}

// MARK: - Settings

/// User-facing settings (Settings screen).
struct PlayerSettings: Codable, Equatable {
    var soundOn: Bool = true
    var musicOn: Bool = true
    var vibrationOn: Bool = true
    var notificationsOn: Bool = true
    /// "system" or an `AppLanguage` code ("en", "ru", "pt-BR", "zh-Hant", "ar", ...).
    var language: String = "system"
    /// Color-blind mode: stronger grime patterns on the board.
    var colorBlindMode: Bool = false
    var playerName: String = ""
    /// Round 14 "Fewer effects": every decorative loop is paused (`Perf.decorOff`) and rewards are credited
    /// at once, without the LiveJuice flights / hops. Off by default; old saves decode it as false.
    var lessEffects: Bool = false
}

extension PlayerSettings {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        soundOn = c.value(.soundOn, true)
        musicOn = c.value(.musicOn, true)
        vibrationOn = c.value(.vibrationOn, true)
        notificationsOn = c.value(.notificationsOn, true)
        language = c.value(.language, "system")
        colorBlindMode = c.value(.colorBlindMode, false)
        playerName = c.value(.playerName, "")
        lessEffects = c.value(.lessEffects, false)
    }
}

// MARK: - Purchases

struct PurchaseState: Codable, Equatable {
    var noAds: Bool = false
    var purchaseCount: Int = 0
    var lastPurchaseDate: Date? = nil
    /// Sum of purchase values in the store currency (approximation of USD for payer_type).
    var totalSpent: Double = 0
    var starterPackBought: Bool = false
    /// When the starter offer was first shown (it is available for 48 h after that).
    var starterOfferFirstShownAt: Date? = nil
    /// Transaction ids already granted (protects consumables from double grant).
    var processedTransactionIds: [String] = []
    /// `event_pass` bought while no pass event was active: applied to the next pass.
    var pendingPassGold: Bool = false
    /// `event_pass_platinum` / `event_pass_upgrade` bought while no pass event was active.
    var pendingPassPlatinum: Bool = false
    /// Gem pack product ids that already received the first-purchase bonus (x2).
    var gemPackBonusUsed: [String] = []
    /// Live event id the last shown "almost done" offer was for (`event_finish` finishes exactly that one).
    var eventFinishTargetId: String? = nil
    /// Gems inside the paid gem piggy bank (GemPiggy.swift, IAP gem_piggy): + per level win, emptied on purchase.
    var gemPiggy: Int = 0
}

extension PurchaseState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        noAds = c.value(.noAds, false)
        purchaseCount = c.value(.purchaseCount, 0)
        lastPurchaseDate = c.value(.lastPurchaseDate, nil)
        totalSpent = c.value(.totalSpent, 0)
        starterPackBought = c.value(.starterPackBought, false)
        starterOfferFirstShownAt = c.value(.starterOfferFirstShownAt, nil)
        processedTransactionIds = c.value(.processedTransactionIds, [])
        pendingPassGold = c.value(.pendingPassGold, false)
        pendingPassPlatinum = c.value(.pendingPassPlatinum, false)
        gemPackBonusUsed = c.value(.gemPackBonusUsed, [])
        eventFinishTargetId = c.value(.eventFinishTargetId, nil)
        gemPiggy = c.value(.gemPiggy, 0)
    }
}

// MARK: - Album

/// Album progress for the current season.
struct AlbumState: Codable, Equatable {
    var seasonId: String = ""
    /// cardId -> number of copies owned (1 = owned once, 2+ = has duplicates already converted to stars).
    var cards: [String: Int] = [:]
    var completedSets: [String] = []
    var albumCompleted: Bool = false
    /// Cards received but not yet viewed in the album (for "NEW" badges).
    var unseenCards: [String] = []
    var lastStarChestAt: Date? = nil
    var starChestsOpened: Int = 0
    /// Profile frames earned by completing albums (persist across seasons).
    var profileFrames: [String] = []
    /// v2: big star chests opened (every other one adds a silver joker).
    var bigStarChestsOpened: Int = 0
}

extension AlbumState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        seasonId = c.value(.seasonId, "")
        cards = c.value(.cards, [:])
        completedSets = c.value(.completedSets, [])
        albumCompleted = c.value(.albumCompleted, false)
        unseenCards = c.value(.unseenCards, [])
        lastStarChestAt = c.value(.lastStarChestAt, nil)
        starChestsOpened = c.value(.starChestsOpened, 0)
        profileFrames = c.value(.profileFrames, [])
        bigStarChestsOpened = c.value(.bigStarChestsOpened, 0)
    }
}

// MARK: - Daily systems

struct DailyTaskProgress: Codable, Equatable, Identifiable {
    var id: String
    /// DailyTaskKind raw value.
    var kind: String
    var target: Int
    var progress: Int = 0
    var claimed: Bool = false
    var rewardTokens: Int = 5
    /// v2: coins per task (`daily_tasks_reward.coins_per_task`).
    var rewardCoins: Int = 0
    var isDone: Bool { progress >= target }
    /// The bonus "watch a video" task: its own reward, never needed for the all-tasks chest (round 14).
    /// By kind, so a 1.1.0 save with today's old video task follows the new rule without a migration.
    var isBonus: Bool { kind == DailyTaskKind.watchAd.rawValue }
}

extension DailyTaskProgress {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, "")
        kind = c.value(.kind, "")
        target = c.value(.target, 1)
        progress = c.value(.progress, 0)
        claimed = c.value(.claimed, false)
        rewardTokens = c.value(.rewardTokens, 5)
        rewardCoins = c.value(.rewardCoins, 0)
    }
}

struct DailyPuzzleResult: Codable, Equatable {
    var moves: Int
    var par: Int
    var stars: Int
    /// Compact move log for the share grid (species ids in order).
    var moveLog: [String] = []
}

struct DailyState: Codable, Equatable {
    /// Local calendar day "yyyy-MM-dd" the counters below belong to.
    var dayKey: String = ""
    /// Index (0...6) of the next daily reward in the 7-day cycle.
    var rewardCycleDay: Int = 0
    var lastRewardClaimDayKey: String? = nil
    var rewardStreak: Int = 0
    var tasks: [DailyTaskProgress] = []
    /// Rewarded videos watched today (ad ladder counter, daily cap).
    var adsWatchedToday: Int = 0
    var ladderClaimedSteps: [Int] = []
    /// dayKey -> rewarded videos watched (last 14 days, for ads_watched_bucket).
    var adsHistory: [String: Int] = [:]
    /// dayKey -> daily puzzle result.
    var dailyPuzzles: [String: DailyPuzzleResult] = [:]
    var loginStreak: Int = 0
    var lastLoginDayKey: String? = nil
    var bestLoginStreak: Int = 0
    // v2 daily counters (docs/09 4.1), reset with the day.
    var adGoalClaimed: Bool = false
    var doubleToday: Int = 0
    var lifeAdsToday: Int = 0
    var interstitialsToday: Int = 0
    /// Bonus chest of the day for claiming all daily tasks (DailySystems.claimTasksBonus).
    var tasksBonusClaimed: Bool = false
}

extension DailyState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dayKey = c.value(.dayKey, "")
        rewardCycleDay = c.value(.rewardCycleDay, 0)
        lastRewardClaimDayKey = c.value(.lastRewardClaimDayKey, nil)
        rewardStreak = c.value(.rewardStreak, 0)
        tasks = c.value(.tasks, [])
        adsWatchedToday = c.value(.adsWatchedToday, 0)
        ladderClaimedSteps = c.value(.ladderClaimedSteps, [])
        adsHistory = c.value(.adsHistory, [:])
        dailyPuzzles = c.value(.dailyPuzzles, [:])
        loginStreak = c.value(.loginStreak, 0)
        lastLoginDayKey = c.value(.lastLoginDayKey, nil)
        bestLoginStreak = c.value(.bestLoginStreak, 0)
        adGoalClaimed = c.value(.adGoalClaimed, false)
        doubleToday = c.value(.doubleToday, 0)
        lifeAdsToday = c.value(.lifeAdsToday, 0)
        interstitialsToday = c.value(.interstitialsToday, 0)
        tasksBonusClaimed = c.value(.tasksBonusClaimed, false)
    }
}

// MARK: - Live events

/// Per-event progress. Keys of `claimedTiers` / `pendingTiers` are tier ids such as
/// "piece_10", "stamp_3", "free_7", "gold_7", "place".
struct EventProgress: Codable, Equatable {
    var eventId: String
    var type: String
    var seen: Bool = false
    var joined: Bool = false
    var joinedAt: Date? = nil
    /// Generic progress counter (pieces / stamps / pass tokens / special fragments).
    var progress: Int = 0
    /// Wins counted toward the next stamp (stamp event).
    var winsTowardStamp: Int = 0
    var goldTrack: Bool = false
    /// Platinum track of the season pass (includes gold).
    var platinumTrack: Bool = false
    /// Pass tiers bought with gems (analytics / limits).
    var tiersSkipped: Int = 0
    var claimedTiers: [String] = []
    /// Tiers reached but not yet granted (e.g. while the clock guard blocked rewards).
    var pendingTiers: [String] = []
    var completed: Bool = false
    var completionLogged: Bool = false
    /// The "almost done" $1.99 finish offer was shown for this event (once per event).
    var almostDoneOffered: Bool = false
    /// Dig / board events: brushes or dice rolls the player can spend now (event-local tokens, LiveEventsDigBoard.swift).
    var tokens: Int = 0
    /// Brushes / rolls earned from wins (analytics, economy checks).
    var tokensEarned: Int = 0
    /// Gem packs of brushes / rolls bought in this event (capped per event).
    var tokenPacksBought: Int = 0
    /// "Storeroom Secrets" field state (nil until the event is opened or a win is counted).
    var dig: DigProgress? = nil
    /// "Museum Walk" dice board state.
    var board: DiceBoardProgress? = nil
    /// "Restorer's Workshop" merge board state (LiveEventsMerge.swift).
    var merge: MergeProgress? = nil
}

extension EventProgress {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        eventId = c.value(.eventId, "")
        type = c.value(.type, "")
        seen = c.value(.seen, false)
        joined = c.value(.joined, false)
        joinedAt = c.value(.joinedAt, nil)
        progress = c.value(.progress, 0)
        winsTowardStamp = c.value(.winsTowardStamp, 0)
        goldTrack = c.value(.goldTrack, false)
        platinumTrack = c.value(.platinumTrack, false)
        tiersSkipped = c.value(.tiersSkipped, 0)
        claimedTiers = c.value(.claimedTiers, [])
        pendingTiers = c.value(.pendingTiers, [])
        completed = c.value(.completed, false)
        completionLogged = c.value(.completionLogged, false)
        almostDoneOffered = c.value(.almostDoneOffered, false)
        tokens = c.value(.tokens, 0)
        tokensEarned = c.value(.tokensEarned, 0)
        tokenPacksBought = c.value(.tokenPacksBought, 0)
        dig = c.value(.dig, nil)
        board = c.value(.board, nil)
        merge = c.value(.merge, nil)
    }
}

// MARK: - Race

/// Procedural avatar parameters (race bots, player profile).
struct AvatarParams: Codable, Equatable, Hashable {
    /// 0...1 hue of the main color.
    var hue: Double
    /// 0...1 hue of the accent color.
    var accentHue: Double
    /// 0...5: none, dots, stripes, spots, zigzag, stars.
    var pattern: Int
    /// 0...3: circle, rounded square, hexagon, shield.
    var shape: Int
    var initials: String
}

struct RaceBot: Codable, Equatable, Identifiable {
    var id: Int
    var name: String
    var avatar: AvatarParams
    var skill: Double
    /// Seconds the bot needs for each level, in order (already includes +-30% noise).
    var intervals: [Double]
}

struct RaceState: Codable, Equatable {
    var eventId: String
    var joinedAt: Date
    var endsAt: Date
    var goal: Int
    /// Player's average seconds per level at join time.
    var basePaceSec: Double
    var bots: [RaceBot]
    var playerProgress: Int = 0
    var playerFinishedAt: Date? = nil
    var finalPlace: Int? = nil
    var resultLogged: Bool = false
    var rewardClaimed: Bool = false
}

// MARK: - Player state

struct PlayerState: Codable, Equatable {
    /// 1 = v1 save; a fresh state starts at the current schema (nothing to migrate). Decoding a save without the
    /// key gives 1, and `SaveStore` runs `migrateToV2()`.
    var schemaVersion: Int = PlayerState.currentSchemaVersion
    /// Anonymous id shown in Settings for support and used for move-sampling.
    var playerId: String = UUID().uuidString
    var savedAt: Date = Date()
    var firstInstallDate: Date = Date()
    var sessionCount: Int = 0
    var lastSessionStart: Date? = nil
    var economyInitialized: Bool = false

    // Economy
    var coins: Int = 0
    var lives: Int = 5
    /// Regeneration anchor: the moment the current partial life started regenerating.
    var lifeRegenAnchor: Date = Date()
    var unlimitedLivesUntil: Date? = nil
    /// BoosterID.rawValue -> count.
    var boosters: [String: Int] = [:]
    var collectionStars: Int = 0
    var eventTokens: Int = 0
    /// PackType.rawValue -> unopened packs waiting for the player.
    var pendingPacks: [String: Int] = [:]
    /// Hard currency "Кристаллы".
    var gems: Int = 0
    /// Gem continues bought in the current level attempt (escalating price, reset at level start).
    var gemContinuesThisAttempt: Int = 0
    /// Bug skins unlocked (SkinCatalog ids: VIP monthly, pass, shop). Equipped via `equippedSkins`.
    var ownedSkins: [String] = []

    // Levels
    /// Highest unlocked level (1-based). Completing level N unlocks N + 1.
    var maxLevel: Int = 1
    /// level -> best stars (1...3).
    var levelStars: [Int: Int] = [:]
    /// level -> attempts started.
    var levelAttempts: [Int: Int] = [:]
    var levelsCompletedTotal: Int = 0
    /// Last 10 level durations in seconds (race bot pacing).
    var recentLevelDurations: [Double] = []
    /// Consecutive wins on the first attempt (3+ gives a free booster at start).
    var firstTryStreak: Int = 0
    /// Consecutive failures (offer trigger).
    var failStreak: Int = 0
    var tutorialDone: Bool = false
    /// Milestones (10, 30, 50, 100) already logged.
    var milestonesLogged: [Int] = []
    /// Free undos already used on the current level attempt (reset at level start).
    var freeUndosUsed: Int = 0

    // Paintings / collection
    /// paintingId -> completed fragment indexes (0...3).
    var paintingFragments: [String: [Int]] = [:]
    var completedPaintings: [String] = []
    /// Completed gallery halls (for the hall reward).
    var completedHalls: [String] = []

    // Album
    var album: AlbumState = AlbumState()
    /// species id -> equipped card id ("active look").
    var equippedSkins: [String: String] = [:]

    // Daily systems (daily reward, tasks, ad ladder counters, daily puzzle)
    var daily: DailyState = DailyState()

    // Events
    var events: [String: EventProgress] = [:]
    var race: RaceState? = nil
    var racesWon: Int = 0
    /// Highest wall-clock time seen (clock-tamper guard).
    var maxSeenDate: Date = Date()

    // Ads
    var lastInterstitialAt: Date? = nil
    var rewardedWatchedTotal: Int = 0

    // Settings & permissions
    var settings: PlayerSettings = PlayerSettings()
    var notificationsAsked: Bool = false
    var attAsked: Bool = false

    // Purchases
    var purchases: PurchaseState = PurchaseState()
    /// "Клуб реставраторов" VIP subscription (mirrors StoreKit, works offline).
    var vip: VIPState = VIPState()
    /// "Месячный пропуск": 30 daily-login rewards with a premium track.
    var monthlyPass: MonthlyPassState = MonthlyPassState()
    /// "Годовой альбом": sets completed across 6 album seasons.
    var yearAlbum: YearAlbumState = YearAlbumState()

    // Achievements reported to Game Center
    var achievementsUnlocked: [String] = []

    // v2 (docs/09 + docs/10), see PlayerStateV2.swift
    var museum: MuseumState = MuseumState()
    var goldenHall: GoldenHallState = GoldenHallState()
    var showcase: ShowcaseState = ShowcaseState()
    var onboarding: OnboardingState = OnboardingState()
    var parcel: ParcelData = ParcelData()
    var tutorialRace: TutorialRaceState = TutorialRaceState()
    var jokers: JokerState = JokerState()
    var photos: PhotoState = PhotoState()
    /// Patron piggy bank seals (1 per rewarded video, `ad_chest.seals` opens it).
    var adChestSeals: Int = 0
    var weekSeals: WeekSealsState = WeekSealsState()
    var offerHistory: OfferHistory = OfferHistory()
    /// Current level attempt (continue ladder, launch options).
    var attempt: AttemptState = AttemptState()
    /// BoosterID raw values whose unlock gift was granted.
    var boosterGiftsGiven: [String] = []
    /// Boss level -> fails in a row (reset on the win).
    var bossFails: [Int: Int] = [:]
    /// Boss levels whose mercy charge was used.
    var bossMercyUsed: [Int] = []
    /// dayKey -> blestki earned (last 14 days; Dream ETA).
    var blestkiHistory: [String: Int] = [:]
    /// dayKey -> season pass keys earned outside the daily tasks (last 7 days; PassSaleGuard.swift, round 14).
    var passKeyDays: [String: Int] = [:]
    /// PlayerSegment raw value (refreshed by StoreService).
    var segment: String = "nonpayer"
    /// Year album: unique cards collected this year and whether the mythic skin was awarded.
    var yearUniqueCards: [String] = []
    var mythicAwarded: Bool = false
    var lastRewardedAt: Date? = nil
    /// Purchases (date, value) of the last 30+ days for segments.
    var purchaseLog: [PurchaseLogEntry] = []
    /// "Конфетка" features: lucky wheel, surprise chest, foil cards, near-miss offer (Treats.swift).
    var fun: FunState = FunState()
    /// High-water mark of the device time seen by daily systems / lives (`ClockGuard`). Nil = none seen yet.
    /// Moving the device clock back below it (minus a tolerance) never re-grants daily rewards.
    var clockHighWater: Date? = nil
    /// Level key of a life-costing attempt in progress. Set at launch, cleared on win / fail / quit;
    /// still set at the next cold launch = the app was killed mid-level, so one life is taken then.
    var pendingAttemptLevel: Int? = nil
    /// Museum Fame long goal (MuseumFame.swift).
    var fame: FameState = FameState()
    /// «Теплица»: plots, herbarium, nectar and petals (Greenhouse.swift).
    var greenhouse: GreenhouseState = GreenhouseState()
    /// Weekly bot league of the Rating tab (LeagueModel.swift).
    var league: LeagueState = LeagueState()
}

/// One purchase for the 30-day payer segment.
struct PurchaseLogEntry: Codable, Equatable {
    var date: Date
    var value: Double
}

extension PlayerState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let now = Date()
        schemaVersion = c.value(.schemaVersion, 1)
        playerId = c.value(.playerId, UUID().uuidString)
        savedAt = c.value(.savedAt, now)
        firstInstallDate = c.value(.firstInstallDate, now)
        sessionCount = c.value(.sessionCount, 0)
        lastSessionStart = c.value(.lastSessionStart, nil)
        economyInitialized = c.value(.economyInitialized, false)
        coins = c.value(.coins, 0)
        lives = c.value(.lives, 5)
        lifeRegenAnchor = c.value(.lifeRegenAnchor, now)
        unlimitedLivesUntil = c.value(.unlimitedLivesUntil, nil)
        boosters = c.value(.boosters, [:])
        collectionStars = c.value(.collectionStars, 0)
        eventTokens = c.value(.eventTokens, 0)
        pendingPacks = c.value(.pendingPacks, [:])
        gems = c.value(.gems, 0)
        gemContinuesThisAttempt = c.value(.gemContinuesThisAttempt, 0)
        ownedSkins = c.value(.ownedSkins, [])
        maxLevel = c.value(.maxLevel, 1)
        levelStars = c.value(.levelStars, [:])
        levelAttempts = c.value(.levelAttempts, [:])
        levelsCompletedTotal = c.value(.levelsCompletedTotal, 0)
        recentLevelDurations = c.value(.recentLevelDurations, [])
        firstTryStreak = c.value(.firstTryStreak, 0)
        failStreak = c.value(.failStreak, 0)
        tutorialDone = c.value(.tutorialDone, false)
        milestonesLogged = c.value(.milestonesLogged, [])
        freeUndosUsed = c.value(.freeUndosUsed, 0)
        paintingFragments = c.value(.paintingFragments, [:])
        completedPaintings = c.value(.completedPaintings, [])
        completedHalls = c.value(.completedHalls, [])
        album = c.value(.album, AlbumState())
        equippedSkins = c.value(.equippedSkins, [:])
        daily = c.value(.daily, DailyState())
        events = c.value(.events, [:])
        race = c.value(.race, nil)
        racesWon = c.value(.racesWon, 0)
        maxSeenDate = c.value(.maxSeenDate, now)
        lastInterstitialAt = c.value(.lastInterstitialAt, nil)
        rewardedWatchedTotal = c.value(.rewardedWatchedTotal, 0)
        settings = c.value(.settings, PlayerSettings())
        notificationsAsked = c.value(.notificationsAsked, false)
        attAsked = c.value(.attAsked, false)
        purchases = c.value(.purchases, PurchaseState())
        vip = c.value(.vip, VIPState())
        monthlyPass = c.value(.monthlyPass, MonthlyPassState())
        yearAlbum = c.value(.yearAlbum, YearAlbumState())
        achievementsUnlocked = c.value(.achievementsUnlocked, [])
        museum = c.value(.museum, MuseumState())
        goldenHall = c.value(.goldenHall, GoldenHallState())
        showcase = c.value(.showcase, ShowcaseState())
        onboarding = c.value(.onboarding, OnboardingState())
        parcel = c.value(.parcel, ParcelData())
        tutorialRace = c.value(.tutorialRace, TutorialRaceState())
        jokers = c.value(.jokers, JokerState())
        photos = c.value(.photos, PhotoState())
        adChestSeals = c.value(.adChestSeals, 0)
        weekSeals = c.value(.weekSeals, WeekSealsState())
        offerHistory = c.value(.offerHistory, OfferHistory())
        attempt = c.value(.attempt, AttemptState())
        boosterGiftsGiven = c.value(.boosterGiftsGiven, [])
        bossFails = c.value(.bossFails, [:])
        bossMercyUsed = c.value(.bossMercyUsed, [])
        blestkiHistory = c.value(.blestkiHistory, [:])
        passKeyDays = c.value(.passKeyDays, [:])
        segment = c.value(.segment, "nonpayer")
        yearUniqueCards = c.value(.yearUniqueCards, [])
        mythicAwarded = c.value(.mythicAwarded, false)
        lastRewardedAt = c.value(.lastRewardedAt, nil)
        purchaseLog = c.value(.purchaseLog, [])
        fun = c.value(.fun, FunState())
        clockHighWater = c.value(.clockHighWater, nil)
        pendingAttemptLevel = c.value(.pendingAttemptLevel, nil)
        fame = c.value(.fame, FameState())
        greenhouse = c.value(.greenhouse, GreenhouseState())
        league = c.value(.league, LeagueState())
    }

    /// Whole days since first install (for days_since_install params).
    func daysSinceInstall(now: Date = Date()) -> Int {
        max(0, Int(now.timeIntervalSince(firstInstallDate) / 86_400))
    }

    /// Total stars over all levels (Game Center "total stars").
    var totalStars: Int { levelStars.values.reduce(0, +) }

    /// A number that grows with progress; used to pick the better save between local and iCloud.
    var progressScore: Int { maxLevel * 1_000 + levelsCompletedTotal }

    var isPayer: Bool { purchases.purchaseCount > 0 }
}
