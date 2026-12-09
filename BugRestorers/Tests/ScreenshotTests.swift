//
//  ScreenshotTests.swift
//  Renders the main screens in all 20 languages with ImageRenderer (CI mode `screens`) so text that
//  truncates ("...") or wraps can be spotted on contact sheets. Writes JPEGs to $SCREENSHOT_DIR
//  (set via TEST_RUNNER_SCREENSHOT_DIR); skipped when the variable is absent.
//

import XCTest
import SwiftUI
@testable import BugRestorers

@MainActor
final class ScreenshotTests: XCTestCase {

    private static let size = CGSize(width: 393, height: 852)   // iPhone 15/16/17 points

    private func screens() -> [(String, AnyView)] {
        var list: [(String, AnyView)] = [
            ("home", AnyView(HomeView())),
            ("settings", AnyView(SettingsView(onClose: {}))),
            ("shop", AnyView(ShopView(source: "test", onClose: {}))),
            ("vip", AnyView(VIPView(placement: "test"))),
            ("profile", AnyView(ProfileView(onClose: {}))),
            ("daily_reward", AnyView(DailyRewardView(onClose: {}))),
            ("wheel", AnyView(LuckyWheelView(onClose: {}))),
            ("achievements", AnyView(AchievementsView(onClose: {}))),
            ("daily_tasks", AnyView(DailyTasksView(onClose: {}))),
            ("ad_ladder", AnyView(AdLadderView(onClose: {}))),
            ("support", AnyView(SupportView(onClose: {}))),
            ("level_start", AnyView(LevelStartPopup(request: .campaign(12), onClose: {}))),
            ("museum", AnyView(MuseumView())),
            ("album", AnyView(AlbumView()))
        ]
        if let launch = GameLauncher.launch(.campaign(12)) {
            let c = GameController(launch: launch)
            list.append(("game", AnyView(GameScreen(controller: c, session: c.session, bridge: c.bridge))))
            list.append(("fail", AnyView(FailView(controller: c, session: c.session, bridge: c.bridge))))
        }
        // Win: a real first win of the next level so the reward row (coins, stars, keys, chest n/10) has a
        // `winResult`; the save is put back afterwards so the other screens keep the fixture player.
        let before = SaveStore.shared.state
        if let launch = GameLauncher.launch(.campaign(before.maxLevel)) {
            let c = GameController(launch: launch)
            c.bridge.gameSession(c.session, didWin: 3)
            list.append(("win", AnyView(WinView(controller: c, session: c.session, bridge: c.bridge))))
        }
        SaveStore.shared.update { $0 = before }
        return list
    }

    /// Hosts the view in a real window so ScrollView/List/UIKit-backed views render (ImageRenderer can't).
    private func snapshot<V: View>(_ view: V) -> UIImage? {
        let frame = CGRect(origin: .zero, size: Self.size)
        let window: UIWindow
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
            window.frame = frame
        } else {
            window = UIWindow(frame: frame)
        }
        let host = UIHostingController(rootView: view)
        host.view.frame = frame
        window.rootViewController = host
        window.isHidden = false
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1.5
        let img = UIGraphicsImageRenderer(size: Self.size, format: fmt).image { _ in
            host.view.drawHierarchy(in: frame, afterScreenUpdates: true)
        }
        window.isHidden = true
        window.rootViewController = nil
        return img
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
            s.coins = max(s.coins, 12_345)
            s.gems = max(s.gems, 678)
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
        }
        GameCenterService.shared.evaluateAchievements()
    }

    func testRenderAllScreensInAllLanguages() throws {
        guard let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty else {
            throw XCTSkip("SCREENSHOT_DIR not set")
        }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        applyMidGameFixture()
        let saved = CoreLocale.languageOverride
        defer { CoreLocale.languageOverride = saved }
        var written = 0
        for lang in AppLanguage.allCases where lang != .system {
            CoreLocale.languageOverride = lang.rawValue
            for (name, view) in screens() {
                let content = view
                    .frame(width: Self.size.width, height: Self.size.height)
                    .environment(\.layoutDirection, lang.isRightToLeft ? .rightToLeft : .leftToRight)
                    .environment(\.locale, Locale(identifier: lang.rawValue))
                guard let img = snapshot(content), let data = img.jpegData(compressionQuality: 0.72) else { continue }
                let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name)__\(lang.rawValue).jpg")
                try data.write(to: url)
                written += 1
            }
        }
        XCTAssertGreaterThan(written, 0)
    }
}
