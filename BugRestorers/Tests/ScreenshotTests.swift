//
//  ScreenshotTests.swift
//  Renders the main screens in all 20 languages with ImageRenderer (CI mode `screens`) so text that
//  truncates ("...") or wraps can be spotted on contact sheets. Writes JPEGs to $SCREENSHOT_DIR
//  (set via TEST_RUNNER_SCREENSHOT_DIR); skipped when the variable is absent.
//  Also fails (after all captures are written, list in _too_wide.txt) when a screen or popup asks for more
//  width than the window, naming the screen and language.
//

import XCTest
import SwiftUI
@testable import BugRestorers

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

    private func screens() -> [(String, AnyView)] {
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
        return list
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
        SaveStore.shared.update { $0 = before }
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
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(settle))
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

    func testRenderAllScreensInAllLanguages() throws {
        guard let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty else {
            throw XCTSkip("SCREENSHOT_DIR not set")
        }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        applyMidGameFixture()
        // Snapshot mode: no fly-in of tabs / delayed intros, so the first language looks like the others.
        SnapshotMode.isActive = true
        defer { SnapshotMode.isActive = false }
        buildGameFixtures()
        let saved = CoreLocale.languageOverride
        defer { CoreLocale.languageOverride = saved }
        var written = 0
        var tooWide: [String] = []
        // SCREENSHOT_LANGS="ar,uk" limits a run to some languages (quick re-checks).
        let only = Set((ProcessInfo.processInfo.environment["SCREENSHOT_LANGS"] ?? "")
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
        // SCREENSHOT_SIZES="phone,se,promax,ipad" adds device passes; files of extra devices end in __<device>.
        let sizeNames = (ProcessInfo.processInfo.environment["SCREENSHOT_SIZES"] ?? "phone")
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { Self.devices[$0] != nil }
        defer { Self.size = CGSize(width: 393, height: 852); Self.insets = (59, 34); Self.device = "phone" }
        for device in (sizeNames.isEmpty ? ["phone"] : sizeNames) {
        let spec = Self.devices[device]!
        Self.device = device
        Self.size = spec.0
        Self.insets = (spec.1, spec.2)
        let suffix = device == "phone" ? "" : "__\(device)"
        for lang in AppLanguage.allCases where lang != .system && (only.isEmpty || only.contains(lang.rawValue)) {
            CoreLocale.languageOverride = lang.rawValue
            // SCREENSHOT_NAMES="game,win" limits a run to some screens (store set).
            let names = Set((ProcessInfo.processInfo.environment["SCREENSHOT_NAMES"] ?? "")
                .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
            for (name, view) in screens() where names.isEmpty || names.contains(name) { try autoreleasepool {
                let content = view
                    .environment(\.layoutDirection, lang.isRightToLeft ? .rightToLeft : .leftToRight)
                    .environment(\.locale, Locale(identifier: lang.rawValue))
                // Nothing may be wider than the window: measured on the popup alone for popups.
                let probe = (popupProbes[name] ?? view)
                    .environment(\.layoutDirection, lang.isRightToLeft ? .rightToLeft : .leftToRight)
                    .environment(\.locale, Locale(identifier: lang.rawValue))
                let width = contentWidth(probe)
                if width > Self.size.width + 0.5 {
                    tooWide.append("\(name) [\(lang.rawValue)\(suffix)]: \(Int(width.rounded())) pt > \(Int(Self.size.width)) pt")
                }
                guard let img = snapshot(content, settle: Self.settleTime(name)), let data = img.jpegData(compressionQuality: Self.device == "store" ? 0.92 : 0.72) else { return }
                let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name)__\(lang.rawValue)\(suffix).jpg")
                try data.write(to: url)
                written += 1
            } }
        }
        }
        XCTAssertGreaterThan(written, 0)
        // Reported after every capture is written, so one overflow does not cost the other screenshots.
        if !tooWide.isEmpty {
            let report = tooWide.joined(separator: "\n")
            try? report.write(to: URL(fileURLWithPath: dir).appendingPathComponent("_too_wide.txt"), atomically: true, encoding: .utf8)
            XCTFail("Content wider than the window (\(tooWide.count)):\n" + report)
        }
    }
}
