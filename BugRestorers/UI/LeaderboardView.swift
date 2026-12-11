//
//  LeaderboardView.swift
//  UI
//
//  Museum-style leaderboards on Game Center data (GameCore/Leaderboards.swift).
//  Board tabs (weekly stars / all stars / levels) x scope chips (world / friends / around me).
//  Top 3 stand on a podium with painted medals; the rest is a paged list (no endless scroll) that opens on
//  the player's page, where the player's row glows.
//  The weekly tab shows the countdown and the top-10% prize; last week's prize pops with confetti.
//

import SwiftUI

struct LeaderboardView: View {
    let onClose: () -> Void
    /// Inside the Rating tab: the same panel and ribbon without the dimmed popup backdrop / close button.
    var embedded = false
    @ObservedObject private var lb = Leaderboards.shared
    @ObservedObject private var gc = GameCenterService.shared
    @State private var board: Leaderboard = .weeklyStars
    @State private var scope: LBScope = .world
    @State private var burst = 0
    @State private var page = 0
    @State private var listHeight: CGFloat = 0

    /// Height of one list row plus the gap.
    private let rowPitch: CGFloat = 45
    /// Rows per page under the podium (a paged list instead of an endless scroll): as many as the Rating tab
    /// has room for, 4 in the popup.
    private var perPage: Int { embedded ? max(2, Int((listHeight + 5) / rowPitch)) : 4 }

    private let boards: [Leaderboard] = [.weeklyStars, .totalStars, .levelsCompleted]

    var body: some View {
        Group {
            if embedded {
                panel
                    .padding(.top, 34)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .kitPanel(.popup)
                    .overlay(alignment: .top) { KitRibbon(title: L("lb.title")).offset(y: -24) }
            } else {
                Popup(title: L("lb.title"), onClose: onClose) { panel }
            }
        }
        .task(id: "\(board.rawValue)-\(scope.rawValue)") { page = 0; await lb.load(board, scope: scope) }
        .task { await lb.checkWeeklyReward() }
        .onChange(of: lb.grantedWeekly) { r in
            if r != nil {
                burst += 1
                SoundEngine.shared.play(.fanfare)
                Haptics.shared.success()
            }
        }
        .onAppear { Analytics.screen(embedded ? "rating_leaderboards" : "leaderboards") }
    }

    private var panel: some View {
            VStack(spacing: 10) {
                HStack(spacing: 6) {
                    ForEach(boards, id: \.self) { b in
                        chip(L("lb.board.\(b.rawValue)"), on: board == b, big: true) { board = b }
                    }
                }
                HStack(spacing: 6) {
                    ForEach(LBScope.allCases) { s in
                        chip(L(s.titleKey), on: scope == s, big: false) { scope = s }
                    }
                }
                if board == .weeklyStars { weeklyHeader }
                content
                    .frame(height: embedded ? nil : 410)
                    .frame(maxHeight: embedded ? CGFloat.infinity : nil, alignment: .top)
            }
            .overlay(SparkBurst(trigger: burst, count: 50, speed: 280, confetti: true).allowsHitTesting(false))
    }

    private var weeklyHeader: some View {
        VStack(spacing: 4) {
            if let r = lb.grantedWeekly {
                HStack(spacing: 6) {
                    SymbolArt("trophy.fill", art: "medal_trophy", size: 16, color: Theme.gold)
                    Text(L("lb.weekly_won")).font(Theme.font(14, .heavy)).foregroundColor(Theme.accentDark)
                    RewardRow(reward: r, iconSize: 18)
                }
            }
            HStack(spacing: 6) {
                SymbolArt("gift.fill", art: "it_icon_gift", size: 14, color: Theme.accent)
                Text(LF("lb.weekly_prize", Int(lb.weeklyConfig.topPct)))
                    .font(Theme.font(12, .bold)).foregroundColor(Theme.inkSoft)
                    .lineLimit(1).minimumScaleFactor(0.6)
                RewardRow(reward: lb.weeklyConfig.reward, iconSize: 14)
            }
            Text(LF("lb.weekly_mine", gc.weeklyStars))
                .font(Theme.font(12, .bold)).foregroundColor(Theme.inkSoft)
        }
    }

    @ViewBuilder
    private var content: some View {
        if !gc.isAuthenticated {
            VStack(spacing: 12) {
                SymbolArt("gamecontroller.fill", art: "medal_trophy", size: 40, color: Theme.goldDark)
                Text(L("lb.sign_in")).font(Theme.font(15, .bold)).foregroundColor(Theme.ink).multilineTextAlignment(.center)
                PrimaryButton(L("profile.gc_sign_in"), systemImage: "gamecontroller.fill", kind: .blue) { gc.authenticate() }
            }
        } else if lb.loading && lb.entries.isEmpty {
            ProgressView().tint(Theme.accent)
        } else if lb.error {
            VStack(spacing: 10) {
                Text(L("lb.error")).font(Theme.font(14, .bold)).foregroundColor(Theme.inkSoft)
                PrimaryButton(L("fail.retry"), kind: .secondary) { Task { await lb.load(board, scope: scope) } }
            }
        } else if lb.entries.isEmpty {
            Text(L(scope == .friends ? "lb.empty_friends" : "lb.empty"))
                .font(Theme.font(14, .bold)).foregroundColor(Theme.inkSoft).multilineTextAlignment(.center)
        } else {
            let top = lb.entries.filter { $0.rank >= 1 && $0.rank <= 3 }
            let rest = restEntries
            let pages = max(1, Int(ceil(Double(rest.count) / Double(perPage))))
            let p = min(page, pages - 1)
            VStack(spacing: 8) {
                if !top.isEmpty {
                    EvPodium(count: 3) { place in
                        if let e = top.first(where: { $0.rank == place }) {
                            EvPodiumSlot(place: place, name: e.isMe ? L("lb.you") : e.name, score: "\(e.score)",
                                       highlighted: e.isMe, scoreArt: board == .levelsCompleted ? "medal_checkered" : "ui_star_gold") {
                                photo(e)
                                    .clipShape(Circle())
                                    .overlay(Circle().strokeBorder(e.isMe ? Theme.green : Theme.gold, lineWidth: 3))
                            }
                        } else {
                            Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                        }
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 6)
                    .background(
                        Group {
                            if UIKitArt.has("ui_sunburst") {
                                KitImage(name: "ui_sunburst").opacity(0.35).scaleEffect(1.4)
                            }
                        }
                        .allowsHitTesting(false)
                    )
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: "#6B2230").opacity(0.92)))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: embedded ? CGFloat.infinity : nil)
                    .frame(height: embedded ? nil : CGFloat(perPage) * rowPitch - 5)
                    .background(GeometryReader { g in
                        Color.clear
                            .onAppear { listHeight = g.size.height }
                            .onChange(of: g.size.height) { listHeight = $0 }
                    })
                    .overlay(alignment: .top) {
                        VStack(spacing: 5) {
                            ForEach(Array(rest.dropFirst(p * perPage).prefix(perPage))) { e in row(e) }
                        }
                        .id(p)
                        .transition(.opacity)
                    }
                    .contentShape(Rectangle())
                    .evPagerSwipe(page: $page, count: pages)
                EvPagerBar(page: $page, count: pages, onLight: true)
            }
            .onAppear { page = myPage(in: rest) }
            .onChange(of: lb.entries) { _ in page = myPage(in: restEntries) }
            .onChange(of: listHeight) { _ in page = myPage(in: restEntries) }
        }
    }

    /// Everyone under the podium, plus the player's own row when the loaded page does not hold it.
    private var restEntries: [LBEntry] {
        var rest = lb.entries.filter { !($0.rank >= 1 && $0.rank <= 3) }
        if let me = lb.me, !lb.entries.contains(where: { $0.isMe }) { rest.append(me) }
        return rest
    }

    /// Page of the player's row (the list opens on it), 0 when the player is on the podium / not listed.
    private func myPage(in rest: [LBEntry]) -> Int {
        guard let i = rest.firstIndex(where: { $0.isMe }) else { return 0 }
        return i / perPage
    }

    @ViewBuilder
    private func photo(_ e: LBEntry) -> some View {
        if let img = lb.photos[e.playerId] {
            Image(uiImage: img).resizable().scaledToFill()
        } else if UIKitArt.has("ic_beetle") {
            KitImage(name: "ic_beetle").padding(6).background(Circle().fill(Theme.creamDark))
        } else {
            Image(systemName: "person.crop.circle.fill").resizable().foregroundColor(Theme.goldDark.opacity(0.6))
        }
    }

    /// Gold capsule tab (on) / cream capsule (off): board tabs (big) and scope chips (small).
    private func chip(_ title: String, on: Bool, big: Bool, action: @escaping () -> Void) -> some View {
        Button {
            guard !on else { return }
            SoundEngine.shared.play(.click)
            Haptics.shared.selection()
            action()
        } label: {
            Text(title)
                .font(big ? Theme.display(14) : Theme.font(12, .heavy))
                .foregroundColor(on ? .white : Theme.ink)
                .shadow(color: on ? Theme.accentDark.opacity(0.8) : .clear, radius: 0, x: 0, y: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .padding(.horizontal, big ? 8 : 10)
                .padding(.vertical, big ? 8 : 5)
                .frame(maxWidth: big ? CGFloat.infinity : nil)
                .background(
                    Capsule().fill(on ? AnyShapeStyle(LinearGradient(colors: [Theme.goldLight, Theme.accent], startPoint: .top, endPoint: .bottom))
                                      : AnyShapeStyle(Theme.creamDark))
                )
                .overlay(Capsule().strokeBorder(on ? Theme.accentDark : Theme.goldDark.opacity(0.35), lineWidth: on ? 2 : 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func row(_ e: LBEntry) -> some View {
        HStack(spacing: 10) {
            rankBadge(e.rank)
            photo(e)
            .frame(width: 30, height: 30)
            .clipShape(Circle())
            Text(e.isMe ? L("lb.you") : e.name)
                .font(Theme.font(15, e.isMe ? .heavy : .bold))
                .foregroundColor(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 4)
            Text("\(e.score)")
                .font(Theme.font(16, .heavy))
                .foregroundColor(Theme.accentDark)
                .monospacedDigit()
            SymbolArt(board == .levelsCompleted ? "flag.checkered" : "star.fill",
                      art: board == .levelsCompleted ? "medal_checkered" : "ui_star_gold", size: 12, color: Theme.gold)
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(e.isMe ? AnyShapeStyle(LinearGradient(colors: [Theme.goldLight, Theme.gold], startPoint: .leading, endPoint: .trailing))
                  : AnyShapeStyle(Theme.cream)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(e.isMe ? Theme.accent : Theme.goldDark.opacity(0.25), lineWidth: e.isMe ? 2 : 1))
        .shadow(color: e.isMe ? Theme.goldLight.opacity(0.7) : .clear, radius: 6)
    }

    @ViewBuilder
    private func rankBadge(_ r: Int) -> some View {
        if r >= 1 && r <= 3 {
            let colors: [Color] = [Color(hex: "#F5C542"), Color(hex: "#C9D1D9"), Color(hex: "#D08A4E")]
            ZStack {
                Circle().fill(colors[r - 1]).frame(width: 30, height: 30)
                    .shadow(color: colors[r - 1].opacity(0.8), radius: 4)
                Text("\(r)").font(Theme.font(14, .heavy)).foregroundColor(Theme.ink)
            }
            .frame(width: 34)
        } else {
            Text("\(r)").font(Theme.font(14, .heavy)).foregroundColor(Theme.inkSoft).frame(width: 34)
        }
    }
}
