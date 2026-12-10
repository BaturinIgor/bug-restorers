//
//  TodayView.swift
//  UI
//
//  "Today" hub (doc 09 7.1, doc 10 2.2 at level 9): one place for the daily things instead of many home
//  buttons - the daily reward, daily tasks, the daily puzzle, the museum cash desk and the parcel, and
//  (only once `.adLadder` is revealed, level 21) the ad features with their caps always visible:
//  the ad ladder, the daily ad goal (3 videos -> chest), the ad chest seals and the week seals.
//

import SwiftUI

struct TodayView: View {
    let onClose: () -> Void
    @ObservedObject private var daily = DailySystems.shared
    @ObservedObject private var gate = FeatureGate.shared
    @ObservedObject private var museum = Museum.shared
    @ObservedObject private var parcel = Parcel.shared

    var body: some View {
        VStack(spacing: 10) {
            ScreenHeader(title: L("today.title"), onBack: onClose)
                .padding(.horizontal, 16)
            ScrollView {
                VStack(spacing: 12) {
                    TodayRewardCard()
                    TodayTasksCard()
                    if gate.isRevealed(.dailyPuzzle) {
                        TodayRow(icon: "puzzlepiece.fill", tint: Theme.accent, title: L("daily.title"),
                                 subtitle: daily.todayPuzzleResult == nil ? L("today.puzzle_new") : L("today.puzzle_done"),
                                 badge: daily.todayPuzzleResult == nil ? .dot : .none) {
                            AppRouter.shared.push(.dailyPuzzle)
                        }
                    }
                    if museum.cashUnlocked {
                        TodayCashCard()
                    }
                    if parcel.state != .none {
                        TodayParcelCard()
                    }
                    if gate.isRevealed(.adLadder) {
                        TodayAdsSection()
                    }
                }
                .padding(16)
            }
        }
        .museumBackground("bg_today")
        .onAppear {
            Analytics.screen("today")
            Badges.shared.markVisited(.today)
        }
    }
}

/// A tappable row of the hub.
struct TodayRow: View {
    let icon: String
    let tint: Color
    let title: String
    let subtitle: String
    var badge: BadgeValue = .none
    let action: () -> Void

    var body: some View {
        Button {
            SoundEngine.shared.play(.click)
            action()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(tint)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.creamDark))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(Theme.font(16, .heavy))
                        .foregroundColor(Theme.ink)
                    Text(subtitle)
                        .font(Theme.font(12, .semibold))
                        .foregroundColor(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                BadgeMark(value: badge)
                Image(systemName: "chevron.forward")
                    .foregroundColor(Theme.inkSoft)
            }
            .creamPanel(padding: 12)
        }
        .buttonStyle(.plain)
    }
}

struct TodayRewardCard: View {
    @ObservedObject private var daily = DailySystems.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "calendar").foregroundColor(Theme.accentDark)
                Text(L("today.daily_reward"))
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.ink)
                Spacer()
                TimerLabel(until: daily.nextResetDate, font: Theme.font(12, .bold), color: Theme.inkSoft)
            }
            // Two rows of 4 (was one row of 7 at 9 pt: unreadable on device).
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(0..<min(7, daily.rewardCycle.count), id: \.self) { i in
                    let today = i == daily.rewardCycleDay
                    VStack(spacing: 3) {
                        Text(LF("daily.day", i + 1))
                            .font(Theme.font(12, .heavy))
                            .foregroundColor(today ? Theme.ink : Theme.inkSoft)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        RewardRow(reward: daily.rewardCycle[i], iconSize: 15)
                    }
                    .padding(.horizontal, 3)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .background(RoundedRectangle(cornerRadius: 8)
                        .fill(today ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.white.opacity(0.4))))
                    .opacity(i < daily.rewardCycleDay ? 0.5 : 1)
                }
            }
            if daily.canClaimDailyReward {
                PrimaryButton(L("common.claim"), systemImage: "gift.fill", kind: .green, fullWidth: true, fontSize: 17) {
                    AppRouter.shared.push(.dailyReward)
                }
            }
        }
        .creamPanel(padding: 12)
    }
}

struct TodayTasksCard: View {
    @ObservedObject private var daily = DailySystems.shared

    var body: some View {
        let done = daily.tasks.filter(\.isDone).count
        let claimable = daily.unclaimedDoneTasks
        return TodayRow(icon: "checklist", tint: Theme.greenDark, title: L("today.tasks"),
                        subtitle: LF("today.tasks_progress", done, daily.tasks.count),
                        badge: claimable > 0 ? .count(claimable) : .none) {
            AppRouter.shared.push(.dailyTasks)
        }
    }
}

struct TodayCashCard: View {
    @ObservedObject private var museum = Museum.shared

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "banknote.fill")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(Theme.coinDark)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Theme.creamDark))
            VStack(alignment: .leading, spacing: 4) {
                Text(L("museum.cash"))
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.ink)
                ProgressBar(value: Double(museum.cash) / Double(max(1, museum.cashCap)), height: 12, tint: Theme.coin,
                            label: "\(museum.cash)/\(museum.cashCap)")
            }
            Button {
                let got = museum.collectCash()
                if got > 0 {
                    SoundEngine.shared.play(.coin)
                    Haptics.shared.success()
                }
            } label: {
                HStack(spacing: 3) {
                    CoinIcon(size: 15)
                    Text("\(museum.cash)").monospacedDigit()
                }
            }
            .buttonStyle(BulgeButtonStyle(kind: .green, fontSize: 14))
            .disabled(museum.cash == 0)
            .opacity(museum.cash == 0 ? 0.5 : 1)
        }
        .colorPanel("panel_gold", padding: 12)
    }
}

struct TodayParcelCard: View {
    @ObservedObject private var parcel = Parcel.shared

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "shippingbox.fill")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(Theme.accentDark)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Theme.creamDark))
            VStack(alignment: .leading, spacing: 2) {
                Text(L("parcel.title"))
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.ink)
                status
            }
            Spacer(minLength: 4)
            if parcel.state == .ready {
                Button(L("common.claim")) {
                    if parcel.claim() != nil {
                        SoundEngine.shared.play(.packOpen)
                        Haptics.shared.success()
                        if Economy.shared.totalPendingPacks > 0 { AppRouter.shared.push(.packOpen) }
                    }
                }
                .buttonStyle(BulgeButtonStyle(kind: .green, fontSize: 14))
            }
        }
        .creamPanel(padding: 12)
    }

    @ViewBuilder private var status: some View {
        switch parcel.state {
        case .waiting(let readyAt):
            TimerLabel(until: readyAt, prefix: L("parcel.arrives"), font: Theme.font(12, .bold), color: Theme.inkSoft)
        case .ready:
            Text(L("parcel.ready")).font(Theme.font(12, .bold)).foregroundColor(Theme.greenDark)
        case .claimed:
            Text(L("parcel.opened")).font(Theme.font(12, .bold)).foregroundColor(Theme.inkSoft)
        case .none:
            EmptyView()
        }
    }
}

/// Ad features: ladder, daily goal, ad chest, week seals - each with its cap in plain numbers.
struct TodayAdsSection: View {
    @ObservedObject private var daily = DailySystems.shared
    @ObservedObject private var ads = AdsService.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "play.tv.fill").foregroundColor(Theme.blue)
                Text(L("today.videos"))
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.ink)
                Spacer()
                // Caps always visible (doc 09 4): voluntary (ladder) and the hard daily cap.
                Text(LF("today.ads_caps", ads.voluntaryLeftToday, ads.rewardedLeftToday))
                    .font(Theme.font(11, .bold))
                    .foregroundColor(Theme.inkSoft)
                    .multilineTextAlignment(.trailing)
            }
            ladderRow
            goalRow
            chestRow
            weekRow
        }
        .creamPanel(padding: 12)
    }

    private var ladderRow: some View {
        Button {
            AppRouter.shared.push(.adLadder)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "stairs").foregroundColor(Theme.blueDark)
                Text(L("ladder.title"))
                    .font(Theme.font(14, .heavy))
                    .foregroundColor(Theme.ink)
                Spacer()
                if let next = daily.nextLadderStep {
                    Text(LF("ladder.more", max(0, next.step - daily.adsWatchedToday)))
                        .font(Theme.font(11, .bold))
                        .foregroundColor(Theme.inkSoft)
                } else {
                    Text(L("ladder.cap")).font(Theme.font(11, .bold)).foregroundColor(Theme.inkSoft)
                }
                BadgeMark(value: daily.claimableLadderSteps.isEmpty ? .none : .count(daily.claimableLadderSteps.count))
                Image(systemName: "chevron.forward").foregroundColor(Theme.inkSoft)
            }
        }
        .buttonStyle(.plain)
    }

    private var goalRow: some View {
        let g = daily.adGoal
        return HStack(spacing: 8) {
            Image(systemName: "target").foregroundColor(Theme.accentDark)
            VStack(alignment: .leading, spacing: 3) {
                Text(L("today.ad_goal"))
                    .font(Theme.font(14, .heavy))
                    .foregroundColor(Theme.ink)
                ProgressBar(value: Double(g.watched) / Double(max(1, g.target)), height: 10, tint: Theme.accent,
                            label: "\(min(g.watched, g.target))/\(g.target)")
            }
            if g.claimed {
                Image(systemName: "checkmark.circle.fill").foregroundColor(Theme.green)
            } else if g.watched >= g.target {
                Button(L("common.claim")) {
                    if daily.claimAdGoal() != nil {
                        SoundEngine.shared.play(.packOpen)
                        Haptics.shared.success()
                        if Economy.shared.totalPendingPacks > 0 { AppRouter.shared.push(.packOpen) }
                    }
                }
                .buttonStyle(BulgeButtonStyle(kind: .green, fontSize: 13))
            } else if ads.canOfferRewarded(.adGoal) {
                Button {
                    ads.showRewarded(.adGoal) { ok in if ok { Haptics.shared.success() } }
                } label: {
                    Image(systemName: "play.rectangle.fill")
                }
                .buttonStyle(BulgeButtonStyle(kind: .blue, fontSize: 13))
                .disabled(!ads.rewardedReady)
            }
        }
    }

    private var chestRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "shippingbox.circle.fill").foregroundColor(Theme.goldDark)
            VStack(alignment: .leading, spacing: 3) {
                Text(L("today.ad_chest"))
                    .font(Theme.font(14, .heavy))
                    .foregroundColor(Theme.ink)
                SealsRow(have: daily.adChestSeals, need: daily.adChestTarget, tint: Theme.gold)
            }
            Spacer()
            if daily.canOpenAdChest {
                Button(L("today.open")) {
                    if daily.openAdChest() != nil {
                        SoundEngine.shared.play(.packOpen)
                        Haptics.shared.success()
                        if Economy.shared.totalPendingPacks > 0 { AppRouter.shared.push(.packOpen) }
                    }
                }
                .buttonStyle(BulgeButtonStyle(kind: .green, fontSize: 13))
            } else if ads.canOfferRewarded(.adChest) {
                Button {
                    ads.showRewarded(.adChest) { ok in if ok { Haptics.shared.success() } }
                } label: {
                    Image(systemName: "play.rectangle.fill")
                }
                .buttonStyle(BulgeButtonStyle(kind: .blue, fontSize: 13))
                .disabled(!ads.rewardedReady)
            }
        }
    }

    private var weekRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "seal.fill").foregroundColor(Theme.purple)
            VStack(alignment: .leading, spacing: 3) {
                Text(L("today.week_seals"))
                    .font(Theme.font(14, .heavy))
                    .foregroundColor(Theme.ink)
                SealsRow(have: daily.weekSeals, need: daily.weekSealsTarget, tint: Theme.purple)
            }
            Spacer()
        }
    }
}

/// N filled seals out of `need`.
struct SealsRow: View {
    let have: Int
    let need: Int
    let tint: Color

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<max(0, min(need, 12)), id: \.self) { i in
                Image(systemName: i < have ? "seal.fill" : "seal")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(i < have ? tint : Theme.inkSoft.opacity(0.5))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(have)/\(need)"))
    }
}
