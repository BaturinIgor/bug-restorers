//
//  AchievementsView.swift
//  UI
//
//  In-game achievements: category tabs, each a 3x3 grid of medals (title, progress, gem reward); the description opens
//  in a popup on tap. Unlocking (and the gem grant) still happens in GameCenterService;
//  this screen only shows progress so players always see the next goal.
//

import SwiftUI

struct AchievementsView: View {
    let onClose: () -> Void
    @ObservedObject private var store = SaveStore.shared
    @ObservedObject private var gameCenter = GameCenterService.shared
    @State private var category: AchievementCategory = .path
    @State private var didPickCategory = false
    @State private var detail: Achievement?

    var body: some View {
        let all = Achievement.allCases
        let doneCount = all.filter { gameCenter.isUnlocked($0) }.count
        // Unfinished first (closest to done on top), unlocked at the end; one category (<= 9) per tab, so the
        // 3x3 grid never needs a pager.
        let shown = category.achievements.sorted { a, b in
            let ua = gameCenter.isUnlocked(a), ub = gameCenter.isUnlocked(b)
            if ua != ub { return !ua }
            return ratio(a) > ratio(b)
        }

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

                        categoryTabs

                        // Review r10: one fixed tile height for every tile, a short last row centred.
                        AchievementGridLayout(columns: 3, spacing: 10) {
                            ForEach(shown, id: \.rawValue) { a in
                                cell(a, reward: gameCenter.rewardGems(a))
                            }
                        }
                        .id(category)
                        .transition(.opacity)
                        .evPagerSwipe(page: Binding(get: { category.rawValue },
                                                    set: { category = AchievementCategory(rawValue: $0) ?? category }),
                                      count: AchievementCategory.allCases.count)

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
            // Open on the category with the goal closest to done (the next thing to chase).
            if !didPickCategory {
                didPickCategory = true
                let open = all.filter { !gameCenter.isUnlocked($0) }
                if let best = open.max(by: { ratio($0) < ratio($1) }) { category = best.category }
            }
        }
    }

    /// Category tabs (path / collections / daily) with each tab's earned count: painted medal + title.
    private var categoryTabs: some View {
        ShopTabsLayout(spacing: 6) {
            ForEach(AchievementCategory.allCases) { c in
                let list = c.achievements
                let done = list.filter { gameCenter.isUnlocked($0) }.count
                let on = c == category
                Button {
                    guard c != category else { return }
                    SoundEngine.shared.play(.click)
                    Haptics.shared.selection()
                    withAnimation(.easeOut(duration: 0.2)) { category = c }
                } label: {
                    HStack(spacing: 5) {
                        SymbolArt(c.symbol, art: c.art, size: on ? 26 : 22, color: on ? Theme.ink : Theme.textOnDark)
                            // Fixed box: the bigger selected icon must not change the tab's width.
                            .frame(width: 36, height: 36)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(c.title)
                                .font(Theme.font(13, .heavy))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Text("\(done)/\(list.count)")
                                .font(Theme.display(12))
                                .monospacedDigit()
                                .opacity(0.85)
                        }
                    }
                    .foregroundColor(on ? Theme.ink : Theme.textOnDark)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .modifier(ShopTabFace(selected: on))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func ratio(_ a: Achievement) -> Double {
        Double(gameCenter.progress(a)) / Double(max(1, a.target))
    }

    @ViewBuilder
    private func medal(_ a: Achievement, unlocked: Bool, size: CGFloat) -> some View {
        if UIKitArt.has(a.distinctMedalArt) {
            // Each achievement has its own painted medal, tinted bronze / silver / gold by difficulty. Review r10:
            // a locked one is the same art greyed out with a lock badge (black silhouettes looked like holes).
            if unlocked {
                TieredMedalArt(art: a.distinctMedalArt, tier: a.medalTier, locked: false, size: size)
            } else {
                TieredMedalArt(art: a.distinctMedalArt, tier: a.medalTier, locked: false, size: size, glow: false)
                    .saturation(0)
                    .brightness(0.04)
                    .opacity(0.6)
                    .overlay(alignment: .bottomTrailing) {
                        SymbolArt("lock.fill", art: "ui_badge_lock", size: size * 0.3, color: Theme.inkSoft)
                            .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
                            .offset(x: size * 0.04, y: size * 0.02)
                    }
            }
        } else {
            ZStack {
                Circle()
                    .fill(unlocked ? AnyShapeStyle(LinearGradient(colors: [Theme.coin, Theme.gold], startPoint: .top, endPoint: .bottom))
                                   : AnyShapeStyle(Color.black.opacity(0.18)))
                PaintedGlyph(systemName: a.symbol)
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
                // One-word titles ("Meesterrestaurateur") shrink on one line instead of breaking mid-word.
                Text(L(a.titleKey))
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(Theme.ink)
                    .multilineTextAlignment(.center)
                    .labelLines(L(a.titleKey))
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
            // Review 12 (SE): "Коллекционер" ran onto the painted rim at 6 pt.
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            // Fills the height the grid gives every tile (all tiles one height).
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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

/// Fixed-column grid where every cell gets the same width and the tallest cell's height, and a short last row
/// is centred (review r10: a lone tile in the last row sat at the left and was a different height).
struct AchievementGridLayout: Layout {
    var columns: Int = 3
    var spacing: CGFloat = 10

    private func cellWidth(_ total: CGFloat) -> CGFloat {
        let n = CGFloat(max(1, columns))
        return max(1, (total - spacing * (n - 1)) / n)
    }

    private func cellHeight(_ subviews: Subviews, width: CGFloat) -> CGFloat {
        subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }.max() ?? 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let total = proposal.width ?? (CGFloat(max(1, columns)) * 110 + spacing * CGFloat(max(0, columns - 1)))
        let w = cellWidth(total)
        let h = cellHeight(subviews, width: w)
        let cols = max(1, columns)
        let rows = (subviews.count + cols - 1) / cols
        let height = rows > 0 ? CGFloat(rows) * h + CGFloat(rows - 1) * spacing : 0
        return CGSize(width: total, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let cols = max(1, columns)
        let w = cellWidth(bounds.width)
        let h = cellHeight(subviews, width: w)
        let count = subviews.count
        for (i, s) in subviews.enumerated() {
            let row = i / cols
            let col = i % cols
            let inRow = min(cols, count - row * cols)
            let rowWidth = CGFloat(inRow) * w + CGFloat(max(0, inRow - 1)) * spacing
            let x0 = bounds.minX + (bounds.width - rowWidth) / 2
            let x = x0 + CGFloat(col) * (w + spacing)
            let y = bounds.minY + CGFloat(row) * (h + spacing)
            s.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(width: w, height: h))
        }
    }
}
