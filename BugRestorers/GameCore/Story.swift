//
//  Story.swift
//  GameCore
//
//  Light story (docs/09 §14): the Dust King's gang (Mold, Rust, Soot) seized the museum; the curator and the
//  player's bugs take it back hall by hall; the finale is the golden hall.
//  Beats are short skippable dialogs (1-3 lines) shown BEFORE a campaign level from the museum/map:
//  - intro: first level from `story_intro_level` (once);
//  - boss: before every boss level, a villain taunts and the curator answers;
//  - defeat: before the level after a boss, the beaten villain waves a white flag;
//  - curator: every 10th level when no boss beat is near (+-4 levels), one warm line.
//  Plus a one-line villain taunt on a near-miss fail (rescue screen). ~1 beat per 10 levels in total.
//  Seen beats are kept in `PlayerState.fun.storySeen`; RC `story_enabled` switches everything off.
//

import Foundation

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
}

@MainActor
enum Story {
    static let villains = ["villain_mold", "villain_rust", "villain_soot"]
    static let king = "villain_dust_king"
    private static let lineVariants = 3
    private static let curatorMilestones = 8

    static var enabled: Bool { RemoteConfigService.shared.bool(.storyEnabled) }
    static var introLevel: Int { 6 }

    private static func seen(_ id: String) -> Bool { SaveStore.shared.state.fun.storySeen.contains(id) }

    static func markSeen(_ beat: StoryBeat) {
        guard !seen(beat.id) else { return }
        SaveStore.shared.update { $0.fun.storySeen.append(beat.id) }
        Analytics.send(name: "story_beat", params: ["id": beat.id])
    }

    /// 0-based index of boss `level` among all boss levels (nil if not a boss).
    /// RC boss list decoded once per call site (Economy.isBossLevel decodes JSON on every call).
    private static var bosses: BossLevelsConfig { Economy.shared.bossLevels }

    static func bossIndex(_ level: Int, _ cfg: BossLevelsConfig? = nil) -> Int? {
        let cfg = cfg ?? bosses
        guard level > 0, cfg.contains(level) else { return nil }
        return (1..<max(2, level)).filter { cfg.contains($0) }.count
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

    /// The beat to show before campaign level `n`, if any (not yet seen).
    static func beat(beforeLevel n: Int) -> StoryBeat? {
        guard enabled, n >= introLevel else { return nil }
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

    /// One-line villain taunt for a near-miss fail (nil when the story is off or before the intro).
    static func nearMissTaunt(level: Int) -> StoryLine? {
        guard enabled, seen("intro") else { return nil }
        let v = villains[abs(level) % villains.count]
        return StoryLine(speaker: v, pose: "hit", key: "story.taunt.near.\(abs(level) % lineVariants + 1)")
    }
}
