//
//  ScreenshotTests.swift
//  Renders the main screens in all 20 languages with ImageRenderer (CI mode `screens`) so text that
//  truncates ("...") or wraps can be spotted on contact sheets. Writes JPEGs to $SCREENSHOT_DIR
//  (set via TEST_RUNNER_SCREENSHOT_DIR); skipped when the variable is absent.
//  Also fails (after all captures are written, list in _too_wide.txt) when a screen or popup asks for more
//  width than the window, naming the screen and language, and (list in _missing.txt) when a screen that needs a
//  fixture (game, fail, win, the round-14 screens) could not be built or drawn. Reports of a non-phone size end
//  in __<size>, like the captures. A capture step that never returns is ended by `StallWatchdog`
//  (_stalled.txt: the screen, the step and the main thread's stack) instead of holding the CI job for hours.
//

import XCTest
import SwiftUI
import Darwin
@testable import BugRestorers

// MARK: - Stall watchdog

/// Frames of the main thread for the SIGUSR1 handler (allocated up front: a signal handler must not allocate).
private let stallFrames = UnsafeMutablePointer<UnsafeMutableRawPointer?>.allocate(capacity: 128)
/// File the handler writes the stack to (opened by the watchdog thread before it sends the signal).
private var stallFD: Int32 = -1

/// Round 14: the phone-size win capture never returned, so three review rounds had no `win__ru.jpg` and every
/// CI run with the phone size sat until it was cancelled ("the phone pass takes 2+ hours"). The watchdog thread
/// notices a capture step longer than `limit`, writes which screen and step it was plus a few stacks of the
/// main thread, and ends the test process: the job fails in minutes, the captures written so far are still
/// pushed. (That capture was the win screen's fit rules laying it out without end: `WinFit`, WinFitTests.)
private final class StallWatchdog: @unchecked Sendable {
    private let lock = NSLock()
    private var label = "start"
    private var since = Date()
    private var active = false
    private let mainThread: pthread_t

    /// Call on the main thread.
    init() {
        mainThread = pthread_self()
        _ = stallFrames
        signal(SIGUSR1) { _ in
            let n = backtrace(stallFrames, 128)
            // Without the XCTest runner frames at the bottom: several samples stay readable.
            backtrace_symbols_fd(stallFrames, min(n, 40), stallFD)
        }
    }

    func start(reportPath: String, limit: TimeInterval) {
        lock.lock()
        let wasActive = active
        active = true
        since = Date()
        lock.unlock()
        guard !wasActive else { return }
        let thread = Thread { [self] in
            while true {
                Thread.sleep(forTimeInterval: 2)
                lock.lock()
                let on = active, what = label, waited = Date().timeIntervalSince(since)
                lock.unlock()
                guard on else { return }
                guard waited > limit else { continue }
                let head = "STALLED after \(Int(waited)) s: \(what)\nMain thread:\n"
                print("ScreenshotTests: " + head)
                let fd = open(reportPath, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
                if fd >= 0 {
                    _ = head.withCString { write(fd, $0, strlen($0)) }
                    stallFD = fd
                    // Several samples: one stack does not tell a loop from one slow call.
                    for sample in 1...3 {
                        let mark = "--- sample \(sample)\n"
                        _ = mark.withCString { write(fd, $0, strlen($0)) }
                        pthread_kill(mainThread, SIGUSR1)
                        Thread.sleep(forTimeInterval: 0.7)
                    }
                    close(fd)
                }
                fflush(stdout)
                _exit(1)
            }
        }
        thread.name = "screenshot-stall-watchdog"
        thread.start()
    }

    /// The step the main thread is entering now.
    func beat(_ what: String) {
        lock.lock()
        label = what
        since = Date()
        lock.unlock()
    }

    func stop() {
        lock.lock()
        active = false
        lock.unlock()
    }
}

@MainActor
final class ScreenshotTests: XCTestCase {

    /// Current capture device (points). Default iPhone 15/16/17; SCREENSHOT_SIZES adds SE / Pro Max / iPad passes.
    private static var size = CGSize(width: 393, height: 852)
    private static var insets: (top: CGFloat, bottom: CGFloat) = (59, 34)
    private static let devices: [String: (CGSize, CGFloat, CGFloat)] = [
        "phone": (CGSize(width: 393, height: 852), 59, 34),
        "se": (CGSize(width: 375, height: 667), 20, 0),
        "promax": (CGSize(width: 440, height: 956), 62, 34),
        "ipad": (CGSize(width: 820, height: 1180), 24, 20),
        // App Store 6.9" set: Pro Max points at 3x = 1320x2868 px (the size ASC accepts).
        "store": (CGSize(width: 440, height: 956), 62, 34),
    ]
    private static var device = "phone"

    /// Built once (before the language loop) so every language shows the same game / fail / win state:
    /// a fresh `completeLevel` per language could give other coins, and the save is restored after each.
    private var gameFixture: GameController?
    private var winFixture: GameController?

    // Round 14 (meeting item 23): states of the 1.1 content no reviewer had seen. All are found through the
    // models (boss config, level store, skin catalog, story), never by a hard-coded level or item id.
    /// Fresh attempt of the current level (no move played): the level start.
    private var startFixture: GameController?
    /// First boss level from the current one, two hint moves in.
    private var bossFixture: GameController?
    /// First level from 501 that mixes two of the late mechanics (locks, resin, arrows, mold, bridges, tunnels).
    private var pairFixture: GameController?
    /// A level whose squad has the species of `legendSkinId`, that bug selected.
    private var legendFixture: GameController?
    /// A near miss ("Almost! N cells left"): hint moves played until few cells are left, the level not won.
    private var tauntFixture: GameController?
    /// A legendary skin with painted art (first in catalog order).
    private var legendSkinId: String?
    /// Story beats by capture name (story_intro / story_boss / story_defeat).
    private var storyBeats: [(String, StoryBeat)] = []
    /// First mechanic the curator introduces from the current level on, and its level.
    private var mechanicFixture: (mechanic: String, level: Int)?
    /// One opened pack: a new rare card, a duplicate, ... (built once, the same cards for every language).
    private var packFixture: PackOpenResult?
    /// Fixture-backed captures that could not be built ("name: why"); the test fails with this list at the end.
    private var fixtureProblems: [String: String] = [:]

    /// One capture. `prepare` runs right before it for a state of its own (another level, an owned skin, a seen
    /// story beat); the save and the home tab are put back after such a capture, so the other screens keep the
    /// shared mid-game player.
    private struct Shot {
        let name: String
        let view: AnyView
        var prepare: (() -> Void)? = nil
        var settle: TimeInterval? = nil
    }

    /// Captures that exist only when their fixture was built: a run that asks for one and cannot draw it fails.
    private static let fixtureShots = ["game", "fail", "win", "game_start", "showcase", "showcase_item", "golden_hall",
                                       "skin_reveal", "game_legend", "story_intro", "story_boss", "story_defeat",
                                       "game_boss", "level_start_boss", "mechanic_intro", "game_pair", "level_start_pair",
                                       "pack_open_card", "pack_open_dup", "pack_open_summary", "fail_taunt"]

    private func screens() -> [Shot] {
        seedMergeFixture()
        var list: [(String, AnyView)] = [
            ("home", AnyView(HomeView())),
            ("settings", AnyView(SettingsView(onClose: {}))),
            ("shop", AnyView(ShopView(source: "test", onClose: {}))),
            ("vip", AnyView(VIPView(placement: "test", onClose: {}).museumBackground())),
            ("profile", AnyView(ProfileView(onClose: {}))),
            onHome("daily_reward", DailyRewardView(onClose: {})),
            onHome("wheel", LuckyWheelView(onClose: {})),
            ("achievements", AnyView(AchievementsView(onClose: {}))),
            onHome("daily_tasks", DailyTasksView(onClose: {})),
            onHome("ad_ladder", AdLadderView(onClose: {})),
            onHome("support", SupportView(onClose: {})),
            // Same level as the home "Play · N" button behind it (was a hard-coded 12 under "Play 40").
            onHome("level_start", LevelStartPopup(request: .campaign(CampaignCursor.current), onClose: {})),
            ("museum", AnyView(MuseumView())),
            ("album", AnyView(AlbumView(onClose: {}))),
            ("event_dig", AnyView(DigEventView(event: Self.live(.dig, Self.digFixture), onClose: {}))),
            ("event_board", AnyView(BoardEventView(event: Self.live(.board, Self.boardFixture), onClose: {}))),
            ("event_merge", AnyView(MergeEventView(event: Self.live(.merge, Self.mergeFixture), onClose: {}))),
            ("fame", AnyView(FameView())),
            // Audit 4.26: screens CI never captured (where "cheap" screens hide).
            ("events", AnyView(EventsView())),
            ("race", AnyView(RaceView(event: Self.live(.race, Self.raceFixture), onClose: {}))),
            ("pass", AnyView(PassView(event: Self.live(.pass, Self.passFixture), onClose: {}))),
            onHome("monthly_pass", MonthlyPassView(onClose: {})),
            onHome("out_of_lives", LivesEmptyView(retry: nil, onClose: {})),
            ("onboarding_museum", AnyView(BeatSceneView(beat: .museumIntro, onClose: {}).museumBackground())),
            ("onboarding_att", AnyView(BeatSceneView(beat: .att, onClose: {}).museumBackground())),
            // Igor's device: greenhouse slid off to the right (scaledToFill bg widened the layout).
            ("greenhouse", AnyView(GreenhouseView())),
            ("rating", AnyView(RatingView()))
        ]
        if let id = PaintingStore.shared.paintings.first?.id {
            list.append(("painting_complete", AnyView(PaintingCompleteView(paintingId: id, onClose: {}))))
        }
        // One rare pack waiting, so the pack screen shows a pack to open (re-seeded for every language).
        SaveStore.shared.update { s in
            if (s.pendingPacks[PackType.rare.rawValue] ?? 0) < 1 { s.pendingPacks[PackType.rare.rawValue] = 1 }
        }
        list.append(("pack_open", AnyView(PackOpenView(onClose: {}))))
        let offers = StoreService.shared.offers
        if let offer = offers.first(where: { $0.product == ProductID.starterPack.rawValue }) ?? offers.first {
            list.append(onHome("offer", OfferPopup(offer: offer, onClose: {})))
        }
        if let c = gameFixture {
            list.append(("game", AnyView(GameScreen(controller: c, session: c.session, bridge: c.bridge))))
            // In the app the fail popup sits over the game board (GameView zIndex 21), not on black.
            list.append(("fail", AnyView(ZStack {
                GameScreen(controller: c, session: c.session, bridge: c.bridge)
                FailView(controller: c, session: c.session, bridge: c.bridge)
            })))
        }
        if let c = winFixture {
            list.append(("win", AnyView(WinView(controller: c, session: c.session, bridge: c.bridge))))
        }
        return list.map { Shot(name: $0.0, view: $0.1) } + round14Screens()
    }

    private func gameScreen(_ c: GameController) -> AnyView {
        AnyView(GameScreen(controller: c, session: c.session, bridge: c.bridge))
    }

    /// The screens of meeting item 23 (see the fixture properties above).
    private func round14Screens() -> [Shot] {
        var out: [Shot] = []
        let base = SaveStore.shared.state

        // Level start: the board before the first move.
        if let c = startFixture { out.append(Shot(name: "game_start", view: gameScreen(c))) }

        // Skin showcase: Collections > Outfits as the player opens it ("Legend of the week" first), and one item.
        if FeatureGate.shared.isRevealed(CollectionsSegment.outfits.feature) {
            out.append(Shot(name: "showcase", view: AnyView(HomeView()), prepare: {
                AppRouter.shared.homeTab = .collections
                AppRouter.shared.collectionsSegment = .outfits
            }))
        } else {
            fixtureProblems["showcase"] = "outfits are not revealed at level \(base.maxLevel)"
        }
        if let item = Showcase.shared.hero ?? Showcase.shared.items(kind: .skin).first(where: { !$0.isOwned }) {
            out.append(Shot(name: "showcase_item", view: AnyView(ShowcaseItemView(itemId: item.id, onClose: {}))))
        } else {
            fixtureProblems["showcase_item"] = "the showcase has no skin on sale"
        }

        // Golden Hall: opened by its gold frames, two decor tasks done, a legendary on the pedestal.
        out.append(Shot(name: "golden_hall", view: AnyView(GoldenHallView(onClose: {})), prepare: { [weak self] in
            self?.prepareGoldenHall()
        }))

        // Legendary outfit: the reveal (final frame) and the outfit worn in a level.
        if let id = legendSkinId {
            let own: () -> Void = {
                SaveStore.shared.update { s in if !s.ownedSkins.contains(id) { s.ownedSkins.append(id) } }
            }
            out.append(Shot(name: "skin_reveal", view: AnyView(SkinRevealView(itemId: id, onClose: {})), prepare: own, settle: 2.0))
            if let c = legendFixture {
                out.append(Shot(name: "game_legend", view: gameScreen(c), prepare: {
                    own()
                    Album.shared.equipSkin(id)
                }))
            }
        }

        // Story: the curator's intro, a villain before a boss, the beaten villain after it (over the home screen).
        for (name, beat) in storyBeats {
            let shot = onHome(name, StoryDialogView(beat: beat, onDone: {}))
            out.append(Shot(name: shot.0, view: shot.1))
        }

        // Boss level: its start popup and the board.
        if let c = bossFixture {
            let n = c.launch.level.id
            let shot = onHome("level_start_boss", LevelStartPopup(request: .campaign(n), onClose: {}))
            out.append(Shot(name: shot.0, view: shot.1, prepare: { [weak self] in self?.prepareProgress(upTo: n) }))
            out.append(Shot(name: "game_boss", view: gameScreen(c)))
        }

        // "The curator shows how it works": the next new mechanic.
        if let m = mechanicFixture {
            let shot = onHome("mechanic_intro", MechanicIntroView(mechanic: m.mechanic, onDone: {}))
            out.append(Shot(name: shot.0, view: shot.1, prepare: { [weak self] in self?.prepareProgress(upTo: m.level) }))
        }

        // Late game: a level from 501 with two mechanics at once.
        if let c = pairFixture {
            let n = c.launch.level.id
            let shot = onHome("level_start_pair", LevelStartPopup(request: .campaign(n), onClose: {}))
            out.append(Shot(name: shot.0, view: shot.1, prepare: { [weak self] in self?.prepareProgress(upTo: n) }))
            out.append(Shot(name: "game_pair", view: gameScreen(c)))
        }

        // Pack reveal step by step: a new card, a duplicate, the summary.
        if let r = packFixture {
            let dup = r.cards.firstIndex { !$0.isNew } ?? min(1, r.cards.count - 1)
            let fresh = r.cards.firstIndex { $0.isNew } ?? 0
            out.append(Shot(name: "pack_open_card", view: AnyView(PackOpenView(onClose: {}, preview: PackOpenPreview(result: r, index: fresh)))))
            out.append(Shot(name: "pack_open_dup", view: AnyView(PackOpenView(onClose: {}, preview: PackOpenPreview(result: r, index: dup)))))
            out.append(Shot(name: "pack_open_summary", view: AnyView(PackOpenView(onClose: {}, preview: PackOpenPreview(result: r, index: r.cards.count)))))
        }

        // Near-miss fail: the rescue screen with the villain's taunt (the story intro already seen).
        if let c = tauntFixture {
            out.append(Shot(name: "fail_taunt", view: AnyView(ZStack {
                GameScreen(controller: c, session: c.session, bridge: c.bridge)
                FailView(controller: c, session: c.session, bridge: c.bridge)
            }), prepare: {
                SaveStore.shared.update { s in if !s.fun.storySeen.contains("intro") { s.fun.storySeen.append("intro") } }
            }))
        }
        return out
    }

    /// Popup-type overlays: in the app they are stacked above Home (RootView `OverlayHost`) and draw their
    /// own `Theme.dim` scrim (`Popup`), so the capture shows the dimmed home screen behind them, not black.
    /// The popup alone is kept as the width probe of that capture (`popupProbes`).
    private func onHome<V: View>(_ name: String, _ popup: V) -> (String, AnyView) {
        popupProbes[name] = AnyView(popup)
        return (name, AnyView(ZStack {
            HomeView()
                .allowsHitTesting(false)
            popup
        }))
    }

    /// Popup views by capture name: their own width is checked, not the home screen behind them.
    private var popupProbes: [String: AnyView] = [:]

    /// Width the content asks for when offered the window (393 x 852). A row or grid whose fixed-size
    /// children do not fit reports more than the window, which in the capture shows up as a popup cut at
    /// both screen edges (the round-9 daily reward). The capture itself is framed to the window, so the
    /// overflow is measured on a separate, unframed hosting controller.
    private func contentWidth<V: View>(_ view: V) -> CGFloat {
        let host = UIHostingController(rootView: view)
        if #available(iOS 16.4, *) { host.safeAreaRegions = [] }
        return host.sizeThatFits(in: Self.size).width
    }

    /// Dig / board / merge events running now (same ids every run, so the saved field / board state is shared
    /// by all languages). Neutral year-round editions (EventCalendarFix.swift: no Valentine / spring outside
    /// Jan..Mar) with staggered end times, like the calendar: 9-day events ending at different hours.
    private static let digFixture = LiveEventDef(id: "shot_dig", type: LiveEventType.dig.rawValue,
                                                 start: Date().addingTimeInterval(-6 * 86_400), end: Date().addingTimeInterval(2 * 86_400 + 6 * 3_600),
                                                 params: ["floors": .number(5)])
    private static let boardFixture = LiveEventDef(id: "shot_board", type: LiveEventType.board.rawValue,
                                                   start: Date().addingTimeInterval(-3 * 86_400), end: Date().addingTimeInterval(5 * 86_400 + 14 * 3_600),
                                                   params: ["laps": .number(10)])
    private static let mergeFixture = LiveEventDef(id: "shot_merge", type: LiveEventType.merge.rawValue,
                                                   start: Date().addingTimeInterval(-1 * 86_400), end: Date().addingTimeInterval(8 * 86_400 + 3 * 3_600),
                                                   params: ["gears_per_win": .number(5)])

    /// The running calendar event of `type` when there is one, else the fixture. Round-12 review: the home medallion
    /// and the Events card showed the live board event (3d 14h) while this screen showed the fixture (5d 14h).
    @MainActor private static func live(_ type: LiveEventType, _ fixture: LiveEventDef) -> LiveEventDef {
        LiveEvents.shared.activeEvents(of: type).first ?? fixture
    }

    private static let raceFixture = LiveEventDef(id: "shot_race", type: LiveEventType.race.rawValue,
                                                  start: Date().addingTimeInterval(-3_600), end: Date().addingTimeInterval(20 * 3_600),
                                                  params: [:])
    private static let passFixture = LiveEventDef(id: "shot_pass", type: LiveEventType.pass.rawValue,
                                                  start: Date().addingTimeInterval(-2 * 86_400), end: Date().addingTimeInterval(12 * 86_400),
                                                  params: [:])

    /// A few workshop items (one merged) so the merge board is not empty; same state for every language.
    private func seedMergeFixture() {
        let ev = LiveEvents.shared
        let e = Self.live(.merge, Self.mergeFixture)
        guard ev.progress(for: e).merge == nil else { return }
        ev.startTokenEvent(e)
        // The fresh workbench already holds the 9 starter items; two taps + one merge on top of them.
        for c in [MergeChain.paint, .paint, .glass] { _ = ev.mergeSpawn(e, chain: c) }
        ev.mergeMove(e, from: 0, to: 1)
    }

    /// Game / fail: level 12 with a few hint moves played, so "Cleared N%" and the mini board agree.
    /// Win: a real first win (3 stars) of a level whose painting is bright (the win screen shows the restored
    /// painting; a dark forest fragment read as "dirty"); the save is put back afterwards.
    private func buildGameFixtures() {
        let before = SaveStore.shared.state
        if let launch = GameLauncher.launch(.campaign(12)) {
            let c = GameController(launch: launch)
            for _ in 0..<3 {
                guard let h = c.session.hint() else { break }
                c.session.select(h.species)
                guard c.session.play(at: h.pos) != nil else { break }
                c.session.finishMove()
                if c.session.phase != .playing { break }
            }
            gameFixture = c
        }
        SaveStore.shared.update { $0 = before }

        // First level from the current one whose fragment is bright enough, else the brightest one seen.
        var chosen: Int?
        var best: (lv: Int, lum: Double)?
        for lv in before.maxLevel..<(before.maxLevel + 40) {
            SaveStore.shared.update { $0 = before; $0.maxLevel = lv }
            guard let launch = GameLauncher.launch(.campaign(lv)) else { continue }
            let c = GameController(launch: launch)
            let lum = Self.luminance(c.art)
            if lum >= 0.45 { chosen = lv; break }
            if lum > (best?.lum ?? -1) { best = (lv, lum) }
        }
        if chosen == nil { chosen = best?.lv }
        SaveStore.shared.update { $0 = before; $0.maxLevel = chosen ?? before.maxLevel }
        if let launch = GameLauncher.launch(.campaign(chosen ?? before.maxLevel)) {
            let c = GameController(launch: launch)
            c.bridge.gameSession(c.session, didWin: 3)
            winFixture = c
        }
        if gameFixture == nil { fixtureProblems["game"] = "level 12 did not launch"; fixtureProblems["fail"] = "level 12 did not launch" }
        if winFixture == nil { fixtureProblems["win"] = "level \(chosen ?? before.maxLevel) did not launch" }
        buildRound14Fixtures(base: before)
        SaveStore.shared.update { $0 = before }
    }

    // MARK: Round-14 fixtures

    /// Plays up to `count` hint moves (the solver's next move), stopping when the level ends.
    private func playHints(_ c: GameController, _ count: Int) {
        for _ in 0..<count {
            guard c.session.phase == .playing, let h = c.session.hint() else { break }
            c.session.select(h.species)
            guard c.session.play(at: h.pos) != nil else { break }
            c.session.finishMove()
        }
    }

    /// A campaign attempt of `level` for a fixture, on the baseline save with `change` applied
    /// (the caller puts the save back afterwards).
    private func launchFixture(_ level: Int, base: PlayerState, moves: Int,
                               change: ((inout PlayerState) -> Void)? = nil) -> GameController? {
        SaveStore.shared.update { s in
            s = base
            s.maxLevel = max(s.maxLevel, level)
            change?(&s)
        }
        guard let launch = GameLauncher.launch(.campaign(level)) else { return nil }
        let c = GameController(launch: launch)
        playHints(c, moves)
        return c
    }

    /// Late-game mechanics present on a level (levels 201+; from 501 they come in pairs).
    private static func lateMechanics(_ lv: LevelDef) -> [String] {
        var out: [String] = []
        if !(lv.locks ?? []).isEmpty { out.append("lock") }
        if !(lv.resin ?? []).isEmpty { out.append("resin") }
        if !(lv.arrows ?? []).isEmpty { out.append("arrow") }
        if !(lv.mold ?? []).isEmpty { out.append("mold") }
        if !(lv.bridges ?? []).isEmpty { out.append("bridge") }
        if !(lv.tunnels ?? []).isEmpty { out.append("tunnel") }
        return out
    }

    private func buildRound14Fixtures(base: PlayerState) {
        let current = max(1, base.maxLevel)
        let last = max(current, LevelStore.shared.count)
        let bosses = Economy.shared.bossLevels
        func problem(_ names: [String], _ why: String) { for n in names { fixtureProblems[n] = why } }
        /// Levels around the current one, nearest first.
        let around: [Int] = [current] + (1...30).flatMap { [current - $0, current + $0] }.filter { $0 >= 1 && $0 <= last }

        Self.stage("fixtures: start, boss, pair")
        startFixture = launchFixture(current, base: base, moves: 0)
        if startFixture == nil { problem(["game_start"], "level \(current) did not launch") }

        if let n = (current...last).first(where: { bosses.contains($0) }) {
            bossFixture = launchFixture(n, base: base, moves: 2)
            if bossFixture == nil { problem(["game_boss", "level_start_boss"], "boss level \(n) did not launch") }
        } else {
            problem(["game_boss", "level_start_boss"], "no boss level from \(current) on")
        }

        let pairFrom = 501
        if last >= pairFrom,
           let n = (pairFrom...last).first(where: { Self.lateMechanics(LevelStore.shared.level($0)).count >= 2 }) {
            pairFixture = launchFixture(n, base: base, moves: 2)
            if pairFixture == nil { problem(["game_pair", "level_start_pair"], "level \(n) did not launch") }
        } else {
            problem(["game_pair", "level_start_pair"], "no level from \(pairFrom) with two mechanics")
        }

        // Legendary outfit: the first legendary with painted art, on a nearby level whose squad has its species.
        Self.stage("fixtures: legendary outfit")
        let legends = SkinCatalog.all.filter { $0.rarity == .legendary && !SkinCatalog.artPending($0) }
        legendSkinId = legends.first?.id
        if legends.isEmpty { problem(["skin_reveal", "game_legend"], "no legendary skin with painted art") }
        search: for skin in legends {
            for n in around where LevelStore.shared.level(n).squad.contains(where: { skin.speciesList.contains($0.rawValue) }) {
                let c = launchFixture(n, base: base, moves: 1) { s in
                    if !s.ownedSkins.contains(skin.id) { s.ownedSkins.append(skin.id) }
                    for sp in skin.speciesList { s.equippedSkins[sp] = skin.id }
                }
                guard let c else { continue }
                if let sp = Species(rawValue: skin.species) { c.session.select(sp) }
                legendFixture = c
                legendSkinId = skin.id
                break search
            }
        }
        if !legends.isEmpty && legendFixture == nil { problem(["game_legend"], "no level near \(current) with a legendary skin's species") }

        // Near miss: hint moves until "Almost!" (few cells left) while the level is still being played.
        Self.stage("fixtures: near miss")
        for n in around where !bosses.contains(n) {
            guard let c = launchFixture(n, base: base, moves: 0) else { continue }
            var steps = 0
            while c.session.phase == .playing, !c.session.rescueInfo.near, steps < 200 {
                let before = c.session.board.grimeLeft
                playHints(c, 1)
                steps += 1
                if c.session.board.grimeLeft == before { break }
            }
            if c.session.phase == .playing, c.session.rescueInfo.near, c.session.rescueInfo.cellsLeft > 0 {
                tauntFixture = c
                break
            }
        }
        if tauntFixture == nil { problem(["fail_taunt"], "no level near \(current) where the hint line passes through a near miss") }

        // Story beats, each from the save state the game would show it in.
        Self.stage("fixtures: story, mechanic, pack")
        storyBeats = []
        let storyLevel = max(Story.introLevel, current)
        SaveStore.shared.update { $0 = base; $0.fun.storySeen.removeAll() }
        // Round 14 chapters: the intro is the lobby's `enter` beat; a veteran save skips what is behind it, so
        // the beat is asked for by its chapter, not by the level.
        if let beat = Story.chapterBeat(StoryChapters.lobby, .enter, level: Story.introLevel) {
            storyBeats.append(("story_intro", beat))
        } else {
            problem(["story_intro"], "Story gave no intro beat before level \(storyLevel)")
        }
        SaveStore.shared.update { $0 = base; $0.fun.storySeen = ["intro"] }
        if let n = (storyLevel...last).first(where: { bosses.contains($0) }) {
            if let beat = Story.beat(beforeLevel: n) {
                storyBeats.append(("story_boss", beat))
            } else {
                problem(["story_boss"], "Story gave no beat before boss level \(n)")
            }
            let chapter = Story.plan().chapterFinishing(at: n)?.id ?? StoryChapters.lobby
            if let beat = Story.chapterBeat(chapter, .defeat, level: n) {
                storyBeats.append(("story_defeat", beat))
            } else {
                problem(["story_defeat"], "Story gave no defeat beat after boss level \(n)")
            }
        } else {
            problem(["story_boss", "story_defeat"], "no boss level from \(storyLevel) on")
        }

        // The next mechanic the curator introduces.
        mechanicFixture = nil
        for n in current...last {
            if let m = LevelStore.shared.level(n).newMechanic, MechanicIntro.mechanics.contains(m) {
                mechanicFixture = (m, n)
                break
            }
        }
        if mechanicFixture == nil { problem(["mechanic_intro"], "no new mechanic from level \(current) on") }

        // An opened pack: a new rare card first, then duplicates and new cards in turn (from the player's album).
        let cards = Album.shared.albumCards.filter { !$0.exclusive }
        let owned = cards.filter { (base.album.cards[$0.id] ?? 0) > 0 }
        var fresh = cards.filter { (base.album.cards[$0.id] ?? 0) == 0 }
        var picks: [(card: CardDef, isNew: Bool)] = []
        if let i = fresh.firstIndex(where: { $0.rarity == 4 }) ?? fresh.indices.max(by: { fresh[$0].rarity < fresh[$1].rarity }) {
            picks.append((fresh.remove(at: i), true))
        }
        var dupIt = owned.makeIterator()
        var newIt = fresh.makeIterator()
        let size = max(3, Album.shared.cardsPerPack(.rare))
        while picks.count < size {
            if picks.count % 2 == 1, let c = dupIt.next() {
                picks.append((c, false))
            } else if let c = newIt.next() {
                picks.append((c, true))
            } else if let c = dupIt.next() {
                picks.append((c, false))
            } else {
                break
            }
        }
        if picks.count >= 2 {
            let results = picks.enumerated().map { i, p in
                PackCardResult(id: "shot-\(i)-\(p.card.id)", card: p.card, isNew: p.isNew, starsGained: p.isNew ? 0 : p.card.rarity)
            }
            packFixture = PackOpenResult(packType: .rare, source: "test", cards: results, completedSets: [],
                                         albumCompleted: false, bonusReward: RewardBundle())
        } else {
            problem(["pack_open_card", "pack_open_dup", "pack_open_summary"], "the album has no cards")
        }
    }

    /// Levels 1..<n won (3 stars where not won yet, or everywhere with `allThree`) with their paintings, the
    /// campaign standing at level `n`: the home screen behind a popup of level `n` shows the same "Play · n".
    private func prepareProgress(upTo n: Int, allThree: Bool = false) {
        let paintingIds = PaintingStore.shared.paintings.map(\.id)
        let upper = min(n - 1, LevelStore.shared.count)
        let levels = upper >= 1 ? (1...upper).map { LevelStore.shared.level($0, paintingIds: paintingIds) } : []
        SaveStore.shared.update { s in
            var done = Set(s.completedPaintings)
            for lv in levels {
                if allThree || s.levelStars[lv.id] == nil { s.levelStars[lv.id] = 3 }
                var frags = Set(s.paintingFragments[lv.paintingId] ?? [])
                frags.insert(lv.fragment)
                s.paintingFragments[lv.paintingId] = frags.sorted()
                if frags.count >= 4 && !done.contains(lv.paintingId) {
                    done.insert(lv.paintingId)
                    s.completedPaintings.append(lv.paintingId)
                }
            }
            s.maxLevel = max(s.maxLevel, n)
            s.levelsCompletedTotal = max(s.levelsCompletedTotal, n - 1)
        }
    }

    /// The Golden Hall as a player gets it: enough gold frames to open it (three stars on every level of the
    /// first paintings), opened through the model, two decor tasks done, a legendary outfit on the pedestal.
    private func prepareGoldenHall() {
        let need = GoldenHall.shared.progress.need
        prepareProgress(upTo: (need + 2) * 4 + 1, allThree: true)
        GoldenHall.shared.checkOpen()
        let tasks = GoldenHall.shared.tasks.prefix(2).map(\.index)
        let legend = legendSkinId
        SaveStore.shared.update { s in
            s.goldenHall.opened = true
            for i in tasks { s.goldenHall.tasks[i] = 0 }
            if let legend, !s.ownedSkins.contains(legend) { s.ownedSkins.append(legend) }
        }
        if let legend { GoldenHall.shared.pedestalSkinId = legend }
    }

    /// Mean luminance (0...1) of the level's painting region; 0 when there is no art.
    private static func luminance(_ art: (image: CGImage, region: CGRect)?) -> Double {
        guard let art else { return 0 }
        let w = CGFloat(art.image.width), h = CGFloat(art.image.height)
        let r = CGRect(x: art.region.minX * w, y: art.region.minY * h,
                       width: art.region.width * w, height: art.region.height * h).integral
        guard let crop = art.image.cropping(to: r) else { return 0 }
        var px = [UInt8](repeating: 0, count: 4)
        let ok: Bool = px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(crop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        guard ok else { return 0 }
        return (0.2126 * Double(px[0]) + 0.7152 * Double(px[1]) + 0.0722 * Double(px[2])) / 255
    }

    /// Seconds to let a screen settle before the capture (the win timeline runs ~3.8 s).
    private static func settleTime(_ name: String) -> TimeInterval {
        name == "win" ? 5.0 : 1.5
    }

    /// Hosts the view in a real window so ScrollView/List/UIKit-backed views render (ImageRenderer can't).
    /// The hosting controller gets no device safe area (the test window is not the device screen and its
    /// insets pushed bottom bars out of the capture); an iPhone-like 59 / 34 pt inset is added in SwiftUI.
    /// One window for every capture: creating ~420 windows exhausted the simulator's render server and the
    /// last languages (uk, ar) came out pure black.
    private static var captureWindow: UIWindow?

    private func snapshot<V: View>(_ view: V, settle: TimeInterval) -> UIImage? {
        let frame = CGRect(origin: .zero, size: Self.size)
        let window: UIWindow
        if let w = Self.captureWindow {
            window = w
        } else if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
            Self.captureWindow = window
        } else {
            window = UIWindow(frame: frame)
            Self.captureWindow = window
        }
        window.frame = frame
        let root = view
            .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: Self.insets.top) }
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: Self.insets.bottom) }
            .frame(width: Self.size.width, height: Self.size.height)
            // Deterministic captures: state changes land without animation (no half-faded rows / titles).
            .transaction { t in
                t.animation = nil
                t.disablesAnimations = true
            }
        let host = UIHostingController(rootView: root)
        if #available(iOS 16.4, *) { host.safeAreaRegions = [] }
        host.view.frame = frame
        window.rootViewController = host
        window.isHidden = false
        Self.stage("first layout")
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        Self.stage("settle \(settle) s")
        RunLoop.main.run(until: Date().addingTimeInterval(settle))
        Self.stage("draw")
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = Self.device == "store" ? 3 : 1.5
        let renderer = UIGraphicsImageRenderer(size: Self.size, format: fmt)
        var img: UIImage?
        for attempt in 0..<3 {
            var drawn = false
            let shot = renderer.image { ctx in
                drawn = host.view.drawHierarchy(in: frame, afterScreenUpdates: true)
                if !drawn { host.view.layer.render(in: ctx.cgContext) }
            }
            img = shot
            if drawn && !Self.isBlank(shot) { break }
            print("snapshot: blank capture (attempt \(attempt + 1)), retrying")
            RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        }
        window.rootViewController = nil
        return img
    }

    /// True when a sparse grid of pixels is all (near) black: the render server gave up.
    private static func isBlank(_ image: UIImage) -> Bool {
        guard let cg = image.cgImage, let data = cg.dataProvider?.data, let ptr = CFDataGetBytePtr(data) else { return false }
        let bpr = cg.bytesPerRow, bpp = max(1, cg.bitsPerPixel / 8)
        let first: Bool = [.premultipliedFirst, .first, .noneSkipFirst].contains(cg.alphaInfo)
        let c0 = first ? 1 : 0
        for y in stride(from: 0, to: cg.height, by: max(1, cg.height / 24)) {
            for x in stride(from: 0, to: cg.width, by: max(1, cg.width / 12)) {
                let o = y * bpr + x * bpp + c0
                if Int(ptr[o]) + Int(ptr[o + 1]) + Int(ptr[o + 2]) > 30 { return false }
            }
        }
        return true
    }

    /// A believable mid-game player: levels 1-39 won (mostly 3 stars, a few 2), the paintings and gold frames
    /// those wins give, museum stars spent on most of the lobby, some cards, a login streak, a race won.
    /// Achievements are then evaluated from that save, so "First victory", "10 levels" etc. agree with it.
    private func applyMidGameFixture() {
        let won = 39
        let paintingIds = PaintingStore.shared.paintings.map(\.id)
        let levels = (1...won).map { LevelStore.shared.level($0, paintingIds: paintingIds) }
        let bosses = (1...won).filter { Economy.shared.isBossLevel($0) }
        let lobby = Museum.shared.roomDefs.first
        let cards = Album.shared.albumCards.prefix(34).map(\.id)
        SaveStore.shared.update { s in
            s.maxLevel = max(s.maxLevel, won + 1)
            // Mid-economy wallet for a level-40 player (~1.5K coins, ~120 gems), not a rich 12.3K / 678 one,
            // so the shop / continue / booster prices on the captures show the real pressure.
            s.coins = 1_520
            s.gems = 124
            for lv in levels {
                // 2 stars on a few levels (every 7th from 3, every 11th from 5), 3 stars elsewhere.
                let stars = (lv.id % 7 == 3 || lv.id % 11 == 5) ? 2 : 3
                s.levelStars[lv.id] = max(s.levelStars[lv.id] ?? 0, stars)
                var frags = Set(s.paintingFragments[lv.paintingId] ?? [])
                frags.insert(lv.fragment)
                s.paintingFragments[lv.paintingId] = frags.sorted()
                if frags.count >= 4 && !s.completedPaintings.contains(lv.paintingId) {
                    s.completedPaintings.append(lv.paintingId)
                }
            }
            s.levelsCompletedTotal = max(s.levelsCompletedTotal, won + 6)   // a few replays
            s.racesWon = max(s.racesWon, 2)
            s.daily.bestLoginStreak = max(s.daily.bestLoginStreak, 6)
            s.daily.loginStreak = max(s.daily.loginStreak, 4)
            // Daily reward cycle in step with the 4-day streak: days 1-3 claimed (last one yesterday), day 4 today.
            let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date().addingTimeInterval(-86_400)
            s.daily.lastRewardClaimDayKey = DayKey.key(for: yesterday)
            s.daily.rewardCycleDay = 3
            s.daily.rewardStreak = 3
            s.album.starChestsOpened = max(s.album.starChestsOpened, 1)
            for id in cards where (s.album.cards[id] ?? 0) == 0 { s.album.cards[id] = 1 }
            // Museum: stars from every won level (+1 per boss), most lobby tasks already paid for.
            let earned = s.levelStars.values.reduce(0, +) + bosses.count
            s.museum.introDone = true
            s.museum.bossBonusLevels = bosses
            s.museum.earnedTotal = max(s.museum.earnedTotal, earned)
            if let lobby {
                let done = max(0, min(lobby.taskCosts.count - 2, 7))
                var room = s.museum.rooms[lobby.id] ?? MuseumRoomState(id: lobby.id)
                room.tasksDone = max(room.tasksDone, done)
                for i in 0..<room.tasksDone where room.chosen[i] == nil {
                    room.chosen[i] = DecorVariant.free1.rawValue
                    room.owned.append("\(i):\(DecorVariant.free1.rawValue)")
                }
                s.museum.rooms[lobby.id] = room
                let spent = lobby.taskCosts.prefix(room.tasksDone).reduce(0, +)
                s.museum.stars = max(0, s.museum.earnedTotal - spent)
            }
            s.museum.cash = max(s.museum.cash, 12)
            // Some fame (level 6, half-way to 7, rewards claimed) so the hall title shows the fame badge
            // with a part-filled level ring and no extra "!" badge.
            s.fame.points = max(s.fame.points, MuseumFame.threshold(for: 6) + MuseumFame.cost(toLeave: 6) / 2)
            s.fame.claimedLevel = max(s.fame.claimedLevel, 6)
        }
        GameCenterService.shared.evaluateAchievements()
    }

    private static var watchdog: StallWatchdog?
    private static var captureLabel = ""
    /// Names the step the main thread enters now (for the stall report).
    private static func stage(_ step: String) { watchdog?.beat("\(captureLabel): \(step)") }

    func testRenderAllScreensInAllLanguages() throws {
        guard let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty else {
            throw XCTSkip("SCREENSHOT_DIR not set")
        }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        // SCREENSHOT_SIZES="phone,se,promax,ipad" adds device passes; files of extra devices end in __<device>.
        let sizeNames = (ProcessInfo.processInfo.environment["SCREENSHOT_SIZES"] ?? "phone")
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { Self.devices[$0] != nil }
        let passes = sizeNames.isEmpty ? ["phone"] : sizeNames
        // Reports (_too_wide, _missing, _stalled, _run) are named like the captures of the run's first size.
        let reportSuffix = passes[0] == "phone" ? "" : "__\(passes[0])"
        func reportURL(_ kind: String) -> URL { URL(fileURLWithPath: dir).appendingPathComponent("_\(kind)\(reportSuffix).txt") }
        for kind in ["too_wide", "missing", "stalled", "run"] { try? FileManager.default.removeItem(at: reportURL(kind)) }

        let watchdog = StallWatchdog()
        Self.watchdog = watchdog
        Self.captureLabel = "fixtures"
        watchdog.start(reportPath: reportURL("stalled").path, limit: 150)
        defer { watchdog.stop(); Self.watchdog = nil }

        // The host app's launch ends by applying the saved language (AppBootstrap): a short filtered run
        // (one language, a few screens) used to be overtaken by it and came out in the system language.
        Self.stage("app start")
        let launchDeadline = Date().addingTimeInterval(20)
        while !AppBootstrap.shared.isReady && Date() < launchDeadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
        Self.stage("mid-game save")
        applyMidGameFixture()
        // Snapshot mode: no fly-in of tabs / delayed intros, so the first language looks like the others.
        SnapshotMode.isActive = true
        defer { SnapshotMode.isActive = false }
        Self.stage("game fixtures")
        buildGameFixtures()
        let saved = CoreLocale.languageOverride
        defer { CoreLocale.languageOverride = saved }
        var written = 0
        var tooWide: [String] = []
        var notDrawn: [String] = []
        var runLog: [String] = []
        // SCREENSHOT_LANGS="ar,uk" limits a run to some languages (quick re-checks).
        let only = Set((ProcessInfo.processInfo.environment["SCREENSHOT_LANGS"] ?? "")
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
        // SCREENSHOT_NAMES="game,win" limits a run to some screens (store set).
        let names = Set((ProcessInfo.processInfo.environment["SCREENSHOT_NAMES"] ?? "")
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
        var known = Set<String>()
        defer { Self.size = CGSize(width: 393, height: 852); Self.insets = (59, 34); Self.device = "phone" }
        for device in passes {
        let spec = Self.devices[device]!
        Self.device = device
        Self.size = spec.0
        Self.insets = (spec.1, spec.2)
        let suffix = device == "phone" ? "" : "__\(device)"
        // Views that read the device screen (compact home, popup width limits) follow the simulator, not the
        // capture window: CI runs every size on a simulator of that size (tools/ci/pick_sim.py); say so when not.
        let screen = UIScreen.main.bounds.size
        let sameScreen = abs(screen.width - Self.size.width) < 1 && abs(screen.height - Self.size.height) < 1
        if !AppBootstrap.shared.isReady { runLog.append("the app launch did not finish in 20 s: the language may be reset mid-run") }
        runLog.append("\(device): capture \(Int(Self.size.width))x\(Int(Self.size.height)), simulator screen \(Int(screen.width))x\(Int(screen.height))"
                      + (sameScreen ? "" : " (DIFFERENT: UIScreen-dependent layout is not the device's)"))
        for lang in AppLanguage.allCases where lang != .system && (only.isEmpty || only.contains(lang.rawValue)) {
            CoreLocale.languageOverride = lang.rawValue
            Self.captureLabel = "screen list [\(lang.rawValue)\(suffix)]"
            Self.stage("build")
            let shots = screens()
            known.formUnion(shots.map(\.name))
            for shot in shots where names.isEmpty || names.contains(shot.name) { try autoreleasepool {
                let name = shot.name
                let started = Date()
                Self.captureLabel = "\(name) [\(lang.rawValue)\(suffix)]"
                Self.stage("prepare")
                CoreLocale.languageOverride = lang.rawValue
                // A capture with a state of its own: the shared save and the home tab come back right after it.
                let baseline = SaveStore.shared.state
                let tab = AppRouter.shared.homeTab
                let segment = AppRouter.shared.collectionsSegment
                shot.prepare?()
                defer {
                    if shot.prepare != nil {
                        SaveStore.shared.update { $0 = baseline }
                        AppRouter.shared.homeTab = tab
                        AppRouter.shared.collectionsSegment = segment
                    }
                }
                let view = shot.view
                let content = view
                    .environment(\.layoutDirection, lang.isRightToLeft ? .rightToLeft : .leftToRight)
                    .environment(\.locale, Locale(identifier: lang.rawValue))
                // Nothing may be wider than the window: measured on the popup alone for popups.
                let probe = (popupProbes[name] ?? view)
                    .environment(\.layoutDirection, lang.isRightToLeft ? .rightToLeft : .leftToRight)
                    .environment(\.locale, Locale(identifier: lang.rawValue))
                Self.stage("width probe (sizeThatFits)")
                let width = contentWidth(probe)
                if width > Self.size.width + 0.5 {
                    tooWide.append("\(name) [\(lang.rawValue)\(suffix)]: \(Int(width.rounded())) pt > \(Int(Self.size.width)) pt")
                }
                guard let img = snapshot(content, settle: shot.settle ?? Self.settleTime(name)),
                      let data = img.jpegData(compressionQuality: Self.device == "store" ? 0.92 : 0.72) else {
                    notDrawn.append("\(name) [\(lang.rawValue)\(suffix)]: the capture gave no image")
                    return
                }
                Self.stage("write")
                let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name)__\(lang.rawValue)\(suffix).jpg")
                try data.write(to: url)
                written += 1
                runLog.append(String(format: "%@ [%@%@] %.1f s", name, lang.rawValue, suffix, Date().timeIntervalSince(started)))
            } }
        }
        }
        Self.captureLabel = "reports"
        Self.stage("write")
        try? runLog.joined(separator: "\n").write(to: reportURL("run"), atomically: true, encoding: .utf8)
        XCTAssertGreaterThan(written, 0)
        // Reported after every capture is written, so one overflow does not cost the other screenshots.
        if !tooWide.isEmpty {
            let report = tooWide.joined(separator: "\n")
            try? report.write(to: reportURL("too_wide"), atomically: true, encoding: .utf8)
            XCTFail("Content wider than the window (\(tooWide.count)):\n" + report)
        }
        // A screen that was asked for (or all of them) and is not in the set: its fixture could not be built, the
        // name is unknown, or the capture gave nothing. Round 14: `win` was silently absent for three rounds.
        var missing = notDrawn
        for name in Self.fixtureShots.sorted() where !known.contains(name) && (names.isEmpty || names.contains(name)) {
            missing.append("\(name): \(fixtureProblems[name] ?? "fixture not built")")
        }
        for name in names.sorted() where !known.contains(name) && !Self.fixtureShots.contains(name) {
            missing.append("\(name): no screen with this name (SCREENSHOT_NAMES)")
        }
        if !missing.isEmpty {
            let report = missing.joined(separator: "\n")
            try? report.write(to: reportURL("missing"), atomically: true, encoding: .utf8)
            XCTFail("Screens missing from the set (\(missing.count)):\n" + report)
        }
    }
}
