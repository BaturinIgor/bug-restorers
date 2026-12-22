//
//  PlayerStateV2.swift
//  GameCore
//
//  Save model of docs/09 + docs/10 (schema version 2). Every struct decodes missing keys with its
//  default, so v1 saves load unchanged; `SaveStore` calls `PlayerState.migrateToV2()` once
//  (museum stars from the stars already won, lobby open from level 4).
//

import Foundation

// MARK: - Museum

struct MuseumRoomState: Codable, Equatable {
    var id: String
    /// Paid tasks done (0...tasks). The lobby's free intro task is `MuseumState.introDone`.
    var tasksDone: Int = 0
    /// Task index -> chosen DecorVariant raw value.
    var chosen: [Int: String] = [:]
    /// Owned variants as "<task>:<variant>" (free1 / free2 always owned once the task is done).
    var owned: [String] = []
    var completed: Bool = false
    var completedAt: Date? = nil
}

extension MuseumRoomState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, "")
        tasksDone = c.value(.tasksDone, 0)
        chosen = c.value(.chosen, [:])
        owned = c.value(.owned, [])
        completed = c.value(.completed, false)
        completedAt = c.value(.completedAt, nil)
    }
}

struct MuseumState: Codable, Equatable {
    /// Balance of museum stars ("звёзды музея"): earned - spent.
    var stars: Int = 0
    var earnedTotal: Int = 0
    var rooms: [String: MuseumRoomState] = [:]
    /// Free intro task of the lobby (painting 1 hung on the "New restoration" wall).
    var introDone: Bool = false
    /// Boss levels whose first-win bonus star was granted.
    var bossBonusLevels: [Int] = []
    /// Paintings that already gave the "first gold frame" blestki.
    var goldFramesRewarded: [String] = []
    /// Cash desk: coins waiting, last accrual time, local day and the amount accrued that day.
    var cash: Int = 0
    var cashAnchor: Date? = nil
    var cashDayKey: String = ""
    var cashAccruedToday: Int = 0
    /// Golden-hall-style poster / decor gifts (e.g. "poster_starry_night" from the day-2 parcel).
    var decorGifts: [String] = []
    /// Halls finished whose "hall opened" reward is not granted yet: it is given when the celebration scene
    /// closes (so the coins fly to the counter) or at the next launch (`Museum.settleRoomRewards`). Round 14.
    var pendingRoomRewards: [String] = []
}

extension MuseumState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        stars = c.value(.stars, 0)
        earnedTotal = c.value(.earnedTotal, 0)
        rooms = c.value(.rooms, [:])
        introDone = c.value(.introDone, false)
        bossBonusLevels = c.value(.bossBonusLevels, [])
        goldFramesRewarded = c.value(.goldFramesRewarded, [])
        cash = c.value(.cash, 0)
        cashAnchor = c.value(.cashAnchor, nil)
        cashDayKey = c.value(.cashDayKey, "")
        cashAccruedToday = c.value(.cashAccruedToday, 0)
        decorGifts = c.value(.decorGifts, [])
        pendingRoomRewards = c.value(.pendingRoomRewards, [])
    }
}

// MARK: - Golden Hall, showcase

struct GoldenHallState: Codable, Equatable {
    var opened: Bool = false
    var openedAt: Date? = nil
    /// Task index -> chosen variant (0 / 1). Present = bought.
    var tasks: [Int: Int] = [:]
    /// Painting ids on the 12 golden walls ("" = default: the latest gold-framed paintings).
    var slots: [String] = []
    var pedestalSkinId: String? = nil
    var completeRewardClaimed: Bool = false
    /// Expansion decor bought (index).
    var expansions: [Int] = []
}

extension GoldenHallState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        opened = c.value(.opened, false)
        openedAt = c.value(.openedAt, nil)
        tasks = c.value(.tasks, [:])
        slots = c.value(.slots, [])
        pedestalSkinId = c.value(.pedestalSkinId, nil)
        completeRewardClaimed = c.value(.completeRewardClaimed, false)
        expansions = c.value(.expansions, [])
    }
}

struct ShowcaseState: Codable, Equatable {
    /// Owned frames / pedestals / golden decor ids (skins live in PlayerState.ownedSkins).
    var ownedCosmetics: [String] = []
    var dream: String? = nil
    var dreamSetAt: Date? = nil
    var dreamReachedLogged: Bool = false
    /// When the single "dream reached" notification fires (doc 10 §4.8.4); nil = not planned yet.
    var dreamNotifyAt: Date? = nil
    /// Item id -> last try-on start.
    var tryOns: [String: Date] = [:]
    var tryOnDayKey: String = ""
    var tryOnsToday: Int = 0
    /// Painting id -> legendary frame id.
    var paintingFrames: [String: String] = [:]
    var pedestal: String? = nil
    var viewedHeroIds: [String] = []
}

extension ShowcaseState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ownedCosmetics = c.value(.ownedCosmetics, [])
        dream = c.value(.dream, nil)
        dreamSetAt = c.value(.dreamSetAt, nil)
        dreamReachedLogged = c.value(.dreamReachedLogged, false)
        dreamNotifyAt = c.value(.dreamNotifyAt, nil)
        tryOns = c.value(.tryOns, [:])
        tryOnDayKey = c.value(.tryOnDayKey, "")
        tryOnsToday = c.value(.tryOnsToday, 0)
        paintingFrames = c.value(.paintingFrames, [:])
        pedestal = c.value(.pedestal, nil)
        viewedHeroIds = c.value(.viewedHeroIds, [])
    }
}

// MARK: - Onboarding (docs/10)

struct SessionSummaryData: Codable, Equatable {
    var sessionNumber: Int = 1
    var startedAt: Date = Date()
    var durationSec: Int = 0
    var levelFrom: Int = 1
    var levelTo: Int = 1
    var levelsWon: Int = 0
    var beatsSeen: Int = 0
}

extension SessionSummaryData {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessionNumber = c.value(.sessionNumber, 1)
        startedAt = c.value(.startedAt, Date())
        durationSec = c.value(.durationSec, 0)
        levelFrom = c.value(.levelFrom, 1)
        levelTo = c.value(.levelTo, 1)
        levelsWon = c.value(.levelsWon, 0)
        beatsSeen = c.value(.beatsSeen, 0)
    }
}

struct OnboardingState: Codable, Equatable {
    /// BeatID raw values already shown.
    var shownBeats: [String] = []
    /// Beats waiting for the next win (at most one per win).
    var queuedBeats: [String] = []
    /// Beats queued by the time insurance (logged with by_time = 1).
    var byTimeBeats: [String] = []
    /// Session counter of docs/10 1.2 (a new session after > session_gap_min in the background).
    var sessionNumber: Int = 1
    var firstSessionEnded: Bool = false
    /// Seconds played in the current session (foreground) and its start.
    var sessionStartedAt: Date? = nil
    var sessionSeconds: Int = 0
    var firstRescueFreeUsed: Bool = false
    var tryOnDeclined: Bool = false
    var tryOnRetryShown: Bool = false
    var firstHardGiftGiven: Bool = false
    /// Key moments logged once (first_glutton, first_visitor, ...).
    var moments: [String] = []
    var tutorialStepsLogged: [Int] = []
    /// Features whose reveal was announced (feature_unlocked logged).
    var featuresAnnounced: [String] = []
    var lastBeat: String? = nil
    var preLevelScenesShown: [String] = []
    /// Open session summary (sent on background > 30 s or at the next launch after a crash).
    var openSummary: SessionSummaryData? = nil
    var cliffhangers: [String] = []
}

extension OnboardingState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        shownBeats = c.value(.shownBeats, [])
        queuedBeats = c.value(.queuedBeats, [])
        byTimeBeats = c.value(.byTimeBeats, [])
        sessionNumber = c.value(.sessionNumber, 1)
        firstSessionEnded = c.value(.firstSessionEnded, false)
        sessionStartedAt = c.value(.sessionStartedAt, nil)
        sessionSeconds = c.value(.sessionSeconds, 0)
        firstRescueFreeUsed = c.value(.firstRescueFreeUsed, false)
        tryOnDeclined = c.value(.tryOnDeclined, false)
        tryOnRetryShown = c.value(.tryOnRetryShown, false)
        firstHardGiftGiven = c.value(.firstHardGiftGiven, false)
        moments = c.value(.moments, [])
        tutorialStepsLogged = c.value(.tutorialStepsLogged, [])
        featuresAnnounced = c.value(.featuresAnnounced, [])
        lastBeat = c.value(.lastBeat, nil)
        preLevelScenesShown = c.value(.preLevelScenesShown, [])
        openSummary = c.value(.openSummary, nil)
        cliffhangers = c.value(.cliffhangers, [])
    }
}

// MARK: - Parcel, tutorial race

struct ParcelData: Codable, Equatable {
    var announcedAt: Date? = nil
    var readyAt: Date? = nil
    var claimedAt: Date? = nil
}

extension ParcelData {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        announcedAt = c.value(.announcedAt, nil)
        readyAt = c.value(.readyAt, nil)
        claimedAt = c.value(.claimedAt, nil)
    }
}

struct TutorialRaceState: Codable, Equatable {
    var scheduledAt: Date? = nil
    /// Earliest start (teaser + delay_min); the race waits up to wait_hours for the player.
    var startsAt: Date? = nil
    var race: RaceState? = nil
    var rewardClaimed: Bool = false
    var expired: Bool = false
}

extension TutorialRaceState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        scheduledAt = c.value(.scheduledAt, nil)
        startsAt = c.value(.startsAt, nil)
        race = c.value(.race, nil)
        rewardClaimed = c.value(.rewardClaimed, false)
        expired = c.value(.expired, false)
    }
}

// MARK: - Jokers, photos, ads, offers

struct JokerState: Codable, Equatable {
    var silver: Int = 0
    var gold: Int = 0
    var seasonId: String = ""
    var usedThisSeason: Int = 0
    var reminderLogged: Bool = false
}

extension JokerState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        silver = c.value(.silver, 0)
        gold = c.value(.gold, 0)
        seasonId = c.value(.seasonId, "")
        usedThisSeason = c.value(.usedThisSeason, 0)
        reminderLogged = c.value(.reminderLogged, false)
    }
}

struct SavedPhoto: Codable, Identifiable, Equatable {
    var id: String
    var createdAt: Date = Date()
    /// PhotoDifficulty raw value.
    var difficulty: Int = 0
    /// Palette as "#RRGGBB".
    var palette: [String] = []
    /// Palette indexes, row-major, size x size.
    var pixels: [UInt8] = []
    var seed: UInt64 = 0
    var fragmentsDone: [Int] = []
    /// Moves per fragment (0 = not played).
    var moves: [Int] = [0, 0, 0, 0]
    var fromChallenge: Bool = false
    var senderName: String? = nil
    var senderMoves: [Int]? = nil
    var hidden: Bool = false
    /// free / vip / gems / pack / challenge
    var source: String = "free"
}

extension SavedPhoto {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, UUID().uuidString)
        createdAt = c.value(.createdAt, Date())
        difficulty = c.value(.difficulty, 0)
        palette = c.value(.palette, [])
        pixels = c.value(.pixels, [])
        seed = c.value(.seed, 0)
        fragmentsDone = c.value(.fragmentsDone, [])
        moves = c.value(.moves, [0, 0, 0, 0])
        fromChallenge = c.value(.fromChallenge, false)
        senderName = c.value(.senderName, nil)
        senderMoves = c.value(.senderMoves, nil)
        hidden = c.value(.hidden, false)
        source = c.value(.source, "free")
    }
}

struct PhotoState: Codable, Equatable {
    var photos: [SavedPhoto] = []
    /// ISO week ("2027w05") and free photos used in it.
    var weekKey: String = ""
    var usedThisWeek: Int = 0
    /// Extra photos bought (gems / photo_pack) not used yet.
    var credits: Int = 0
    var acceptChallenges: Bool = true
    var shownConsentNote: Bool = false
}

extension PhotoState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        photos = c.value(.photos, [])
        weekKey = c.value(.weekKey, "")
        usedThisWeek = c.value(.usedThisWeek, 0)
        credits = c.value(.credits, 0)
        acceptChallenges = c.value(.acceptChallenges, true)
        shownConsentNote = c.value(.shownConsentNote, false)
    }
}

struct WeekSealsState: Codable, Equatable {
    var weekKey: String = ""
    var seals: Int = 0
    var exclusiveGranted: Bool = false
}

extension WeekSealsState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        weekKey = c.value(.weekKey, "")
        seals = c.value(.seals, 0)
        exclusiveGranted = c.value(.exclusiveGranted, false)
    }
}

/// Offer coolers (docs/09 1.8) and the session number of the last auto offer.
struct OfferHistory: Codable, Equatable {
    var lastShownByTrigger: [String: Date] = [:]
    var closesInRow: [String: Int] = [:]
    var sleepUntil: [String: Date] = [:]
    var dayKey: String = ""
    var shownToday: Int = 0
    var lastShownSession: Int = 0
    var shownThisSession: Int = 0
}

extension OfferHistory {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        lastShownByTrigger = c.value(.lastShownByTrigger, [:])
        closesInRow = c.value(.closesInRow, [:])
        sleepUntil = c.value(.sleepUntil, [:])
        dayKey = c.value(.dayKey, "")
        shownToday = c.value(.shownToday, 0)
        lastShownSession = c.value(.lastShownSession, 0)
        shownThisSession = c.value(.shownThisSession, 0)
    }
}

/// Per-attempt state of "Save the attempt" (reset by `Economy.startLevel`).
struct AttemptState: Codable, Equatable {
    var level: Int = 0
    var continues: Int = 0
    var coinContinues: Int = 0
    var adContinues: Int = 0
    var freeAttempt: Bool = false
    var tryOnSkinId: String? = nil
    var bossMercy: Bool = false
    var net: Bool = false
    var boostersPre: [String] = []
}

extension AttemptState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        level = c.value(.level, 0)
        continues = c.value(.continues, 0)
        coinContinues = c.value(.coinContinues, 0)
        adContinues = c.value(.adContinues, 0)
        freeAttempt = c.value(.freeAttempt, false)
        tryOnSkinId = c.value(.tryOnSkinId, nil)
        bossMercy = c.value(.bossMercy, false)
        net = c.value(.net, false)
        boostersPre = c.value(.boostersPre, [])
    }
}

// MARK: - Museum Fame (MuseumFame.swift)

/// "Слава музея": long-goal fame points, levels 1...50 with a reward per level.
struct FameState: Codable, Equatable {
    /// Total fame earned (never spent).
    var points: Int = 0
    /// Highest level whose reward was granted (level 1 has none).
    var claimedLevel: Int = 1
    /// Baseline counters taken once, so progress made before the feature gives no retro fame.
    var initialized: Bool = false
    /// `completedPaintings.count` already turned into fame.
    var paintingsCounted: Int = 0
    /// Completed event ids already turned into fame (last 120).
    var eventsCounted: [String] = []
    /// Prestige steps past level 50 whose gold pack was granted ("50+N").
    var claimedPrestige: Int = 0
}

extension FameState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        points = c.value(.points, 0)
        claimedLevel = c.value(.claimedLevel, 1)
        initialized = c.value(.initialized, false)
        paintingsCounted = c.value(.paintingsCounted, 0)
        eventsCounted = c.value(.eventsCounted, [])
        claimedPrestige = c.value(.claimedPrestige, 0)
    }
}

// MARK: - Migration

extension PlayerState {
    /// Current save schema (v2 = docs/09 + docs/10).
    static let currentSchemaVersion = 2

    /// v1 -> v2: museum stars = stars already won on campaign levels (+1 per boss already won), the free
    /// intro task counts as done for players past level 4 (lobby open), booster gifts of boosters already
    /// unlocked are not granted again, the first-rescue gift is used up for players who already played past 13.
    mutating func migrateToV2() {
        guard schemaVersion < 2 else { return }
        let won = levelStars.values.reduce(0, +)
        let bosses = levelStars.keys.filter { BossLevelsConfig.standard.contains($0) }
        museum.stars = won + bosses.count
        museum.earnedTotal = museum.stars
        museum.bossBonusLevels = bosses.sorted()
        if maxLevel >= 4 { museum.introDone = true }
        if maxLevel > 13 { onboarding.firstRescueFreeUsed = true; onboarding.firstHardGiftGiven = true }
        if maxLevel > 1 {
            // An existing player is not in the "first session".
            onboarding.firstSessionEnded = true
            onboarding.sessionNumber = max(2, sessionCount)
            if maxLevel > 22 {
                onboarding.shownBeats = ["topBar", "museumIntro", "att", "tryOnOffer", "today", "firstPacks",
                                         "raceTeaser", "lobbyOpen", "goldenDoors", "parcel", "nextBug", "adLadder",
                                         "photoIntro", "chest"]
            }
        }
        // The three old boosters were never "new": no unlock gift for them.
        boosterGiftsGiven = Array(Set(boosterGiftsGiven).union(["ladybug", "undo", "magnifier"])).sorted()
        schemaVersion = 2
    }
}
