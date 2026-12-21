//
//  StoryChapters.swift
//  GameCore
//
//  Round 14, item 6: the story follows the museum. Every hall is a chapter with its own villain and five
//  beats: `enter` (first level of the hall, with a chapter card), `mid` (a taunt about one of the hall's
//  paintings and the curator's fact about it), `boss` (before the hall's last boss), `defeat` (after that boss
//  is won) and `open` (the hall's repairs are finished). The finale is the Golden Hall, not level 1000.
//  This file is the pure part: who holds which hall, the line keys and the rules "which beat before level n".
//  No singletons here, so the tests run it on plain values; `Story` (Story.swift) feeds it the save and shows
//  the result. Texts: l10n/pending/story.json (`story.ch.<hall>.<beat>.<n>`), glossary l10n/glossary_story.md.
//

import Foundation

enum StoryBeatKind: String, CaseIterable {
    case enter, mid, boss, defeat, open
}

struct StoryChapter: Equatable, Identifiable {
    /// Museum room id (museum.json), or `StoryChapters.goldenHall`.
    let id: String
    /// 1-based, in museum order; the Golden Hall is the last one.
    let number: Int
    /// Sprite id of the hall's villain.
    let villain: String
}

/// Chapter card shown over an `enter` beat: the hall's own painted background, "Chapter N" and the hall name.
struct StoryCard: Equatable, Hashable {
    let chapter: Int
    let roomId: String
    let villain: String
}

enum StoryChapters {
    static let goldenHall = "golden_hall"
    static let lobby = "lobby"
    static let mold = "villain_mold"
    static let rust = "villain_rust"
    static let soot = "villain_soot"
    static let king = "villain_dust_king"
    static let curator = "curator"
    static let gang = [mold, rust, soot]
    /// Legacy id of the intro: it is the lobby's `enter` beat, so players who saw it keep it seen.
    static let introId = "intro"

    /// Hall -> villain (meeting r14: Mold - Renaissance, Baroque; Rust - Clock Room, Sculpture Garden;
    /// Soot - Russian Classics, Dutch; King - Masterpieces, Golden Hall; the rest by theme, never the same
    /// villain in two halls in a row).
    static let all: [StoryChapter] = {
        let table: [(String, String)] = [
            (lobby, king),                    // the King walks in through the front door (the intro)
            ("renaissance", mold),            // old damp walls
            ("post_impressionism", rust),     // everything hangs on nails
            ("dutch_golden_age", soot),       // candles; darkened varnish of The Night Watch
            ("ukiyo_e", mold),                // waves, showers, waterfalls
            ("modern", rust),                 // hates everything new and shiny
            ("impressionism", soot),          // switches the light off
            ("romanticism", rust),            // storms and salty spray
            ("baroque", mold),                // velvet and heavy curtains
            ("russian_classics", soot),       // stoves, samovars, candles
            ("islamic_art", king),            // carpets hold so much dust
            ("chinese_painting", mold),       // silk scrolls and mountain mist
            ("art_nouveau", soot),            // gas lamps and Le Chat Noir
            ("sculpture_garden", rust),       // gates, fences, a fountain
            ("masterpieces", king),           // the main hall
            ("winter_garden", soot),          // the glass roof
            ("clock_room", rust),             // gears and springs
            ("greenhouse", mold),             // damp, warm, cozy
            (goldenHall, king)                // the throne room: the finale
        ]
        return table.enumerated().map { StoryChapter(id: $0.element.0, number: $0.offset + 1, villain: $0.element.1) }
    }()

    private static let byId: [String: StoryChapter] =
        Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

    static func chapter(_ id: String) -> StoryChapter? { byId[id] }

    // MARK: Beat ids

    static func beatId(_ chapterId: String, _ kind: StoryBeatKind) -> String {
        chapterId == lobby && kind == .enter ? introId : "ch.\(chapterId).\(kind.rawValue)"
    }

    static func parse(beatId id: String) -> (chapter: StoryChapter, kind: StoryBeatKind)? {
        if id == introId {
            guard let ch = chapter(lobby) else { return nil }
            return (ch, .enter)
        }
        guard id.hasPrefix("ch.") else { return nil }
        let rest = id.dropFirst(3)
        guard let dot = rest.lastIndex(of: "."),
              let kind = StoryBeatKind(rawValue: String(rest[rest.index(after: dot)...])),
              let ch = chapter(String(rest[..<dot])) else { return nil }
        return (ch, kind)
    }

    /// Earlier beats of the chapter that are dropped when `kind` shows (a late joiner never gets them later).
    /// A hall's `open` comes from the museum repairs, not from levels, so it drops nothing; in the Golden
    /// Hall all five beats follow its tasks in order.
    static func skipped(by kind: StoryBeatKind, chapterId: String) -> [StoryBeatKind] {
        let order: [StoryBeatKind] = chapterId == goldenHall ? [.enter, .mid, .boss, .defeat, .open]
                                                             : [.enter, .mid, .boss, .defeat]
        guard let i = order.firstIndex(of: kind) else { return [] }
        return Array(order[..<i])
    }

    // MARK: Lines

    /// The lines of a beat: who speaks in which pose, and the catalog key.
    static func lines(_ ch: StoryChapter, _ kind: StoryBeatKind) -> [StoryLine] {
        if ch.id == lobby && kind == .enter {
            return [StoryLine(speaker: curator, pose: "wow", key: "story.intro.1"),
                    StoryLine(speaker: curator, pose: "point", key: "story.intro.2"),
                    StoryLine(speaker: king, pose: "master", key: "story.intro.3")]
        }
        let v = ch.villain
        let cast: [(String, String)]
        switch kind {
        case .enter: cast = [(v, "master"), (curator, "point")]
        case .mid: cast = [(v, "master"), (curator, "talk")]
        case .boss: cast = [(v, "master"), (curator, "think")]
        case .defeat: cast = [(v, "defeat"), (curator, "happy")]
        case .open:
            cast = ch.id == goldenHall
                ? [(curator, "wow"), (v, "defeat"), (curator, "think"), (v, "master"), (curator, "happy")]
                : [(curator, "wow"), (v, "defeat")]
        }
        return cast.enumerated().map {
            StoryLine(speaker: $0.element.0, pose: $0.element.1, key: "story.ch.\(ch.id).\(kind.rawValue).\($0.offset + 1)")
        }
    }

    /// Every line key of every chapter beat (the tests check them against the catalog and the pending file).
    static var allLineKeys: [String] {
        all.flatMap { ch in StoryBeatKind.allCases.flatMap { lines(ch, $0).map(\.key) } }
    }

    // MARK: Barks of the boss on the board (item 5)

    enum Bark: String { case enter, fail }
    static let barkVariants = 3

    static func barkKey(villain: String, _ bark: Bark, seed: Int) -> String {
        "story.bark.\(villain).\(bark.rawValue).\(abs(seed) % barkVariants + 1)"
    }

    static var allBarkKeys: [String] {
        (gang + [king]).flatMap { v in
            [Bark.enter, .fail].flatMap { b in (0..<barkVariants).map { barkKey(villain: v, b, seed: $0) } }
        }
    }

    // MARK: Golden Hall (no levels: its beats follow the hall's tasks)

    /// The beat due in the Golden Hall with `done` of `total` tasks finished, or nil when it was shown.
    /// Only the latest stage shows (a player who already finished the hall gets the finale, not five dialogs).
    static func goldenKind(done: Int, total: Int, seen: Set<String>) -> StoryBeatKind? {
        guard total > 0 else { return nil }
        func unseen(_ k: StoryBeatKind) -> Bool { !seen.contains(beatId(goldenHall, k)) }
        let stage: StoryBeatKind
        if done >= total {
            stage = unseen(.defeat) ? .defeat : .open
        } else if total >= 2 && done >= total - 1 {
            stage = .boss
        } else if done > 0 && done * 2 >= total {
            stage = .mid
        } else {
            stage = .enter
        }
        return unseen(stage) ? stage : nil
    }
}

// MARK: - Level layout

/// One museum room on the level line.
struct StoryHall: Equatable {
    let id: String
    let levels: ClosedRange<Int>
    let villain: String
    /// Nil for wings past the bundled rooms: they have no chapter texts, only the generic lines.
    let chapter: StoryChapter?
    /// First level a beat may show before (the story starts at the intro level).
    let start: Int
    /// The chapter's last stand: the last boss level of the hall, or its last level when it has no boss.
    let finale: Int
    /// Level of the `mid` beat (nil in a hall too short for one).
    let mid: Int?
    let bosses: [Int]

    /// Bosses with a generic taunt: all of a wing's, and a chapter's bosses before its last one.
    var minorBosses: [Int] { chapter == nil ? bosses : bosses.filter { $0 != finale } }
}

/// What the player's save says about the story.
struct StoryProgress: Equatable {
    var seen: Set<String> = []
    /// The next level to play when the chapters first ran. Nothing behind it is ever shown: a 1.1.0 player
    /// on level 300 joins the story in the current hall instead of getting 50 dialogs in a row.
    var baseline: Int = 1
    /// The next level to play now: beats show only before a level that is not won yet (never on a replay).
    var frontier: Int = 1
    /// A beat was already shown before this level (one beat per level start).
    var beatLevel: Int = 0
}

enum StoryPick: Equatable {
    case chapter(String, StoryBeatKind)
    /// Generic taunt before a boss that is not a chapter's last one (existing `story.<villain>.taunt.N`).
    case minorBoss(level: Int, villain: String, index: Int)
    /// Generic white flag before the level after a wing's boss.
    case minorDefeat(level: Int, villain: String, index: Int)
    /// One warm curator line on a round level of a wing.
    case milestone(level: Int)

    var beatId: String {
        switch self {
        case .chapter(let id, let kind): return StoryChapters.beatId(id, kind)
        case .minorBoss(let level, _, _): return "boss_\(level)"
        case .minorDefeat(let level, _, _): return "defeat_\(level)"
        case .milestone(let level): return "curator_\(level)"
        }
    }
}

struct StoryPlan {
    let halls: [StoryHall]
    let introLevel: Int
    private let isBoss: (Int) -> Bool

    /// `rooms` in museum order: id, the bundled room whose content it reuses (itself for bundled rooms) and
    /// its level range. `isBoss` is the RC boss rule.
    init(rooms: [(id: String, contentId: String, levels: ClosedRange<Int>)], introLevel: Int,
         isBoss: @escaping (Int) -> Bool) {
        self.introLevel = introLevel
        self.isBoss = isBoss
        var out: [StoryHall] = []
        for (k, r) in rooms.enumerated() {
            let chapter = StoryChapters.chapter(r.id).flatMap { $0.id == StoryChapters.goldenHall ? nil : $0 }
            let villain = chapter?.villain ?? StoryChapters.chapter(r.contentId)?.villain
                ?? StoryChapters.gang[k % StoryChapters.gang.count]
            let bosses = r.levels.filter(isBoss)
            let start = max(r.levels.lowerBound, introLevel)
            let finale = bosses.last ?? r.levels.upperBound
            out.append(StoryHall(id: r.id, levels: r.levels, villain: villain, chapter: chapter, start: start,
                                 finale: finale, mid: StoryPlan.midLevel(start: start, finale: finale, isBoss: isBoss),
                                 bosses: bosses))
        }
        halls = out
    }

    /// About half way to the last stand, never on a boss level or right after one (those have their own beats).
    static func midLevel(start: Int, finale: Int, isBoss: (Int) -> Bool) -> Int? {
        guard finale - start >= 4 else { return nil }
        var m = start + (finale - start) / 2
        while m < finale && (isBoss(m) || isBoss(m - 1)) { m += 1 }
        return m < finale ? m : nil
    }

    func hall(containing level: Int) -> StoryHall? {
        halls.first { $0.levels.contains(level) }
    }

    func hall(_ id: String) -> StoryHall? {
        halls.first { $0.id == id }
    }

    /// Villain of the hall that holds `level`; the gang in turn outside the museum's rooms.
    func villain(forLevel level: Int) -> String {
        hall(containing: level)?.villain ?? StoryChapters.gang[abs(level) % StoryChapters.gang.count]
    }

    /// How many generic boss taunts this villain gave before `level` (their 3 lines rotate, so the same line
    /// does not come back for a long time).
    func minorIndex(level: Int, villain: String) -> Int {
        halls.reduce(0) { n, h in h.villain == villain ? n + h.minorBosses.filter { $0 < level }.count : n }
    }

    /// The beat to show before level `n`, if any. `busy` marks a level that already opens with another
    /// scene (a new bug, a new mechanic): the hall's entry and mid beats wait for the next level then.
    /// Order: the white flag of the hall just finished (when its after-win dialog did not show), the last
    /// stand, the hall's entry, a generic boss taunt, a wing's white flag, the mid beat, a wing's milestone.
    func pick(beforeLevel n: Int, progress p: StoryProgress, busy: (Int) -> Bool = { _ in false }) -> StoryPick? {
        guard n >= introLevel, n >= p.frontier, n >= p.baseline, p.beatLevel != n else { return nil }
        func fresh(_ id: String) -> Bool { !p.seen.contains(id) }
        func unseen(_ ch: StoryChapter, _ kind: StoryBeatKind) -> Bool { fresh(StoryChapters.beatId(ch.id, kind)) }

        let before = hall(containing: n - 1)
        if let h = before, let ch = h.chapter, h.finale == n - 1, n - 1 >= p.baseline, unseen(ch, .defeat) {
            return .chapter(ch.id, .defeat)
        }
        guard let h = hall(containing: n) else { return nil }
        if let ch = h.chapter {
            if n == h.finale, unseen(ch, .boss) { return .chapter(ch.id, .boss) }
            let isIntro = StoryChapters.beatId(ch.id, .enter) == StoryChapters.introId
            if n >= h.start, n <= h.finale, unseen(ch, .enter), isIntro || !busy(n) { return .chapter(ch.id, .enter) }
        }
        if h.minorBosses.contains(n), fresh("boss_\(n)") {
            return .minorBoss(level: n, villain: h.villain, index: minorIndex(level: n, villain: h.villain))
        }
        if let w = before, w.chapter == nil, w.bosses.contains(n - 1), n - 1 >= p.baseline, fresh("defeat_\(n - 1)") {
            return .minorDefeat(level: n - 1, villain: w.villain, index: minorIndex(level: n - 1, villain: w.villain))
        }
        if let ch = h.chapter, let m = h.mid, m >= p.baseline, n >= m, n < h.finale, unseen(ch, .mid), !busy(n) {
            return .chapter(ch.id, .mid)
        }
        if h.chapter == nil, n % 10 == 0, fresh("curator_\(n)"),
           !((n - 4)...(n + 4)).contains(where: { $0 > 0 && isBoss($0) }) {
            return .milestone(level: n)
        }
        return nil
    }

    /// The chapter whose last stand is `level` (its `defeat` beat follows that win).
    func chapterFinishing(at level: Int) -> StoryChapter? {
        guard let h = hall(containing: level), h.finale == level else { return nil }
        return h.chapter
    }
}
