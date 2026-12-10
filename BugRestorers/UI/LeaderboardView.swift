//
//  LeaderboardView.swift
//  UI
//
//  Museum-style leaderboards on Game Center data (GameCore/Leaderboards.swift).
//  Board tabs (weekly stars / all stars / levels) x scope chips (world / friends / around me).
//  Top 3 get gold / silver / bronze medals, the player's row glows and the list scrolls to it.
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
        .task(id: "\(board.rawValue)-\(scope.rawValue)") { await lb.load(board, scope: scope) }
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
                Picker("", selection: $board) {
                    ForEach(boards, id: \.self) { b in Text(L("lb.board.\(b.rawValue)")).tag(b) }
                }
                .pickerStyle(.segmented)
                HStack(spacing: 6) {
                    ForEach(LBScope.allCases) { s in
                        Button { scope = s } label: {
                            Text(L(s.titleKey))
                                .font(Theme.font(13, .heavy))
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(Capsule().fill(scope == s ? Theme.accent : Theme.creamDark))
                                .foregroundColor(scope == s ? .white : Theme.ink)
                        }
                        .buttonStyle(.plain)
                    }
                }
                if board == .weeklyStars { weeklyHeader }
                content
                    .frame(height: embedded ? nil : 330)
                    .frame(maxHeight: embedded ? CGFloat.infinity : nil)
            }
            .overlay(SparkBurst(trigger: burst, count: 50, speed: 280, confetti: true).allowsHitTesting(false))
    }

    private var weeklyHeader: some View {
        VStack(spacing: 4) {
            if let r = lb.grantedWeekly {
                HStack(spacing: 6) {
                    Image(systemName: "trophy.fill").foregroundColor(Theme.gold)
                    Text(L("lb.weekly_won")).font(Theme.font(14, .heavy)).foregroundColor(Theme.accentDark)
                    RewardRow(reward: r, iconSize: 18)
                }
            }
            HStack(spacing: 6) {
                Image(systemName: "gift.fill").foregroundColor(Theme.accent)
                Text(LF("lb.weekly_prize", Int(lb.weeklyConfig.topPct)))
                    .font(Theme.font(12, .bold)).foregroundColor(Theme.inkSoft)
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
                Image(systemName: "gamecontroller.fill").font(.system(size: 40)).foregroundColor(Theme.goldDark)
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
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(lb.entries) { e in row(e).id(e.id) }
                        if let me = lb.me, !lb.entries.contains(where: { $0.isMe }) {
                            Text("···").foregroundColor(Theme.inkSoft)
                            row(me)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .onAppear {
                    if let mine = lb.entries.first(where: { $0.isMe }), mine.rank > 6 {
                        withAnimation { proxy.scrollTo(mine.id, anchor: .center) }
                    }
                }
            }
        }
    }

    private func row(_ e: LBEntry) -> some View {
        HStack(spacing: 10) {
            rankBadge(e.rank)
            Group {
                if let img = lb.photos[e.playerId] {
                    Image(uiImage: img).resizable().scaledToFill()
                } else {
                    Image(systemName: "person.crop.circle.fill").resizable().foregroundColor(Theme.goldDark.opacity(0.6))
                }
            }
            .frame(width: 32, height: 32)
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
            Image(systemName: board == .levelsCompleted ? "flag.checkered" : "star.fill")
                .font(.system(size: 12, weight: .bold)).foregroundColor(Theme.gold)
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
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
