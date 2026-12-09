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
            list.append(("win", AnyView(WinView(controller: c, session: c.session, bridge: c.bridge))))
            list.append(("fail", AnyView(FailView(controller: c, session: c.session, bridge: c.bridge))))
        }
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
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1.5
        let img = UIGraphicsImageRenderer(size: Self.size, format: fmt).image { _ in
            host.view.drawHierarchy(in: frame, afterScreenUpdates: true)
        }
        window.isHidden = true
        window.rootViewController = nil
        return img
    }

    func testRenderAllScreensInAllLanguages() throws {
        guard let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty else {
            throw XCTSkip("SCREENSHOT_DIR not set")
        }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        SaveStore.shared.update { s in
            s.maxLevel = max(s.maxLevel, 40)
            s.coins = max(s.coins, 12_345)
            s.gems = max(s.gems, 678)
        }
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
