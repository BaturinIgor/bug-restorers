//
//  AchievementsView.swift
//  UI
//
//  In-game achievements: a paged 3x3 grid of medals (title, progress, gem reward); the description opens
//  in a popup on tap. Unlocking (and the gem grant) still happens in GameCenterService;
//  this screen only shows progress so players always see the next goal.
//

import SwiftUI

struct AchievementsView: View {
    let onClose: () -> Void
    @ObservedObject private var store = SaveStore.shared
    @ObservedObject private var gameCenter = GameCenterService.shared
    @State private var page = 0
    @State private var detail: Achievement?

    /// A 3x3 page of medals (paged grid instead of an endless list); the description opens on tap.
    private let perPage = 9

    var body: some View {
        let all = Achievement.allCases
        // Unfinished first (closest to done on top), unlocked at the end.
        let sorted = all.sorted { a, b in
            let ua = gameCenter.isUnlocked(a), ub = gameCenter.isUnlocked(b)
            if ua != ub { return !ua }
            return ratio(a) > ratio(b)
        }
        let doneCount = all.filter { gameCenter.isUnlocked($0) }.count
        let pages = max(1, Int(ceil(Double(sorted.count) / Double(perPage))))
        let p = min(page, pages - 1)

        ZStack {
            VStack(spacing: 10) {
                ScreenHeader(title: L("profile.achievements"), onBack: onClose)
                EvFitOrScroll {
                    VStack(spacing: 12) {
                        HStack(spacing: 8) {
                            SymbolArt("rosette", art: "fame_trophy", size: 28, color: Theme.gold)
                            KitProgressBar(value: Double(doneCount) / Double(max(1, all.count)), fill: .gold, height: 24,
                                           label: "\(doneCount)/\(all.count)")
                        }
                        .padding(.horizontal, 4)

                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                            ForEach(Array(sorted.dropFirst(p * perPage).prefix(perPage)), id: \.rawValue) { a in
                                cell(a, reward: gameCenter.rewardGems(a))
                            }
                        }
                        .id(p)
                        .transition(.opacity)
                        .evPagerSwipe(page: $page, count: pages)

                        EvPagerBar(page: $page, count: pages)

                        if gameCenter.isAuthenticated {
                            PrimaryButton("Game Center", systemImage: "gamecontroller.fill", art: "medal_trophy", kind: .secondary,
                                          fullWidth: true, fontSize: 16) {
                                gameCenter.showAchievements()
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                }
            }
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            if let detail {
                detailPopup(detail)
                    .zIndex(1)
            }
        }
        .museumBackground("bg_office")
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: detail)
        .onAppear {
            Analytics.screen("achievements")
            gameCenter.evaluateAchievements()
        }
    }

    private func ratio(_ a: Achievement) -> Double {
        Double(gameCenter.progress(a)) / Double(max(1, a.target))
    }

    @ViewBuilder
    private func medal(_ a: Achievement, unlocked: Bool, size: CGFloat) -> some View {
        if UIKitArt.has(a.distinctMedalArt) {
            // Each achievement has its own painted medal; locked ones are the same art, dimmed and
            // half-desaturated (fully grey medals all looked the same).
            KitImage(name: a.distinctMedalArt)
                .frame(width: size, height: size)
                .saturation(unlocked ? 1 : 0.35)
                .opacity(unlocked ? 1 : 0.78)
                .shadow(color: unlocked ? Theme.gold.opacity(0.6) : .clear, radius: 6)
        } else {
            ZStack {
                Circle()
                    .fill(unlocked ? AnyShapeStyle(LinearGradient(colors: [Theme.coin, Theme.gold], startPoint: .top, endPoint: .bottom))
                                   : AnyShapeStyle(Color.black.opacity(0.18)))
                Image(systemName: a.symbol)
                    .font(.system(size: size * 0.4, weight: .bold))
                    .foregroundColor(unlocked ? .white : Theme.inkSoft)
            }
            .frame(width: size * 0.92, height: size * 0.92)
            .overlay(Circle().strokeBorder(Theme.gold, lineWidth: unlocked ? 2 : 1))
        }
    }

    /// Medal, title and progress (or a check when done) with the gem reward; tap for the description.
    private func cell(_ a: Achievement, reward: Int) -> some View {
        let unlocked = gameCenter.isUnlocked(a)
        let p = gameCenter.progress(a)
        return Button {
            SoundEngine.shared.play(.click)
            detail = a
        } label: {
            VStack(spacing: 4) {
                medal(a, unlocked: unlocked, size: 58)
                    .overlay(alignment: .bottomTrailing) {
                        if unlocked {
                            SymbolArt("checkmark.seal.fill", art: "ui_badge_check", size: 16, color: Theme.green)
                                .offset(x: 4, y: 2)
                        }
                    }
                Text(L(a.titleKey))
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(Theme.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .frame(height: 32)
                if unlocked {
                    Color.clear.frame(height: 17)
                } else {
                    KitProgressBar(value: Double(p) / Double(max(1, a.target)), fill: .green, height: 17, label: "\(p)/\(a.target)")
                }
                if reward > 0 && !unlocked {
                    HStack(spacing: 3) {
                        GemIcon(size: 16)
                        Text("+\(reward)").font(Theme.display(15)).foregroundColor(Theme.ink)
                    }
                    .frame(height: 18)
                } else {
                    Color.clear.frame(height: 18)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            // Painted tiles (gold panel when earned) instead of flat cream cards.
            .background(TodayTileBackground(art: unlocked ? "panel_gold" : "ui_reward_tile",
                                            fallback: unlocked ? Theme.goldLight : Theme.cream))
            .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    /// The description and full progress of one achievement (kept off the grid so it stays uncluttered).
    private func detailPopup(_ a: Achievement) -> some View {
        let unlocked = gameCenter.isUnlocked(a)
        let p = gameCenter.progress(a)
        let reward = gameCenter.rewardGems(a)
        return Popup(title: L(a.titleKey), onClose: { detail = nil }) {
            VStack(spacing: 12) {
                medal(a, unlocked: unlocked, size: 110)
                Text(L(a.titleKey + ".desc"))
                    .font(Theme.font(15, .bold))
                    .foregroundColor(Theme.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if unlocked {
                    SymbolArt("checkmark.seal.fill", art: "ui_badge_check", size: 30, color: Theme.green)
                } else {
                    KitProgressBar(value: Double(p) / Double(max(1, a.target)), fill: .green, height: 22, label: "\(p)/\(a.target)")
                    if reward > 0 {
                        HStack(spacing: 4) {
                            GemIcon(size: 20)
                            Text("+\(reward)").font(Theme.display(20)).foregroundColor(Theme.ink)
                        }
                    }
                }
            }
            .padding(.bottom, 8)
        }
    }
}
