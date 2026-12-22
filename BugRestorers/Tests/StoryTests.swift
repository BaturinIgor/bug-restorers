//
//  StoryTests.swift
//  BugRestorersTests
//
//  Round 14, items 5-6: the story chapters by museum halls (GameCore/StoryChapters.swift, Story.swift).
//  - every hall of museum.json (and the Golden Hall) is a chapter with a villain; the meeting's assignments;
//  - every line key exists in l10n/pending/story.json and in the built catalog, in English and Russian;
//  - a beat never shows twice, one beat per level start, the chapter order enter < mid < boss < defeat;
//  - catch-up: a 1.1.0 player far into the campaign gets the current hall only;
//  - the Golden Hall stages, old saves, RC defaults.
//  The rules are pure (StoryPlan on plain values), so no test touches the player's save.
//

import XCTest
@testable import BugRestorers

@MainActor
final class StoryTests: XCTestCase {
    private let bosses = BossLevelsConfig.standard

    // MARK: Helpers

    /// museum.json rooms on the level line.
    private func bundledRooms() throws -> [(id: String, contentId: String, levels: ClosedRange<Int>)] {
        let rooms = try XCTUnwrap(MuseumContent.shared.file?.rooms, "museum.json is not in the bundle")
        return rooms.compactMap { r in
            guard r.levels.count >= 2, r.levels[0] <= r.levels[1] else { return nil }
            return (id: r.id, contentId: r.id, levels: r.levels[0]...r.levels[1])
        }
    }

    private func makePlan(extra: [(id: String, contentId: String, levels: ClosedRange<Int>)] = []) throws -> StoryPlan {
        let cfg = bosses
        return StoryPlan(rooms: try bundledRooms() + extra, introLevel: 6, isBoss: { cfg.contains($0) })
    }

    /// Plays levels `from...to` in order as the campaign frontier: shows the beat picked before each level
    /// (marking it and the beats it drops as seen) and, with `afterWin`, the defeat beat right after a hall's
    /// last stand. Returns (level, beat id) in the order shown.
    private func walk(_ plan: StoryPlan, from: Int, to: Int, progress p: inout StoryProgress, afterWin: Bool = true,
                      busy: @escaping (Int) -> Bool = { _ in false }) -> [(level: Int, id: String)] {
        var log: [(level: Int, id: String)] = []
        for n in from...to {
            p.frontier = n
            if let pick = plan.pick(beforeLevel: n, progress: p, busy: busy) {
                XCTAssertFalse(p.seen.contains(pick.beatId), "\(pick.beatId) shown twice (level \(n))")
                p.seen.insert(pick.beatId)
                if case .chapter(let id, let kind) = pick {
                    for k in StoryChapters.skipped(by: kind, chapterId: id) { p.seen.insert(StoryChapters.beatId(id, k)) }
                }
                p.beatLevel = n
                log.append((n, pick.beatId))
                XCTAssertNil(plan.pick(beforeLevel: n, progress: p, busy: busy), "second beat before level \(n)")
            }
            // The level is won.
            if afterWin, n >= p.baseline, let ch = plan.chapterFinishing(at: n) {
                let id = StoryChapters.beatId(ch.id, .defeat)
                if !p.seen.contains(id) {
                    p.seen.insert(id)
                    log.append((n, id))
                }
            }
        }
        return log
    }

    private func pendingStrings() throws -> [String: [String: String]] {
        // Tests/StoryTests.swift -> BugRestorers -> repository root.
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let url = root.appendingPathComponent("l10n/pending/story.json")
        guard let data = try? Data(contentsOf: url) else {
            throw XCTSkip("l10n/pending/story.json is not readable from the test host")
        }
        return try JSONDecoder().decode([String: [String: String]].self, from: data)
    }

    // MARK: Hall -> villain

    func testEveryHallIsAChapterWithAVillain() throws {
        let ids = try bundledRooms().map { $0.id }
        XCTAssertGreaterThanOrEqual(ids.count, 18)
        for id in ids {
            XCTAssertNotNil(StoryChapters.chapter(id), "hall \(id) has no chapter")
        }
        // The rooms the game really shows (RC `museum_rooms`) are covered too.
        for def in MuseumContent.shared.rooms {
            XCTAssertNotNil(StoryChapters.chapter(def.id), "RC room \(def.id) has no chapter")
        }
        let chapters = StoryChapters.all
        XCTAssertEqual(Set(chapters.map(\.id)), Set(ids + [StoryChapters.goldenHall]))
        XCTAssertEqual(Set(chapters.map(\.id)).count, chapters.count, "a hall is listed twice")
        XCTAssertEqual(chapters.map(\.number), Array(1...chapters.count))
        // Chapters go in museum order and end in the Golden Hall.
        XCTAssertEqual(chapters.dropLast().map(\.id), ids)
        XCTAssertEqual(chapters.last?.id, StoryChapters.goldenHall)
        let cast = Set(StoryChapters.gang + [StoryChapters.king])
        XCTAssertEqual(cast.count, 4)
        XCTAssertEqual(Set(chapters.map(\.villain)), cast, "every villain holds a hall")
    }

    func testMeetingAssignmentsAndNoVillainTwiceInARow() {
        let expected: [String: String] = [
            "renaissance": StoryChapters.mold, "baroque": StoryChapters.mold,
            "clock_room": StoryChapters.rust, "sculpture_garden": StoryChapters.rust,
            "russian_classics": StoryChapters.soot, "dutch_golden_age": StoryChapters.soot,
            "masterpieces": StoryChapters.king, StoryChapters.goldenHall: StoryChapters.king
        ]
        for (hall, villain) in expected {
            XCTAssertEqual(StoryChapters.chapter(hall)?.villain, villain, hall)
        }
        let order = StoryChapters.all.map(\.villain)
        for i in 1..<order.count {
            XCTAssertNotEqual(order[i], order[i - 1], "the same villain in chapters \(i) and \(i + 1)")
        }
    }

    func testPlanGivesEveryRoomAVillainIncludingWings() throws {
        let p = try makePlan(extra: [(id: "wing1_a", contentId: "renaissance", levels: 576...600),
                                 (id: "wing1_b", contentId: "post_impressionism", levels: 601...625)])
        for h in p.halls {
            XCTAssertTrue(h.villain.hasPrefix("villain_"), h.id)
        }
        XCTAssertNil(p.hall("wing1_a")?.chapter, "a wing has no chapter texts")
        XCTAssertEqual(p.hall("wing1_a")?.villain, StoryChapters.mold, "a wing keeps the villain of the room it repeats")
        XCTAssertEqual(p.villain(forLevel: 30), StoryChapters.mold)       // Renaissance
        XCTAssertEqual(p.villain(forLevel: 100), StoryChapters.soot)      // Dutch Golden Age
        XCTAssertEqual(p.villain(forLevel: 500), StoryChapters.king)      // Masterpieces
        XCTAssertEqual(p.villain(forLevel: 550), StoryChapters.rust)      // Clock Room
    }

    // MARK: Texts

    func testEveryLineKeyExistsInThePendingFileInEnglishAndRussian() throws {
        let strings = try pendingStrings()
        let keys = StoryChapters.allLineKeys.filter { !$0.hasPrefix("story.intro.") } + StoryChapters.allBarkKeys
            + ["story.chapter"]
        XCTAssertEqual(Set(keys).count, keys.count, "a line key is used twice")
        for key in keys {
            let entry = strings[key]
            XCTAssertNotNil(entry, "\(key) is missing in l10n/pending/story.json")
            for lang in ["en", "ru"] {
                let text = entry?[lang]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                XCTAssertFalse(text.isEmpty, "\(key) has no \(lang) text")
                // A dialog line fits the box on iPhone SE; a bark fits the small bubble over the board.
                let limit = key.hasPrefix("story.bark.") ? 45 : 90
                XCTAssertLessThanOrEqual(text.count, limit, "\(key) (\(lang)) is longer than \(limit) characters")
            }
        }
        // Nothing in the file is left without a place in the story.
        XCTAssertEqual(Set(strings.keys), Set(keys))
    }

    func testEveryLineIsInTheBuiltCatalogInEnglishAndRussian() throws {
        let keys = StoryChapters.allLineKeys + StoryChapters.allBarkKeys + ["story.chapter"]
            + (StoryChapters.gang + [StoryChapters.king, StoryChapters.curator]).map { "story.name.\($0)" }
        for lang in ["en", "ru"] {
            let bundle = try XCTUnwrap(CoreLocale.lprojBundle(for: lang), "\(lang).lproj")
            for key in keys {
                let text = bundle.localizedString(forKey: key, value: nil, table: "Localizable")
                XCTAssertNotEqual(text, key, "\(key) is not in the \(lang) catalog")
                XCTAssertFalse(text.isEmpty, key)
            }
        }
    }

    func testBeatsHaveTheirCastAndLineCounts() {
        for ch in StoryChapters.all {
            for kind in StoryBeatKind.allCases {
                let lines = StoryChapters.lines(ch, kind)
                let golden = ch.id == StoryChapters.goldenHall
                let expected = ch.id == StoryChapters.lobby && kind == .enter ? 3 : (golden && kind == .open ? 5 : 2)
                XCTAssertEqual(lines.count, expected, "\(ch.id).\(kind.rawValue)")
                XCTAssertTrue(lines.contains { $0.speaker == StoryChapters.curator }, "\(ch.id).\(kind.rawValue): no curator")
                XCTAssertTrue(lines.contains { $0.speaker == ch.villain }, "\(ch.id).\(kind.rawValue): no villain")
                if kind == .defeat {
                    XCTAssertEqual(lines.first?.pose, "defeat")
                }
            }
        }
        XCTAssertEqual(StoryChapters.allBarkKeys.count, 4 * 2 * StoryChapters.barkVariants)
        XCTAssertEqual(Set(StoryChapters.allBarkKeys).count, StoryChapters.allBarkKeys.count)
        // Any seed gives a real variant.
        for seed in [-7, 0, 1, 2, 3, 100] {
            XCTAssertTrue(StoryChapters.allBarkKeys.contains(StoryChapters.barkKey(villain: StoryChapters.rust, .fail, seed: seed)))
        }
    }

    func testBeatIdsRoundTripAndTheIntroStaysTheLobbyEntry() {
        XCTAssertEqual(StoryChapters.beatId(StoryChapters.lobby, .enter), "intro")
        for ch in StoryChapters.all {
            for kind in StoryBeatKind.allCases {
                let id = StoryChapters.beatId(ch.id, kind)
                let parsed = StoryChapters.parse(beatId: id)
                XCTAssertEqual(parsed?.chapter, ch, id)
                XCTAssertEqual(parsed?.kind, kind, id)
            }
        }
        XCTAssertNil(StoryChapters.parse(beatId: "boss_30"))
        XCTAssertNil(StoryChapters.parse(beatId: "ch.nowhere.enter"))
        XCTAssertEqual(StoryChapters.skipped(by: .boss, chapterId: "baroque"), [.enter, .mid])
        XCTAssertEqual(StoryChapters.skipped(by: .open, chapterId: "baroque"), [])
        XCTAssertEqual(StoryChapters.skipped(by: .open, chapterId: StoryChapters.goldenHall), [.enter, .mid, .boss, .defeat])
    }

    func testDialogBeatCarriesCardSkipsAndLevel() {
        let enter = Story.chapterBeat("renaissance", .enter, level: 22)
        XCTAssertEqual(enter?.id, "ch.renaissance.enter")
        XCTAssertEqual(enter?.card, StoryCard(chapter: 2, roomId: "renaissance", villain: StoryChapters.mold))
        XCTAssertEqual(enter?.level, 22)
        XCTAssertEqual(enter?.skips, [])
        let boss = Story.chapterBeat("renaissance", .boss, level: 45)
        XCTAssertNil(boss?.card, "only the hall entry opens with the chapter card")
        XCTAssertEqual(boss?.skips, ["ch.renaissance.enter", "ch.renaissance.mid"])
        XCTAssertNil(Story.chapterBeat("nowhere", .enter))
        let minor = Story.beat(for: .minorBoss(level: 30, villain: StoryChapters.mold, index: 4), level: 30)
        XCTAssertEqual(minor?.id, "boss_30")
        XCTAssertEqual(minor?.lines.map(\.key), ["story.villain_mold.taunt.2", "story.curator.boss.2"])
    }

    // MARK: Levels

    func testBeatLevelsOfEveryHall() throws {
        let cfg = bosses
        for h in try makePlan().halls {
            let ch = try XCTUnwrap(h.chapter, h.id)
            XCTAssertEqual(ch.villain, h.villain)
            XCTAssertTrue(h.levels.contains(h.start) && h.levels.contains(h.finale), h.id)
            let mid = try XCTUnwrap(h.mid, "\(h.id) has no room for the mid beat")
            XCTAssertTrue(h.start < mid && mid < h.finale, "\(h.id): \(h.start) < \(mid) < \(h.finale)")
            XCTAssertFalse(cfg.contains(mid), "\(h.id): the mid beat is on a boss level")
            XCTAssertFalse(cfg.contains(mid - 1), "\(h.id): the mid beat is right after a boss")
            if let last = h.bosses.last {
                XCTAssertEqual(h.finale, last, "\(h.id): the last stand is the hall's last boss")
            }
            XCTAssertFalse(h.minorBosses.contains(h.finale))
        }
    }

    func testNewPlayerGetsEveryChapterOnceAndInOrder() throws {
        let plan = try makePlan()
        var p = StoryProgress(seen: [], baseline: 6, frontier: 6, beatLevel: 0)
        let last = try XCTUnwrap(plan.halls.last?.levels.upperBound)
        let log = walk(plan, from: 6, to: last, progress: &p)
        XCTAssertEqual(Set(log.map { $0.id }).count, log.count, "a beat was shown twice")
        XCTAssertEqual(log.first?.level, 6)
        XCTAssertEqual(log.first?.id, StoryChapters.introId)
        for h in plan.halls {
            let levels = [StoryBeatKind.enter, .mid, .boss, .defeat].map { kind in
                log.first { $0.id == StoryChapters.beatId(h.id, kind) }?.level
            }
            XCTAssertFalse(levels.contains(nil), "\(h.id): a beat is missing (\(levels))")
            let l = levels.compactMap { $0 }
            guard l.count == 4 else { continue }
            XCTAssertTrue(l[0] < l[1] && l[1] < l[2] && l[2] <= l[3], "\(h.id): order \(l)")
            XCTAssertTrue(h.levels.contains(l[0]) && l[2] == h.finale, "\(h.id): \(l)")
        }
        // Short and rare: about one dialog per seven levels.
        XCTAssertLessThanOrEqual(log.count, last / 6)
        // Walking the same levels again (replays) shows nothing.
        p.beatLevel = 0
        for n in 6...last {
            XCTAssertNil(plan.pick(beforeLevel: n, progress: p), "level \(n) replayed")
        }
    }

    func testEntryWaitsForALevelWithoutAnotherScene() throws {
        let plan = try makePlan()
        var p = StoryProgress(seen: [StoryChapters.introId, "ch.lobby.mid", "ch.lobby.boss", "ch.lobby.defeat"],
                              baseline: 6, frontier: 21, beatLevel: 0)
        XCTAssertNil(plan.pick(beforeLevel: 21, progress: p, busy: { $0 == 21 }))
        p.frontier = 22
        XCTAssertEqual(plan.pick(beforeLevel: 22, progress: p, busy: { $0 == 21 }), .chapter("renaissance", .enter))
        // Without the after-win dialog the lobby's white flag opens the next level instead.
        p.seen.remove("ch.lobby.defeat")
        p.frontier = 21
        XCTAssertEqual(plan.pick(beforeLevel: 21, progress: p, busy: { $0 == 21 }), .chapter(StoryChapters.lobby, .defeat))
    }

    func testABeatIsNeverShownTwiceAndOnlyOnePerLevel() throws {
        let plan = try makePlan()
        var p = StoryProgress(seen: [StoryChapters.introId], baseline: 6, frontier: 45, beatLevel: 0)
        p.seen.formUnion(["ch.lobby.mid", "ch.lobby.boss", "ch.lobby.defeat", "ch.renaissance.enter", "ch.renaissance.mid"])
        XCTAssertEqual(plan.pick(beforeLevel: 45, progress: p), .chapter("renaissance", .boss))
        p.seen.insert("ch.renaissance.boss")
        XCTAssertNil(plan.pick(beforeLevel: 45, progress: p), "seen beat")
        // One beat per level start, even when another one is due.
        p.seen.remove("ch.renaissance.boss")
        p.beatLevel = 45
        XCTAssertNil(plan.pick(beforeLevel: 45, progress: p))
        // Never on a replay of a level already won.
        p.beatLevel = 0
        p.frontier = 60
        XCTAssertNil(plan.pick(beforeLevel: 45, progress: p))
        // The boss beat drops the chapter's earlier beats for a player who skipped them.
        let beat = Story.chapterBeat("renaissance", .boss)
        XCTAssertEqual(Set(beat?.skips ?? []), ["ch.renaissance.enter", "ch.renaissance.mid"])
    }

    // MARK: Catch-up

    func testVeteranJoinsTheStoryInTheCurrentHallOnly() throws {
        let plan = try makePlan()
        // A 1.1.0 player on level 300 (Russian Classics, 296-330): saw the old intro and the old boss taunts.
        var p = StoryProgress(seen: [StoryChapters.introId, "boss_30", "defeat_30", "boss_275"], baseline: 300,
                              frontier: 300, beatLevel: 0)
        XCTAssertEqual(plan.pick(beforeLevel: 300, progress: p), .chapter("russian_classics", .enter))
        let log = walk(plan, from: 300, to: 330, progress: &p)
        XCTAssertEqual(log.map { $0.id }, ["ch.russian_classics.enter", "ch.russian_classics.mid", "ch.russian_classics.boss",
                                       "ch.russian_classics.defeat"])
        // Nothing of the fifty beats behind the player: not on replays, not later.
        p.beatLevel = 0
        for n in 6..<300 {
            XCTAssertNil(plan.pick(beforeLevel: n, progress: p), "level \(n) is behind the baseline")
        }
        let earlier = plan.halls.filter { $0.levels.upperBound < 296 }
        XCTAssertFalse(earlier.isEmpty)
        for h in earlier {
            for kind in [StoryBeatKind.enter, .mid, .boss, .defeat] {
                // The lobby's `enter` beat is the old intro, which this player saw in 1.1.0.
                if h.id == StoryChapters.lobby && kind == .enter { continue }
                XCTAssertFalse(p.seen.contains(StoryChapters.beatId(h.id, kind)), h.id)
            }
        }
    }

    func testVeteranLateInAHallSkipsWhatIsBehind() throws {
        let plan = try makePlan()
        // Level 320: past the hall's mid beat (310), before its last boss (325).
        var late = StoryProgress(seen: [StoryChapters.introId], baseline: 320, frontier: 320, beatLevel: 0)
        let log = walk(plan, from: 320, to: 330, progress: &late)
        XCTAssertEqual(log.map { $0.id }, ["ch.russian_classics.enter", "ch.russian_classics.boss", "ch.russian_classics.defeat"])
        // Level 327: the hall's last boss is already won - nothing here, the story starts with the next hall.
        var past = StoryProgress(seen: [StoryChapters.introId], baseline: 327, frontier: 327, beatLevel: 0)
        let log2 = walk(plan, from: 327, to: 331, progress: &past)
        XCTAssertEqual(log2.map { $0.id }, ["ch.islamic_art.enter"])
        XCTAssertEqual(log2.first?.level, 331)
    }

    func testWingsKeepTheGenericLines() throws {
        let plan = try makePlan(extra: [(id: "wing1_a", contentId: "renaissance", levels: 576...600)])
        var p = StoryProgress(seen: [], baseline: 576, frontier: 576, beatLevel: 0)
        let log = walk(plan, from: 576, to: 600, progress: &p)
        XCTAssertEqual(log.map { $0.id }, ["boss_580", "defeat_580", "curator_590", "boss_600"])
        XCTAssertEqual(plan.pick(beforeLevel: 580, progress: StoryProgress(seen: [], baseline: 576, frontier: 580, beatLevel: 0)),
                       .minorBoss(level: 580, villain: StoryChapters.mold, index: plan.minorIndex(level: 580, villain: StoryChapters.mold)))
    }

    // MARK: Golden Hall

    func testGoldenHallShowsOnlyTheLatestStage() {
        let g = StoryChapters.goldenHall
        func id(_ k: StoryBeatKind) -> String { StoryChapters.beatId(g, k) }
        XCTAssertEqual(StoryChapters.goldenKind(done: 0, total: 6, seen: []), .enter)
        XCTAssertNil(StoryChapters.goldenKind(done: 0, total: 6, seen: [id(.enter)]))
        XCTAssertNil(StoryChapters.goldenKind(done: 2, total: 6, seen: [id(.enter)]))
        XCTAssertEqual(StoryChapters.goldenKind(done: 3, total: 6, seen: [id(.enter)]), .mid)
        XCTAssertEqual(StoryChapters.goldenKind(done: 5, total: 6, seen: [id(.enter), id(.mid)]), .boss)
        XCTAssertEqual(StoryChapters.goldenKind(done: 6, total: 6, seen: [id(.enter), id(.mid), id(.boss)]), .defeat)
        XCTAssertEqual(StoryChapters.goldenKind(done: 6, total: 6, seen: [id(.defeat)]), .open)
        XCTAssertNil(StoryChapters.goldenKind(done: 6, total: 6, seen: [id(.defeat), id(.open)]))
        // A player who finished the hall before the update gets the finale, not five dialogs.
        XCTAssertEqual(StoryChapters.goldenKind(done: 6, total: 6, seen: []), .defeat)
        XCTAssertNil(StoryChapters.goldenKind(done: 0, total: 0, seen: []))
        // The finale is the Golden Hall's five-line epilogue.
        let finale = Story.chapterBeat(g, .open)
        XCTAssertEqual(finale?.lines.count, 5)
        XCTAssertEqual(finale?.lines.last?.speaker, StoryChapters.curator)
        XCTAssertEqual(Set(finale?.skips ?? []), [id(.enter), id(.mid), id(.boss), id(.defeat)])
    }

    // MARK: Save and Remote Config

    func testOldSavesDecodeWithStoryDefaults() throws {
        let old = try JSONDecoder().decode(FunState.self, from: Data(#"{"storySeen":["intro","boss_30"]}"#.utf8))
        XCTAssertEqual(old.storySeen, ["intro", "boss_30"])
        XCTAssertEqual(old.storyBaseline, 0)
        XCTAssertEqual(old.storyBeatLevel, 0)
        var s = FunState()
        s.storyBaseline = 300
        s.storyBeatLevel = 310
        let back = try JSONDecoder().decode(FunState.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back.storyBaseline, 300)
        XCTAssertEqual(back.storyBeatLevel, 310)
    }

    func testSwitchesAreOnByDefault() {
        let rc = RemoteConfigService(useFirebase: false)
        XCTAssertTrue(rc.bool(.storyChapters))
        XCTAssertTrue(rc.bool(.bossPresence))
        XCTAssertTrue(rc.bool(.storyEnabled))
    }

    func testStoryPopupComesBeforeOffersOfTheSameWin() {
        let q = PopupQueue()
        q.enqueue(PopupRequest(id: "pack", kind: .pack))
        q.enqueue(PopupRequest(id: "story_ch.baroque.defeat", kind: .story, payload: "ch.baroque.defeat"))
        XCTAssertEqual(q.nextAfterWin()?.kind, .story)
    }
}
