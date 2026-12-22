//
//  DailyTaskPool.swift
//  GameCore
//
//  Round 14 (players: "the same three tasks every day"; parents: "the video task gates the chest"):
//  three daily tasks picked from a pool of kinds. Every kind is an action the game already counts (wins,
//  stars, boosters, museum, wheel, greenhouse, packs, mini-games), and a kind is offered only on a day the
//  player can really do it (`DailyTaskContext`). The pick is deterministic by the day key and the player id,
//  so it never changes on a relaunch; kinds, targets, weights and the rotation rules come from Remote Config
//  `daily_tasks_pool`. "Watch a video" is a bonus fourth task: it never gates the all-tasks chest and is hidden
//  for VIP / "no ads" players and while no video is available (`DailySystems.bonusTask`).
//  Pure logic, no singletons: see Tests/DailyTaskPoolTests.swift.
//

import Foundation
import Combine

enum DailyTaskKind: String, CaseIterable {
    case winLevels = "win_levels"
    case useBoosters = "use_boosters"
    /// The bonus task (never one of the three chest tasks since round 14).
    case watchAd = "watch_ad"
    // Pool kinds (round 14)
    /// Stars of counted wins.
    case earnStars = "earn_stars"
    /// Counted wins on the first attempt.
    case firstTry = "first_try"
    /// Counted wins with 3 stars.
    case threeStars = "three_stars"
    /// Counted wins of a hard / very hard / boss level.
    case hardLevel = "hard_level"
    case museumTask = "museum_task"
    case spinWheel = "spin_wheel"
    case dailyPuzzle = "daily_puzzle"
    /// Plant, water or harvest in the greenhouse.
    case greenhouse = "greenhouse"
    case openPack = "open_pack"
    /// A move in the running mini-game (dig tile, dice roll, merge spawn).
    case eventPlay = "event_play"

    /// Format key of the task title (one `%ld` = the target).
    var titleKey: String {
        switch self {
        case .winLevels: return "tasks.win"
        case .useBoosters: return "tasks.boosters"
        case .watchAd: return "tasks.bonus_video"
        case .earnStars: return "tasks.stars"
        case .firstTry: return "tasks.first_try"
        case .threeStars: return "tasks.three_stars"
        case .hardLevel: return "tasks.hard"
        case .museumTask: return "tasks.museum"
        case .spinWheel: return "tasks.wheel"
        case .dailyPuzzle: return "tasks.puzzle"
        case .greenhouse: return "tasks.greenhouse"
        case .openPack: return "tasks.pack"
        case .eventPlay: return "tasks.event"
        }
    }

    /// Painted medal of the task row (UIArt), best first.
    var art: [String] {
        switch self {
        case .winLevels: return ["medal_checkered"]
        case .useBoosters: return ["medal_magnifier"]
        case .watchAd: return ["medal_play"]
        case .earnStars: return ["medal_stars"]
        case .firstTry: return ["medal_crown", "medal_trophy"]
        case .threeStars: return ["medal_trophy", "medal_stars"]
        case .hardLevel: return ["medal_flag", "medal_checkered"]
        case .museumTask: return ["medal_brush", "medal_frame"]
        case .spinWheel: return ["med_wheel"]
        case .dailyPuzzle: return ["medal_puzzle"]
        case .greenhouse: return ["med_greenhouse", "medal_sun"]
        case .openPack: return ["medal_cards", "medal_album"]
        case .eventPlay: return ["med_events", "medal_calendar"]
        }
    }

    /// SF Symbol behind the art (only if the PNG is missing).
    var symbol: String {
        switch self {
        case .winLevels: return "checkmark.seal.fill"
        case .useBoosters: return "wand.and.stars"
        case .watchAd: return "play.rectangle.fill"
        default: return "star.fill"
        }
    }

    /// Kinds that are always possible while there are levels to play: the last-resort fill of the day.
    static let alwaysAvailable: [(kind: DailyTaskKind, target: Int)] = [(.winLevels, 5), (.earnStars, 10), (.firstTry, 3)]
}

/// One kind of RC `daily_tasks_pool.kinds`.
struct DailyTaskPoolEntry: Equatable {
    var kind: DailyTaskKind
    var target: Int
    var weight: Double
    var minLevel: Int = 1
    /// Kinds of one group ("levels") are limited to `maxPerGroup` a day.
    var group: String? = nil
}

/// RC `daily_tasks_pool`.
struct DailyTaskPoolConfig: Equatable {
    var enabled = true
    var count = 3
    var avoidRepeat = true
    var maxPerGroup = 2
    var entries: [DailyTaskPoolEntry] = DailyTaskPoolConfig.defaultEntries
    /// Target of the bonus "watch a video" task (0 = no bonus task).
    var bonusVideoTarget = 1

    /// The same pool as the RC default (used when the RC value has no usable kinds).
    static let defaultEntries: [DailyTaskPoolEntry] = [
        DailyTaskPoolEntry(kind: .winLevels, target: 5, weight: 10, group: "levels"),
        DailyTaskPoolEntry(kind: .earnStars, target: 10, weight: 8, group: "levels"),
        DailyTaskPoolEntry(kind: .firstTry, target: 3, weight: 6, group: "levels"),
        DailyTaskPoolEntry(kind: .threeStars, target: 1, weight: 4, group: "levels"),
        DailyTaskPoolEntry(kind: .hardLevel, target: 1, weight: 5, minLevel: 16, group: "levels"),
        DailyTaskPoolEntry(kind: .useBoosters, target: 2, weight: 5, minLevel: 13),
        DailyTaskPoolEntry(kind: .museumTask, target: 1, weight: 6),
        DailyTaskPoolEntry(kind: .spinWheel, target: 1, weight: 6),
        DailyTaskPoolEntry(kind: .dailyPuzzle, target: 1, weight: 6),
        DailyTaskPoolEntry(kind: .greenhouse, target: 2, weight: 6),
        DailyTaskPoolEntry(kind: .openPack, target: 1, weight: 4),
        DailyTaskPoolEntry(kind: .eventPlay, target: 3, weight: 6)
    ]

    init() {}

    /// Parses the RC object. Unknown kinds, the bonus kind, zero weights and zero targets are skipped; a kind
    /// listed twice keeps its first entry. Limits: 1...4 tasks a day, targets 1...50.
    init(_ o: RCObject) {
        enabled = o.bool("enabled", true)
        count = max(1, min(4, o.int("count", 3)))
        avoidRepeat = o.bool("avoid_repeat", true)
        maxPerGroup = max(1, o.int("max_per_group", 2))
        var seen = Set<DailyTaskKind>()
        var list: [DailyTaskPoolEntry] = []
        for raw in (o["kinds"] as? [Any]) ?? [] {
            guard let k = raw as? RCObject, let kind = DailyTaskKind(rawValue: k.string("id", "")),
                  kind != .watchAd, !seen.contains(kind) else { continue }
            let target = k.int("target", 0)
            let weight = k.double("weight", 1)
            guard target > 0, weight > 0 else { continue }
            seen.insert(kind)
            list.append(DailyTaskPoolEntry(kind: kind, target: min(50, target), weight: weight,
                                           minLevel: max(1, k.int("min_level", 1)),
                                           group: (k["group"] as? String).flatMap { $0.isEmpty ? nil : $0 }))
        }
        entries = list.isEmpty ? DailyTaskPoolConfig.defaultEntries : list
        let bonus = o.object("bonus")
        bonusVideoTarget = o["bonus"] == nil ? 1 : max(0, min(50, bonus.int("target", 1)))
    }
}

/// What the player can do today: decides which kinds may be picked (a task must be doable on its day).
struct DailyTaskContext: Equatable {
    /// Max unlocked level (`PlayerState.maxLevel`).
    var maxLevel = 1
    /// Unlocked boosters in stock (a "use boosters" task never asks for more than the player holds).
    var boostersInStock = 0
    /// A museum task exists in an open hall (stars come from the day's wins).
    var museumOpen = false
    /// The lucky wheel is unlocked and today's free spin is not used.
    var wheelOpen = false
    /// The puzzle of the day is unlocked and not solved today.
    var dailyPuzzleOpen = false
    var greenhouseOpen = false
    /// A pack is in hand, or today's daily gift holds one.
    var packAvailable = false
    /// A dig / board / merge event runs past the end of the day and is not finished.
    var eventPlayable = false
}

enum DailyTaskPool {
    /// Whether `e` can be offered to a player in `ctx` today.
    static func isAvailable(_ e: DailyTaskPoolEntry, in ctx: DailyTaskContext) -> Bool {
        guard ctx.maxLevel >= e.minLevel, e.target > 0, e.weight > 0 else { return false }
        switch e.kind {
        case .winLevels, .earnStars, .firstTry, .threeStars, .hardLevel: return true
        case .useBoosters: return ctx.boostersInStock >= e.target
        case .museumTask: return ctx.museumOpen
        case .spinWheel: return ctx.wheelOpen
        case .dailyPuzzle: return ctx.dailyPuzzleOpen
        case .greenhouse: return ctx.greenhouseOpen
        case .openPack: return ctx.packAvailable
        case .eventPlay: return ctx.eventPlayable
        case .watchAd: return false
        }
    }

    /// Seed of a day for a player: FNV-1a of "<dayKey>#<playerId>".
    static func seed(dayKey: String, playerId: String) -> UInt64 {
        RaceBots.fnv1a("\(dayKey)#\(playerId)")
    }

    /// The day's tasks: `config.count` different kinds, by weight, only kinds available in `context`.
    /// At most `maxPerGroup` kinds of one group; kinds of `previous` (the last played day) are taken only when
    /// nothing else is left. Same inputs -> same result. Never fewer than `count` while the always-available
    /// kinds exist (`DailyTaskKind.alwaysAvailable` fills what the config cannot).
    static func pick(config: DailyTaskPoolConfig, context: DailyTaskContext, dayKey: String, playerId: String,
                     previous: [String] = []) -> [DailyTaskPoolEntry] {
        var rng = CoreRNG(seed: seed(dayKey: dayKey, playerId: playerId))
        let candidates = config.entries.filter { isAvailable($0, in: context) }
        let old = Set(config.avoidRepeat ? previous : [])
        var picked: [DailyTaskPoolEntry] = []

        func groupFull(_ e: DailyTaskPoolEntry) -> Bool {
            guard let g = e.group else { return false }
            return picked.filter { $0.group == g }.count >= config.maxPerGroup
        }

        while picked.count < config.count {
            let left = candidates.filter { c in !picked.contains { $0.kind == c.kind } }
            guard !left.isEmpty else { break }
            // Strictest first: other groups and not yesterday's; then yesterday's; then the group cap goes.
            let open = left.filter { !groupFull($0) }
            let fresh = open.filter { !old.contains($0.kind.rawValue) }
            let pool = !fresh.isEmpty ? fresh : (!open.isEmpty ? open : left)
            let total = pool.reduce(0) { $0 + $1.weight }
            var x = rng.nextDouble() * total
            var choice = pool[pool.count - 1]
            for e in pool {
                x -= e.weight
                if x < 0 { choice = e; break }
            }
            picked.append(choice)
        }
        // A config with too few kinds for this player: fill with the always-possible ones.
        for (kind, target) in DailyTaskKind.alwaysAvailable where picked.count < config.count {
            if !picked.contains(where: { $0.kind == kind }) {
                picked.append(DailyTaskPoolEntry(kind: kind, target: target, weight: 1, group: "levels"))
            }
        }
        // Shown in the pool's own order (stable rows), not in the order of the draw.
        let order = Dictionary(config.entries.enumerated().map { ($1.kind, $0) }, uniquingKeysWith: { a, _ in a })
        return picked.sorted { a, b in
            let ia = order[a.kind] ?? Int.max, ib = order[b.kind] ?? Int.max
            return ia != ib ? ia < ib : a.kind.rawValue < b.kind.rawValue
        }
    }

    /// The bonus "watch a video" row: shown while it can be done (ads allowed and a video is ready), and kept
    /// once earned so a finished task never disappears with its reward.
    static func bonusVisible(_ task: DailyTaskProgress, isVIP: Bool, noAds: Bool, adAvailable: Bool) -> Bool {
        if task.isDone || task.claimed { return true }
        return !isVIP && !noAds && adAvailable
    }
}

/// Daily-task progress from systems without a `CoreSignal` (wheel, greenhouse, packs, mini-games):
/// one line at the place of the action, `DailyTaskHook.report(.spinWheel)`.
@MainActor
enum DailyTaskHook {
    static let events = PassthroughSubject<(kind: DailyTaskKind, amount: Int), Never>()
    static func report(_ kind: DailyTaskKind, _ amount: Int = 1) { events.send((kind: kind, amount: amount)) }
}
