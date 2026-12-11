//
//  TodayView.swift
//  UI
//
//  "Today" hub (doc 09 7.1, doc 10 2.2 at level 9): one place for the daily things instead of many home
//  buttons - the daily reward, daily tasks, the daily puzzle, the museum cash desk and the parcel, and
//  (only once `.adLadder` is revealed, level 21) the ad features with their caps always visible:
//  the ad ladder, the daily ad goal (3 videos -> chest), the ad chest seals and the week seals.
//
//  Look (Dec 11 redesign, "very cheap" on device): painted medallions / items from Resources/UIArt instead of
//  SF Symbols, glossy panel tiles for the 7-day calendar with a big chest tile for day 7, art progress bars and
//  stamps. Every art piece falls back to a code-drawn look when its PNG is missing.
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
                VStack(spacing: 14) {
                    TodayRewardCard()
                    TodayTasksCard()
                    if gate.isRevealed(.dailyPuzzle) {
                        TodayRow(art: ["medal_puzzle"], icon: "puzzlepiece.fill", tint: Theme.accent, title: L("daily.title"),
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

// MARK: - Shared pieces

/// First painted art that exists (medallion / item), else an SF symbol on a gold disc.
struct TodayArtIcon: View {
    let art: [String]
    let symbol: String
    var tint: Color = Theme.accentDark
    var size: CGFloat = 44

    var body: some View {
        if let name = art.first(where: { UIKitArt.has($0) }) {
            KitImage(name: name)
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 2)
        } else {
            Image(systemName: symbol)
                .font(.system(size: size * 0.45, weight: .bold))
                .foregroundColor(tint)
                .frame(width: size, height: size)
                .background(Circle().fill(Theme.creamDark))
                .overlay(Circle().strokeBorder(Theme.gold, lineWidth: 2))
        }
    }
}

/// Section title: medallion + serif title + optional trailing view (timer chip, caps chip).
struct TodaySectionHeader<Trailing: View>: View {
    let art: [String]
    let symbol: String
    let title: String
    var tint: Color = Theme.accentDark
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 8) {
            TodayArtIcon(art: art, symbol: symbol, tint: tint, size: 38)
            Text(title)
                .font(Theme.heading(19))
                .foregroundColor(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .layoutPriority(1)
            Spacer(minLength: 4)
            trailing()
        }
    }
}

/// Dark pill used for timers and caps in the headers.
struct TodayChip<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        HStack(spacing: 4) { content() }
            .padding(.leading, 4)
            .padding(.trailing, 9)
            .frame(height: 26)
            .background(Capsule().fill(Color(hex: "#5A3A26").opacity(0.88)))
            .overlay(Capsule().strokeBorder(Theme.goldLight.opacity(0.7), lineWidth: 1))
    }
}

/// Painted round "go" mark at the end of a tappable row.
struct TodayChevron: View {
    var body: some View {
        Image(systemName: "chevron.forward")
            .font(.system(size: 13, weight: .heavy))
            .foregroundColor(.white)
            .frame(width: 26, height: 26)
            .background(Circle().fill(Theme.goldGradient))
            .overlay(Circle().strokeBorder(Theme.goldDark, lineWidth: 1.5))
            .shadow(color: .black.opacity(0.25), radius: 1, x: 0, y: 1)
    }
}

/// Inner "well" inside a section card (lighter cream, thin gold rim).
private struct TodayWell: ViewModifier {
    var tint: Color = Color.white
    func body(content: Content) -> some View {
        content
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(tint.opacity(0.55)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.gold.opacity(0.55), lineWidth: 1.5))
    }
}

/// Glossy UIArt panel (panel_gold / panel_purple / ui_reward_tile...) as a tile background; rounded fill fallback.
struct TodayTileBackground: View {
    let art: String
    var fallback: Color = Theme.cream

    var body: some View {
        if UIKitArt.has(art) {
            if art == "ui_reward_tile" {
                SlicedArt(name: art, caps: EdgeInsets(top: 64, leading: 64, bottom: 64, trailing: 64), scale: 3.2)
            } else {
                SlicedArt(name: art, caps: EdgeInsets(top: 80, leading: 80, bottom: 80, trailing: 80), scale: 3.6)
            }
        } else {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(fallback)
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.gold, lineWidth: 2))
        }
    }
}

/// Green check badge (ui_badge_check), SF fallback.
struct TodayCheckBadge: View {
    var size: CGFloat = 22

    var body: some View {
        if UIKitArt.has("ui_badge_check") {
            KitImage(name: "ui_badge_check")
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.3), radius: 1, x: 0, y: 1)
        } else {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: size * 0.9, weight: .bold))
                .foregroundColor(Theme.green)
                .background(Circle().fill(Color.white).padding(2))
        }
    }
}

/// One reward item's icon (bigger painted art for big coin / gem amounts).
struct TodayRewardIcon: View {
    let item: RewardItem
    var size: CGFloat = 24

    var body: some View {
        if item.id == "coins" {
            if UIKitArt.has("it_coins_stack"), isBig {
                KitImage(name: "it_coins_stack").frame(width: size * 1.25, height: size * 1.25).frame(width: size, height: size)
            } else {
                CoinIcon(size: size)
            }
        } else if item.id == "gems" {
            if UIKitArt.has("it_gems_pile"), isBig {
                KitImage(name: "it_gems_pile").frame(width: size * 1.25, height: size * 1.25).frame(width: size, height: size)
            } else {
                GemIcon(size: size)
            }
        } else if item.id == "tokens" {
            EventTokenIcon(size: size)
        } else {
            SymbolArt(item.systemImage, art: item.art, size: size * 0.75, color: item.color)
                .frame(width: size, height: size)
        }
    }

    /// "1 200" / "150" -> 150 or more reads as a pile.
    private var isBig: Bool {
        let digits = item.amount.filter(\.isNumber)
        return (Int(digits) ?? 0) >= 150
    }
}

/// A tappable row of the hub: painted medallion, serif title, subtitle, optional art progress bar.
struct TodayRow: View {
    var art: [String] = []
    let icon: String
    let tint: Color
    let title: String
    let subtitle: String
    var badge: BadgeValue = .none
    var progress: Double? = nil
    let action: () -> Void

    var body: some View {
        Button {
            SoundEngine.shared.play(.click)
            action()
        } label: {
            HStack(spacing: 12) {
                TodayArtIcon(art: art, symbol: icon, tint: tint, size: 52)
                    .overlay(alignment: .topTrailing) {
                        BadgeMark(value: badge).offset(x: 4, y: -2)
                    }
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(Theme.heading(18))
                        .foregroundColor(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if let progress {
                        KitProgressBar(value: progress, fill: .green, height: 20, label: subtitle)
                    } else {
                        Text(subtitle)
                            .font(Theme.font(13, .bold))
                            .foregroundColor(Theme.inkSoft)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 4)
                TodayChevron()
            }
            .contentShape(Rectangle())
            .creamPanel(padding: 12)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Daily reward

/// One day of the 7-day calendar.
struct TodayDayTile: View {
    enum Phase { case claimed, today, todayClaimed, future }

    let day: Int
    let reward: RewardBundle
    let phase: Phase
    var big: Bool = false

    var body: some View {
        let isToday = phase == .today || phase == .todayClaimed
        let onPurple = big && !isToday
        Group {
            if big { bigContent(onPurple: onPurple) } else { content }
        }
        .padding(.horizontal, big ? 10 : 5)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 84)
        .background(TodayTileBackground(art: isToday ? "panel_gold" : (big ? "panel_purple" : "ui_reward_tile"),
                                        fallback: isToday ? Theme.gold : (big ? Theme.purple : Theme.cream)))
        .saturation(phase == .claimed ? 0.25 : 1)
        .opacity(phase == .claimed ? 0.75 : (phase == .future ? 0.9 : 1))
        .overlay(alignment: .bottomTrailing) {
            if phase == .claimed || phase == .todayClaimed {
                TodayCheckBadge(size: 24).offset(x: 4, y: 4)
            }
        }
        .shadow(color: phase == .today ? Theme.goldLight.opacity(0.95) : .clear, radius: phase == .today ? 8 : 0)
        .juicePulse(phase == .today, amount: 0.05, period: 1.4)
        .zIndex(phase == .today ? 1 : 0)
    }

    private var dayLabel: some View {
        Text(LF("daily.day", day))
            .font(Theme.display(13))
            .foregroundColor(textColor)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    private var textColor: Color {
        if phase == .today || phase == .todayClaimed { return Theme.ink }
        return big ? .white : Theme.ink
    }

    private var content: some View {
        let items = Array(reward.displayItems.prefix(2))
        return VStack(spacing: 3) {
            dayLabel
            HStack(spacing: 4) {
                ForEach(items) { item in
                    VStack(spacing: 1) {
                        TodayRewardIcon(item: item, size: items.count > 1 ? 20 : 28)
                        Text(item.amount)
                            .font(Theme.display(items.count > 1 ? 11 : 14))
                            .foregroundColor(textColor)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                    }
                }
            }
        }
    }

    private func bigContent(onPurple: Bool) -> some View {
        let items = Array(reward.displayItems.prefix(3))
        let color = onPurple ? Color.white : Theme.ink
        return HStack(spacing: 6) {
            Group {
                if UIKitArt.has("ui_chest_gold") {
                    KitImage(name: phase == .claimed || phase == .todayClaimed ? "ui_chest_gold_open" : "ui_chest_gold")
                } else {
                    Image(systemName: "shippingbox.fill")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundColor(Theme.goldLight)
                }
            }
            .frame(width: 46, height: 46)
            .shadow(color: .black.opacity(0.35), radius: 2, x: 0, y: 2)
            VStack(alignment: .leading, spacing: 3) {
                dayLabel
                    .shadow(color: onPurple ? Color(hex: "#3B1D5A") : .clear, radius: 0, x: 0, y: 1)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { bigItems(items, color: color) }
                    VStack(alignment: .leading, spacing: 2) { bigItems(items, color: color) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private func bigItems(_ items: [RewardItem], color: Color) -> some View {
        ForEach(items) { item in
            HStack(spacing: 2) {
                TodayRewardIcon(item: item, size: 20)
                Text(item.amount)
                    .font(Theme.display(14))
                    .foregroundColor(color)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
    }
}

struct TodayRewardCard: View {
    @ObservedObject private var daily = DailySystems.shared

    var body: some View {
        let cycle = daily.rewardCycle
        let n = min(7, cycle.count)
        VStack(alignment: .leading, spacing: 10) {
            TodaySectionHeader(art: ["med_today", "it_icon_calendar"], symbol: "calendar", title: L("today.daily_reward")) {
                TodayChip {
                    if UIKitArt.has("ui_badge_clock") {
                        KitImage(name: "ui_badge_clock").frame(width: 20, height: 20)
                    }
                    TimerLabel(until: daily.nextResetDate, font: Theme.display(12), color: .white,
                               systemImage: UIKitArt.has("ui_badge_clock") ? nil : "clock.fill")
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            if n == 7 {
                // Days 1-4, then 5, 6 and a double-width chest tile for day 7 (no empty cell).
                Grid(horizontalSpacing: 6, verticalSpacing: 8) {
                    GridRow {
                        ForEach(0..<4, id: \.self) { i in tile(i, cycle) }
                    }
                    GridRow {
                        tile(4, cycle)
                        tile(5, cycle)
                        tile(6, cycle, big: true).gridCellColumns(2)
                    }
                }
            } else if n > 0 {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 8) {
                    ForEach(0..<n, id: \.self) { i in tile(i, cycle) }
                }
            }
            if daily.canClaimDailyReward {
                PrimaryButton(L("common.claim"), systemImage: "gift.fill", art: "it_icon_gift", kind: .green, fullWidth: true, fontSize: 18) {
                    AppRouter.shared.push(.dailyReward)
                }
            }
        }
        .creamPanel(padding: 12)
    }

    private func tile(_ i: Int, _ cycle: [RewardBundle], big: Bool = false) -> some View {
        TodayDayTile(day: i + 1, reward: cycle[i], phase: phase(i), big: big)
    }

    private func phase(_ i: Int) -> TodayDayTile.Phase {
        let day = daily.rewardCycleDay
        if i < day { return .claimed }
        if i == day { return daily.canClaimDailyReward ? .today : .todayClaimed }
        return .future
    }
}

// MARK: - Tasks, cash, parcel

struct TodayTasksCard: View {
    @ObservedObject private var daily = DailySystems.shared

    var body: some View {
        let done = daily.tasks.filter(\.isDone).count
        let claimable = daily.unclaimedDoneTasks
        let total = daily.tasks.count
        return TodayRow(art: ["med_tasks"], icon: "checklist", tint: Theme.greenDark, title: L("today.tasks"),
                        subtitle: LF("today.tasks_progress", done, total),
                        badge: claimable > 0 ? .count(claimable) : .none,
                        progress: total > 0 ? Double(done) / Double(total) : nil) {
            AppRouter.shared.push(.dailyTasks)
        }
    }
}

struct TodayCashCard: View {
    @ObservedObject private var museum = Museum.shared

    var body: some View {
        HStack(spacing: 10) {
            TodayArtIcon(art: ["med_piggy", "it_piggy_ladybug"], symbol: "banknote.fill", tint: Theme.coinDark, size: 52)
            VStack(alignment: .leading, spacing: 5) {
                Text(L("museum.cash"))
                    .font(Theme.heading(18))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                KitProgressBar(value: Double(museum.cash) / Double(max(1, museum.cashCap)), fill: .gold, height: 20,
                               label: "\(museum.cash)/\(museum.cashCap)")
            }
            Button {
                let got = museum.collectCash()
                if got > 0 {
                    SoundEngine.shared.play(.coin)
                    Haptics.shared.success()
                }
            } label: {
                HStack(spacing: 4) {
                    CoinIcon(size: 18)
                    Text("\(museum.cash)").monospacedDigit()
                }
            }
            .buttonStyle(BulgeButtonStyle(kind: .green, fontSize: 16))
            .fixedSize()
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
            TodayArtIcon(art: parcel.state == .claimed ? ["ui_gift_open", "ui_gift"] : ["ui_gift", "it_icon_gift"],
                         symbol: "shippingbox.fill", size: 52)
                .juicePulse(parcel.state == .ready, amount: 0.06, period: 1.3)
            VStack(alignment: .leading, spacing: 3) {
                Text(L("parcel.title"))
                    .font(Theme.heading(18))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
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
                .buttonStyle(BulgeButtonStyle(kind: .green, fontSize: 15))
                .fixedSize()
            }
        }
        .creamPanel(padding: 12)
    }

    @ViewBuilder private var status: some View {
        switch parcel.state {
        case .waiting(let readyAt):
            TimerLabel(until: readyAt, prefix: L("parcel.arrives"), font: Theme.font(13, .bold), color: Theme.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        case .ready:
            Text(L("parcel.ready")).font(Theme.font(13, .heavy)).foregroundColor(Theme.greenDark)
                .lineLimit(1).minimumScaleFactor(0.7)
        case .claimed:
            Text(L("parcel.opened")).font(Theme.font(13, .bold)).foregroundColor(Theme.inkSoft)
                .lineLimit(1).minimumScaleFactor(0.7)
        case .none:
            EmptyView()
        }
    }
}

// MARK: - Ads

/// Ad features: ladder, daily goal, ad chest, week seals - each with its cap in plain numbers.
struct TodayAdsSection: View {
    @ObservedObject private var daily = DailySystems.shared
    @ObservedObject private var ads = AdsService.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TodaySectionHeader(art: ["it_icon_ad_clapper", "medal_play"], symbol: "play.tv.fill", title: L("today.videos"),
                               tint: Theme.blue) {
                // Hard daily cap always visible (doc 09 4); the voluntary ladder cap is on the ladder card.
                TodayChip {
                    SymbolArt("play.rectangle.fill", art: "it_icon_ad_clapper", size: 14, color: .white)
                    Text(LF("ads.left_today", ads.rewardedLeftToday))
                        .font(Theme.display(12))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
            ladderCard
            goalCard
            chestCard
            weekCard
        }
        .creamPanel(padding: 12)
    }

    /// Small blue "watch" button with the clapper art.
    private func watchButton(_ placement: AdPlacement) -> some View {
        Button {
            ads.showRewarded(placement) { ok in if ok { Haptics.shared.success() } }
        } label: {
            SymbolArt("play.rectangle.fill", art: "it_icon_ad_clapper", size: 18, color: .white)
        }
        .buttonStyle(BulgeButtonStyle(kind: .blue, fontSize: 14))
        .fixedSize()
        .disabled(!ads.rewardedReady)
    }

    // Ladder: blue glossy card, clapper, "N more to the next reward" and the next reward's icon.
    private var ladderCard: some View {
        Button {
            AppRouter.shared.push(.adLadder)
        } label: {
            HStack(spacing: 10) {
                TodayArtIcon(art: ["it_icon_ad_clapper"], symbol: "stairs", tint: Theme.blueDark, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("ladder.title"))
                        .font(Theme.heading(17))
                        .foregroundColor(.white)
                        .shadow(color: Theme.blueDark, radius: 0, x: 0, y: 1.5)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Group {
                        if let next = daily.nextLadderStep {
                            Text(LF("ladder.more", max(0, next.step - daily.adsWatchedToday)))
                        } else {
                            Text(L("ladder.cap"))
                        }
                    }
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(.white.opacity(0.92))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                nextRewardBubble
                TodayChevron()
            }
            .contentShape(Rectangle())
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .background(TodayTileBackground(art: "panel_blue", fallback: Theme.blue))
        }
        .buttonStyle(.plain)
    }

    private var nextRewardBubble: some View {
        let item = daily.nextLadderStep?.reward.displayItems.first
        let claimable = daily.claimableLadderSteps.count
        return ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color.white, Theme.cream], center: .center, startRadius: 2, endRadius: 24))
                .overlay(Circle().strokeBorder(Theme.goldFrameGradient, lineWidth: 2.5))
            if let item {
                TodayRewardIcon(item: item, size: 26)
            } else {
                TodayCheckBadge(size: 26)
            }
        }
        .frame(width: 44, height: 44)
        .overlay(alignment: .topTrailing) {
            BadgeMark(value: claimable == 0 ? .none : .count(claimable)).offset(x: 6, y: -4)
        }
        .juicePulse(claimable > 0, amount: 0.06, period: 1.3)
    }

    // Daily goal: art bar to a gold chest.
    private var goalCard: some View {
        let g = daily.adGoal
        let ready = g.watched >= g.target && !g.claimed
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(L("today.ad_goal"))
                    .font(Theme.heading(16))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .layoutPriority(1)
                Spacer(minLength: 4)
                if g.claimed {
                    EmptyView()
                } else if g.watched >= g.target {
                    Button(L("common.claim")) {
                        if daily.claimAdGoal() != nil {
                            SoundEngine.shared.play(.packOpen)
                            Haptics.shared.success()
                            if Economy.shared.totalPendingPacks > 0 { AppRouter.shared.push(.packOpen) }
                        }
                    }
                    .buttonStyle(BulgeButtonStyle(kind: .green, fontSize: 14))
                    .fixedSize()
                } else if ads.canOfferRewarded(.adGoal) {
                    watchButton(.adGoal)
                }
            }
            HStack(spacing: 6) {
                KitProgressBar(value: Double(g.watched) / Double(max(1, g.target)), fill: .green, height: 22,
                               label: "\(min(g.watched, g.target))/\(g.target)")
                chestArt(open: g.claimed, size: 46)
                    .overlay(alignment: .bottomTrailing) {
                        if g.claimed { TodayCheckBadge(size: 20).offset(x: 3, y: 3) }
                    }
                    .juicePulse(ready, amount: 0.07, period: 1.2)
            }
        }
        .modifier(TodayWell())
    }

    @ViewBuilder private func chestArt(open: Bool, size: CGFloat) -> some View {
        if UIKitArt.has("ui_chest_gold") {
            KitImage(name: open && UIKitArt.has("ui_chest_gold_open") ? "ui_chest_gold_open" : "ui_chest_gold")
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 2)
        } else {
            Image(systemName: "shippingbox.fill")
                .font(.system(size: size * 0.55, weight: .bold))
                .foregroundColor(Theme.goldDark)
                .frame(width: size, height: size)
        }
    }

    // Video piggy bank: ladybug piggy + coin bar.
    private var chestCard: some View {
        let have = daily.adChestSeals
        let need = daily.adChestTarget
        return HStack(spacing: 10) {
            TodayArtIcon(art: ["it_piggy_ladybug", "med_piggy"], symbol: "shippingbox.circle.fill", tint: Theme.goldDark, size: 48)
                .juicePulse(daily.canOpenAdChest, amount: 0.06, period: 1.3)
            VStack(alignment: .leading, spacing: 5) {
                Text(L("today.ad_chest"))
                    .font(Theme.heading(16))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                HStack(spacing: 4) {
                    CoinIcon(size: 18)
                    KitProgressBar(value: Double(have) / Double(max(1, need)), fill: .gold, height: 20,
                                   label: "\(min(have, need))/\(need)")
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("\(have)/\(need)"))
            }
            if daily.canOpenAdChest {
                Button(L("today.open")) {
                    if daily.openAdChest() != nil {
                        SoundEngine.shared.play(.packOpen)
                        Haptics.shared.success()
                        if Economy.shared.totalPendingPacks > 0 { AppRouter.shared.push(.packOpen) }
                    }
                }
                .buttonStyle(BulgeButtonStyle(kind: .green, fontSize: 14))
                .fixedSize()
            } else if ads.canOfferRewarded(.adChest) {
                watchButton(.adChest)
            }
        }
        .modifier(TodayWell())
    }

    // Week seals: painted stamps, grey until earned.
    private var weekCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(L("today.week_seals"))
                    .font(Theme.heading(16))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 4)
                Text("\(min(daily.weekSeals, daily.weekSealsTarget))/\(daily.weekSealsTarget)")
                    .font(Theme.display(15))
                    .foregroundColor(Theme.purple)
                    .monospacedDigit()
            }
            TodayStampsRow(have: daily.weekSeals, need: daily.weekSealsTarget)
        }
        .modifier(TodayWell(tint: Color(hex: "#F1E6FA")))
    }
}

/// Week stamps: painted stamp_* art, greyed until earned, check badge when earned. More than 7 -> art bar.
struct TodayStampsRow: View {
    let have: Int
    let need: Int

    static let stamps = ["stamp_beetle", "stamp_brush", "stamp_column", "stamp_crown",
                         "stamp_frame", "stamp_key", "stamp_magnifier", "stamp_star"]

    var body: some View {
        Group {
            if need <= 7 {
                HStack(spacing: 6) {
                    ForEach(0..<max(0, need), id: \.self) { i in stamp(i) }
                    Spacer(minLength: 0)
                }
            } else {
                KitProgressBar(value: Double(have) / Double(max(1, need)), fill: .purple, height: 20,
                               label: "\(min(have, need))/\(need)")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(have)/\(need)"))
    }

    @ViewBuilder private func stamp(_ i: Int) -> some View {
        let earned = i < have
        let name = Self.stamps[i % Self.stamps.count]
        Group {
            if UIKitArt.has(name) {
                KitImage(name: name)
                    .grayscale(earned ? 0 : 1)
                    .opacity(earned ? 1 : 0.4)
            } else {
                Image(systemName: earned ? "seal.fill" : "seal")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(earned ? Theme.purple : Theme.inkSoft.opacity(0.5))
            }
        }
        // 7 stamps of 34 pt + gaps fit the 375-pt iPhone SE card; fewer stamps are drawn bigger.
        .frame(width: need <= 5 ? 44 : 34, height: need <= 5 ? 44 : 34)
        .shadow(color: .black.opacity(earned ? 0.3 : 0), radius: 2, x: 0, y: 2)
        .overlay(alignment: .bottomTrailing) {
            if earned { TodayCheckBadge(size: 18).offset(x: 3, y: 3) }
        }
    }
}
