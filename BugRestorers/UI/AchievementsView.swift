//
//  AchievementsView.swift
//  UI
//
//  In-game achievements list: badge, title, description, progress bar and gem
//  reward. Unlocking (and the gem grant) still happens in GameCenterService;
//  this screen only shows progress so players always see the next goal.
//

import SwiftUI

struct AchievementsView: View {
    let onClose: () -> Void
    @ObservedObject private var store = SaveStore.shared
    @ObservedObject private var gameCenter = GameCenterService.shared

    var body: some View {
        let all = Achievement.allCases
        // Unfinished first (closest to done on top), unlocked at the bottom.
        let sorted = all.sorted { a, b in
            let ua = gameCenter.isUnlocked(a), ub = gameCenter.isUnlocked(b)
            if ua != ub { return !ua }
            return ratio(a) > ratio(b)
        }
        let doneCount = all.filter { gameCenter.isUnlocked($0) }.count

        VStack(spacing: 10) {
            ScreenHeader(title: L("profile.achievements"), onBack: onClose)
            ScrollView {
                VStack(spacing: 10) {
                    ProgressBar(value: Double(doneCount) / Double(max(1, all.count)), height: 22,
                                tint: Theme.gold, label: "\(doneCount)/\(all.count)")
                        .padding(.horizontal, 4)
                    ForEach(sorted, id: \.rawValue) { a in
                        row(a, reward: gameCenter.rewardGems(a))
                    }
                    if gameCenter.isAuthenticated {
                        PrimaryButton("Game Center", systemImage: "gamecontroller.fill", kind: .secondary, fullWidth: true, fontSize: 16) {
                            gameCenter.showAchievements()
                        }
                        .padding(.top, 6)
                    }
                }
                .padding(16)
            }
        }
        .museumBackground("bg_office")
        .onAppear {
            Analytics.screen("achievements")
            gameCenter.evaluateAchievements()
        }
    }

    private func ratio(_ a: Achievement) -> Double {
        Double(gameCenter.progress(a)) / Double(max(1, a.target))
    }

    private func row(_ a: Achievement, reward: Int) -> some View {
        let unlocked = gameCenter.isUnlocked(a)
        let p = gameCenter.progress(a)
        return HStack(spacing: 12) {
            if UIKitArt.has(a.medalArt) {
                KitImage(name: a.medalArt)
                    .frame(width: 56, height: 56)
                    .saturation(unlocked ? 1 : 0)
                    .opacity(unlocked ? 1 : 0.55)
                    .shadow(color: unlocked ? Theme.gold.opacity(0.5) : .clear, radius: 6)
            } else {
            ZStack {
                Circle()
                    .fill(unlocked ? AnyShapeStyle(LinearGradient(colors: [Theme.coin, Theme.gold], startPoint: .top, endPoint: .bottom))
                                   : AnyShapeStyle(Color.black.opacity(0.18)))
                Image(systemName: a.symbol)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(unlocked ? .white : Theme.inkSoft)
            }
            .frame(width: 52, height: 52)
            .overlay(Circle().strokeBorder(Theme.gold, lineWidth: unlocked ? 2 : 1))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(L(a.titleKey))
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(L(a.titleKey + ".desc"))
                    .font(Theme.font(12, .bold))
                    .foregroundColor(Theme.inkSoft)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                if !unlocked {
                    ProgressBar(value: Double(p) / Double(max(1, a.target)), height: 14, label: "\(p)/\(a.target)")
                }
            }
            Spacer(minLength: 4)
            if unlocked {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(Theme.green)
            } else if reward > 0 {
                HStack(spacing: 3) {
                    GemIcon(size: 16)
                    Text("+\(reward)").font(Theme.font(14, .heavy)).foregroundColor(Theme.ink)
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.creamGradient))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.gold, lineWidth: 1.5))
        .opacity(unlocked ? 0.85 : 1)
    }
}
