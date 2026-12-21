//
//  Story.swift
//  GameCore
//
//  Light story (docs/09 §14): the Dust King's gang (Mold, Rust, Soot) seized the museum; the curator and the
//  player's bugs take it back hall by hall; the finale is the golden hall.
//  Round 14 (item 6): the story is told in chapters, one per museum hall (StoryChapters.swift has the hall ->
//  villain table and the rules). Before a campaign level at most one short skippable dialog shows:
//  - enter: the first level of a hall, with a chapter card painted from the hall's own background;
//  - mid: half way, the villain teases one of the hall's paintings and the curator answers with a fact;
//  - boss: before the hall's last boss; defeat: right after that boss is won (after-win popup queue);
//  - open: when the hall's repairs are finished (called from the hall reveal); the Golden Hall closes the story.
//  A player who joins late (1.1.0 on level 300) gets the current hall only: `fun.storyBaseline`.
//  RC `story_enabled` switches the whole story off; `story_chapters` = false returns the 1.1.0 behaviour
//  (`legacyBeat`: intro, a taunt per boss, a white flag after it, a curator line every 10th level).
//  Item 5: the hall's villain also sits on the board frame on boss levels (UI/BossPresence.swift) - this file
//  tells who it is and gives the short barks. Seen beats live in `PlayerState.fun.storySeen`.
//

import Foundation
import Combine

struct StoryLine: Equatable, Hashable {
    /// Sprite id: "curator", "villain_mold", "villain_rust", "villain_soot", "villain_dust_king".
    let speaker: String
    /// Sprite pose: master / talk / wow / think / point / sad / happy (curator), master / hit / defeat (villains).
    let pose: String
    /// Localizable key of the line.
    let key: String

    var isVillain: Bool { speaker.hasPrefix("villain_") }
    var nameKey: String { "story.name.\(speaker)" }
}

struct StoryBeat: Identifiable, Equatable, Hashable {
    let id: String
    let lines: [StoryLine]
    /// The campaign level the beat opens (0 = not tied to a level start).
    var level: Int = 0
    /// Earlier beats of the same chapter that are dropped together with this one (late joiners).
    var skips: [String] = []
    /// Chapter card shown before the first line (hall entry).
    var card: StoryCard? = nil
}

@MainActor
enum Story {
    static let villains = StoryChapters.gang
    static let king = StoryChapters.king
    private static let lineVariants = 3
    private static let curatorMilestones = 8

    static var enabled: Bool { RemoteConfigService.shared.bool(.storyEnabled) }
    /// RC `story_chapters`: the story follows the museum halls (round 14); off = the 1.1.0 beats.
    static var chaptersEnabled: Bool { enabled && RemoteConfigService.shared.bool(.storyChapters) }
    /// RC `boss_presence`: the villain sits on the board frame on boss levels (display only).
    static var bossPresenceEnabled: Bool { RemoteConfigService.shared.bool(.bossPresence) }
    static var introLevel: Int { 6 }

    private static func seen(_ id: String) -> Bool { SaveStore.shared.state.fun.storySeen.contains(id) }
    static func isSeen(_ id: String) -> Bool { seen(id) }

    /// A beat was shown (or skipped): it and the chapter's earlier beats never show again.
    static func markSeen(_ beat: StoryBeat) {
        let fresh = !seen(beat.id)
        let ids = [beat.id] + beat.skips
        SaveStore.shared.update { s in
            for id in ids where !s.fun.storySeen.contains(id) { s.fun.storySeen.append(id) }
            if beat.level > 0 { s.fun.storyBeatLevel = beat.level }
        }
        guard fresh else { return }
        Analytics.log(name: "story_beat", params: ["id": beat.id])
        StoryDirector.shared.beatSeen(beat)
    }

    /// The beat to show before campaign level `n`, if any (not yet seen).
    static func beat(beforeLevel n: Int) -> StoryBeat? {
        guard enabled, n >= introLevel else { return nil }
        return chaptersEnabled ? chapterBeat(beforeLevel: n) : legacyBeat(beforeLevel: n)
    }

    // MARK: Chapters (round 14)

    /// The museum's rooms on the level line with their villains and beat levels.
    static func plan() -> StoryPlan {
        let content = MuseumContent.shared
        let rooms = Museum.shared.roomDefs.map {
            (id: $0.id, contentId: content.contentRoomId($0.id), levels: $0.levels)
        }
        let cfg = bosses
        return StoryPlan(rooms: rooms, introLevel: introLevel, isBoss: { cfg.contains($0) })
    }

    /// The level the player stood on when the chapters first ran (set once). Nothing behind it is shown.
    @discardableResult
    static func baseline() -> Int {
        let state = SaveStore.shared.state
        if state.fun.storyBaseline > 0 { return state.fun.storyBaseline }
        let b = max(1, state.maxLevel)
        SaveStore.shared.update { $0.fun.storyBaseline = b }
        return b
    }

    private static func progress() -> StoryProgress {
        let b = baseline()
        let state = SaveStore.shared.state
        return StoryProgress(seen: Set(state.fun.storySeen), baseline: b, frontier: max(1, state.maxLevel),
                             beatLevel: state.fun.storyBeatLevel)
    }

    private static func chapterBeat(beforeLevel n: Int) -> StoryBeat? {
        let busy: (Int) -> Bool = {
            MechanicIntro.mechanic(forLevel: $0) != nil || OnboardingDirector.shared.preLevelScene(level: $0) != nil
        }
        guard let pick = plan().pick(beforeLevel: n, progress: progress(), busy: busy) else { return nil }
        return beat(for: pick, level: n)
    }

    /// A chapter beat as a dialog: its lines, the earlier beats it drops and the chapter card on entry.
    static func chapterBeat(_ chapterId: String, _ kind: StoryBeatKind, level: Int = 0) -> StoryBeat? {
        guard let ch = StoryChapters.chapter(chapterId) else { return nil }
        let skips = StoryChapters.skipped(by: kind, chapterId: ch.id).map { StoryChapters.beatId(ch.id, $0) }
        let card = kind == .enter ? StoryCard(chapter: ch.number, roomId: ch.id, villain: ch.villain) : nil
        return StoryBeat(id: StoryChapters.beatId(ch.id, kind), lines: StoryChapters.lines(ch, kind),
                         level: level, skips: skips, card: card)
    }

    static func beat(for pick: StoryPick, level: Int) -> StoryBeat? {
        switch pick {
        case .chapter(let id, let kind):
            return chapterBeat(id, kind, level: level)
        case .minorBoss(_, let v, let i):
            return StoryBeat(id: pick.beatId, lines: [
                StoryLine(speaker: v, pose: "master", key: "story.\(v).taunt.\(i % lineVariants + 1)"),
                StoryLine(speaker: "curator", pose: "think", key: "story.curator.boss.\(i % lineVariants + 1)")
            ], level: level)
        case .minorDefeat(_, let v, let i):
            return StoryBeat(id: pick.beatId, lines: [
                StoryLine(speaker: v, pose: "defeat", key: "story.\(v).defeat.\(i % 2 + 1)"),
                StoryLine(speaker: "curator", pose: "happy", key: "story.curator.win.\(i % 2 + 1)")
            ], level: level)
        case .milestone(let n):
            let k = (n / 10) % curatorMilestones + 1
            return StoryBeat(id: pick.beatId, lines: [
                StoryLine(speaker: "curator", pose: k % 2 == 0 ? "talk" : "happy", key: "story.curator.milestone.\(k)")
            ], level: level)
        }
    }

    /// A beat that follows an event instead of a level start (after-win `defeat`, `open`, the Golden Hall):
    /// nil when it was already shown or the chapters are off.
    static func eventBeat(id: String) -> StoryBeat? {
        guard chaptersEnabled, !seen(id), let parsed = StoryChapters.parse(beatId: id) else { return nil }
        return chapterBeat(parsed.chapter.id, parsed.kind)
    }

    /// A counted win of campaign level `level`: the hall's villain gives up right after its last boss
    /// (after-win popup queue; when another popup takes that slot, the beat shows before the next level).
    static func levelWon(_ level: Int) {
        guard chaptersEnabled, level >= introLevel else { return }
        let p = progress()
        // Only the win that moved the campaign forward (not a replay for stars), and never behind the baseline.
        guard level + 1 == p.frontier, level >= p.baseline,
              let ch = plan().chapterFinishing(at: level) else { return }
        let id = StoryChapters.beatId(ch.id, .defeat)
        guard !p.seen.contains(id) else { return }
        PopupQueue.shared.enqueue(PopupRequest(id: "story_\(id)", kind: .story, payload: id))
    }

    /// The hall's repairs are finished (called from the hall reveal): the hall's `open` beat follows the
    /// "Hall open!" scene once the museum is idle again.
    static func hallOpened(_ roomId: String) {
        guard chaptersEnabled, roomId != StoryChapters.goldenHall, StoryChapters.chapter(roomId) != nil,
              Museum.shared.state(roomId).completed else { return }
        let id = StoryChapters.beatId(roomId, .open)
        guard !seen(id) else { return }
        StoryDirector.shared.presentWhenIdle(id, after: 2.2)
    }

    enum GoldenMoment { case opened, taskDone }

    /// The Golden Hall has no levels: its beats follow its tasks (see `StoryChapters.goldenKind`).
    static func goldenHall(_ moment: GoldenMoment) {
        guard chaptersEnabled, GoldenHall.shared.isUnlocked else { return }
        let tasks = GoldenHall.shared.tasks
        let done = tasks.filter(\.done).count
        let seenIds = Set(SaveStore.shared.state.fun.storySeen)
        guard let kind = StoryChapters.goldenKind(done: done, total: tasks.count, seen: seenIds) else { return }
        let id = StoryChapters.beatId(StoryChapters.goldenHall, kind)
        if kind == .open {
            // The epilogue plays over the museum, after the player leaves the hall.
            StoryDirector.shared.presentWhenIdle(id, after: 0.6)
        } else {
            StoryDirector.shared.presentOverGoldenHall(id, after: moment == .opened ? 0.7 : 1.4)
        }
    }

    // MARK: The boss on the board (item 5) and one-line taunts

    /// Villain of the hall that holds `level` (the 1.1.0 rotation when the chapters are off).
    static func villain(forLevel level: Int) -> String {
        if chaptersEnabled { return plan().villain(forLevel: level) }
        let cfg = bosses
        if let k = bossIndex(level, cfg) { return villain(forBoss: k, level: level, last: lastBossLevel(cfg)) }
        return villains[abs(level) % villains.count]
    }

    /// The villain who sits on the board frame of campaign level `level`: only on boss levels, RC `boss_presence`.
    static func bossVillain(level: Int) -> String? {
        guard bossPresenceEnabled, level > 0, bosses.contains(level) else { return nil }
        return villain(forLevel: level)
    }

    /// The boss's short line when the level opens (nil when the story is off).
    static func bossBark(level: Int, villain: String) -> String? {
        guard enabled else { return nil }
        let attempt = SaveStore.shared.state.failStreak
        return L(StoryChapters.barkKey(villain: villain, .enter, seed: level / 5 + attempt))
    }

    /// The boss's one line on the rescue screen of a lost boss level (FailView), nil elsewhere.
    static func bossFailTaunt(level: Int) -> StoryLine? {
        guard enabled, let v = bossVillain(level: level) else { return nil }
        let attempt = SaveStore.shared.state.failStreak
        return StoryLine(speaker: v, pose: "master", key: StoryChapters.barkKey(villain: v, .fail, seed: level / 5 + attempt))
    }

    /// One-line villain taunt for a near-miss fail (nil when the story is off or before the intro).
    static func nearMissTaunt(level: Int) -> StoryLine? {
        guard enabled, seen("intro") else { return nil }
        let v = chaptersEnabled ? plan().villain(forLevel: level) : villains[abs(level) % villains.count]
        return StoryLine(speaker: v, pose: "hit", key: "story.taunt.near.\(abs(level) % lineVariants + 1)")
    }

    // MARK: 1.1.0 beats (RC `story_chapters` = false)

    /// 0-based index of boss `level` among all boss levels (nil if not a boss).
    /// RC boss list decoded once per call site (Economy.isBossLevel decodes JSON on every call).
    private static var bosses: BossLevelsConfig { Economy.shared.bossLevels }

    static func bossIndex(_ level: Int, _ cfg: BossLevelsConfig? = nil) -> Int? {
        let cfg = cfg ?? bosses
        guard level > 0, cfg.contains(level) else { return nil }
        return (1..<level).filter { cfg.contains($0) }.count
    }

    private static func lastBossLevel(_ cfg: BossLevelsConfig) -> Int {
        let n = max(1, LevelStore.shared.count)
        return (1...n).last { cfg.contains($0) } ?? n
    }

    /// Villain of the k-th boss: Mold, Rust, Soot in turn; every 5th boss and the last one is the Dust King.
    static func villain(forBoss k: Int, level: Int, last: Int) -> String {
        if level == last || (k + 1) % 5 == 0 { return king }
        return villains[k % villains.count]
    }

    private static func legacyBeat(beforeLevel n: Int) -> StoryBeat? {
        let cfg = bosses
        let last = lastBossLevel(cfg)
        if !seen("intro") {
            return StoryBeat(id: "intro", lines: [
                StoryLine(speaker: "curator", pose: "wow", key: "story.intro.1"),
                StoryLine(speaker: "curator", pose: "point", key: "story.intro.2"),
                StoryLine(speaker: king, pose: "master", key: "story.intro.3")
            ])
        }
        if let k = bossIndex(n, cfg) {
            let id = "boss_\(n)"
            guard !seen(id) else { return nil }
            let v = villain(forBoss: k, level: n, last: last)
            var lines = [StoryLine(speaker: v, pose: "master", key: "story.\(v).taunt.\(k % lineVariants + 1)"),
                         StoryLine(speaker: "curator", pose: "think", key: "story.curator.boss.\(k % lineVariants + 1)")]
            if n == last {
                lines = [StoryLine(speaker: king, pose: "master", key: "story.final.1"),
                         StoryLine(speaker: "curator", pose: "point", key: "story.final.2")]
            }
            return StoryBeat(id: id, lines: lines)
        }
        if n > 1, let k = bossIndex(n - 1, cfg) {
            let id = "defeat_\(n - 1)"
            guard !seen(id) else { return nil }
            let v = villain(forBoss: k, level: n - 1, last: last)
            return StoryBeat(id: id, lines: [
                StoryLine(speaker: v, pose: "defeat", key: "story.\(v).defeat.\(k % 2 + 1)"),
                StoryLine(speaker: "curator", pose: "happy", key: "story.curator.win.\(k % 2 + 1)")
            ])
        }
        if n % 10 == 0 {
            let id = "curator_\(n)"
            guard !seen(id) else { return nil }
            let bossNear = ((n - 4)...(n + 4)).contains { $0 > 0 && cfg.contains($0) }
            guard !bossNear else { return nil }
            let k = (n / 10) % curatorMilestones + 1
            return StoryBeat(id: id, lines: [StoryLine(speaker: "curator", pose: k % 2 == 0 ? "talk" : "happy",
                                                       key: "story.curator.milestone.\(k)")])
        }
        return nil
    }
}

// MARK: - Director

/// Shows the beats that follow an event instead of a level start. One instance listens to the wins from
/// launch (AppBootstrap); every wait is a cancellable Task that ends by itself.
@MainActor
final class StoryDirector {
    static let shared = StoryDirector()

    private var cancellables = Set<AnyCancellable>()
    private var waiting: [String: Task<Void, Never>] = [:]

    private init() {
        CoreBus.signals
            .sink { signal in
                if case .levelWon(let level, _, _) = signal { Story.levelWon(level) }
            }
            .store(in: &cancellables)
    }

    /// The Golden Hall's last task was shown as won: the epilogue follows over the museum.
    func beatSeen(_ beat: StoryBeat) {
        if beat.id == StoryChapters.beatId(StoryChapters.goldenHall, .defeat) {
            presentWhenIdle(StoryChapters.beatId(StoryChapters.goldenHall, .open), after: 0.6)
        }
    }

    /// Shows the beat over the museum once nothing else is on screen: checked twice in a row (the router
    /// brings its queued screens 0.25 s after the stack empties), for five minutes at most.
    func presentWhenIdle(_ beatId: String, after delay: Double) {
        guard waiting[beatId] == nil else { return }
        waiting[beatId] = Task { @MainActor [weak self] in
            defer { self?.waiting[beatId] = nil }
            try? await Task.sleep(nanoseconds: UInt64(max(0, delay) * 1_000_000_000))
            var idle = 0
            for _ in 0..<600 {
                if Task.isCancelled { return }
                let router = AppRouter.shared
                idle = router.route == .home && router.overlays.isEmpty && router.game == nil ? idle + 1 : 0
                if idle >= 2 {
                    if let beat = Story.eventBeat(id: beatId) { router.enqueue(.story(beat, 0)) }
                    return
                }
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
        }
    }

    /// Shows the beat on top of the open Golden Hall (nothing else above it), or not at all this time.
    func presentOverGoldenHall(_ beatId: String, after delay: Double) {
        guard waiting[beatId] == nil else { return }
        waiting[beatId] = Task { @MainActor [weak self] in
            defer { self?.waiting[beatId] = nil }
            try? await Task.sleep(nanoseconds: UInt64(max(0, delay) * 1_000_000_000))
            let router = AppRouter.shared
            guard !Task.isCancelled, router.game == nil, router.overlays.last?.id == Overlay.goldenHall.id,
                  let beat = Story.eventBeat(id: beatId) else { return }
            router.push(.story(beat, 0))
        }
    }
}
