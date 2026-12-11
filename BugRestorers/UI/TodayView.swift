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
//  Layout (Dec 11, "the scroll looks cheap"): the whole hub fits one screen from iPhone SE (375x667) up:
//  the 7-day calendar (4 + 3 with a double-width chest for day 7), one row of side-by-side tiles
//  (tasks / puzzle / cash desk / parcel) and one videos card (ladder strip + goal / piggy / seals mini tiles).
//  Details live in the sub-screens (daily tasks, ad ladder). A tighter "compact" layout is tried next, and
//  only when even that does not fit (huge Dynamic Type) the content falls back to a scroll view.
//

import SwiftUI

struct TodayView: View {
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            ScreenHeader(title: L("today.title"), onBack: onClose)
                .padding(.horizontal, 16)
            ViewThatFits(in: .vertical) {
                TodayHubContent(compact: false)
                TodayHubContent(compact: true)
                ScrollView { TodayHubContent(compact: true) }
            }
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .museumBackground("bg_today")
        .onAppear {
            Analytics.screen("today")
            Badges.shared.markVisited(.today)
        }
    }
}

/// The hub's sections; `compact` shrinks tiles and gaps for short screens.
struct TodayHubContent: View {
    let compact: Bool
    @ObservedObject private var gate = FeatureGate.shared
    @ObservedObject private var museum = Museum.shared
    @ObservedObject private var parcel = Parcel.shared

    var body: some View {
        VStack(spacing: compact ? 8 : 12) {
            TodayRewardCard(compact: compact)
            TodayQuickRow(compact: compact,
                          puzzle: gate.isRevealed(.dailyPuzzle),
                          cash: museum.cashUnlocked,
                          parcel: parcel.state != .none)
            if gate.isRevealed(.adLadder) {
                TodayAdsSection(compact: compact)
            }
        }
        .padding(.horizontal, compact ? 12 : 16)
        .padding(.vertical, compact ? 4 : 8)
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

// MARK: - Daily reward

/// One day of the 7-day calendar.
struct TodayDayTile: View {
    enum Phase { case claimed, today, todayClaimed, future }

    let day: Int
    let reward: RewardBundle
    let phase: Phase
    var big: Bool = false
    /// Short-screen layout: smaller art and padding.
    var compact: Bool = false

    var body: some View {
        let isToday = phase == .today || phase == .todayClaimed
        let onPurple = big && !isToday
        Group {
            if big { bigContent(onPurple: onPurple) } else { content }
        }
        .padding(.horizontal, big ? 10 : 5)
        .padding(.vertical, compact ? 4 : 6)
        .frame(maxWidth: .infinity, minHeight: compact ? 58 : 70)
        .background(TodayTileBackground(art: isToday ? "panel_gold" : (big ? "panel_purple" : "ui_reward_tile"),
                                        fallback: isToday ? Theme.gold : (big ? Theme.purple : Theme.cream)))
        .saturation(phase == .claimed ? 0.25 : 1)
        .opacity(phase == .claimed ? 0.75 : (phase == .future ? 0.9 : 1))
        .overlay(alignment: .bottomTrailing) {
            if phase == .claimed || phase == .todayClaimed {
                TodayCheckBadge(size: compact ? 20 : 22).offset(x: 4, y: 4)
            }
        }
        .shadow(color: phase == .today ? Theme.goldLight.opacity(0.95) : .clear, radius: phase == .today ? 8 : 0)
        .juicePulse(phase == .today, amount: 0.05, period: 1.4)
        .zIndex(phase == .today ? 1 : 0)
    }

    private var dayLabel: some View {
        Text(LF("daily.day", day))
            .font(Theme.display(compact ? 12 : 13))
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
        return VStack(spacing: compact ? 1 : 2) {
            dayLabel
            HStack(spacing: 4) {
                ForEach(items) { item in
                    VStack(spacing: 1) {
                        TodayRewardIcon(item: item, size: items.count > 1 ? (compact ? 18 : 20) : (compact ? 22 : 26))
                        Text(item.amount)
                            .font(Theme.display(items.count > 1 ? 11 : (compact ? 13 : 14)))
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
            .frame(width: compact ? 38 : 44, height: compact ? 38 : 44)
            .shadow(color: .black.opacity(0.35), radius: 2, x: 0, y: 2)
            VStack(alignment: .leading, spacing: compact ? 1 : 3) {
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
    var compact: Bool = false
    @ObservedObject private var daily = DailySystems.shared

    var body: some View {
        let cycle = daily.rewardCycle
        let n = min(7, cycle.count)
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            TodaySectionHeader(art: ["med_today", "it_icon_calendar"], symbol: "calendar", title: L("today.daily_reward")) {
                // Claim takes the timer's place (saves a full-width button row); the timer shows once claimed.
                if daily.canClaimDailyReward {
                    Button {
                        SoundEngine.shared.play(.click)
                        AppRouter.shared.push(.dailyReward)
                    } label: {
                        HStack(spacing: 3) {
                            if UIKitArt.has("it_icon_gift") {
                                KitImage(name: "it_icon_gift").frame(width: 20, height: 20)
                            }
                            Text(L("common.claim"))
                        }
                    }
                    .buttonStyle(TodayPillStyle(kind: .green, fontSize: 15, height: 32))
                    .fixedSize()
                    .juicePulse(true, amount: 0.05, period: 1.3)
                } else {
                    TodayTimerChip(until: daily.nextResetDate)
                        .fixedSize()
                }
            }
            if n == 7 {
                // Days 1-4, then 5, 6 and a double-width chest tile for day 7 (no empty cell).
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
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
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    ForEach(0..<n, id: \.self) { i in tile(i, cycle) }
                }
            }
        }
        .creamPanel(padding: compact ? 5 : 8)
    }

    @ViewBuilder private func tile(_ i: Int, _ cycle: [RewardBundle], big: Bool = false) -> some View {
        let p = phase(i)
        let t = TodayDayTile(day: i + 1, reward: cycle[i], phase: p, big: big, compact: compact)
        if p == .today {
            // Today's glowing tile opens the reward screen too.
            Button {
                SoundEngine.shared.play(.click)
                AppRouter.shared.push(.dailyReward)
            } label: { t }
            .buttonStyle(TodayPressStyle())
        } else {
            t
        }
    }

    private func phase(_ i: Int) -> TodayDayTile.Phase {
        let day = daily.rewardCycleDay
        if i < day { return .claimed }
        if i == day { return daily.canClaimDailyReward ? .today : .todayClaimed }
        return .future
    }
}

// MARK: - Tasks, puzzle, cash, parcel (one row of tiles)

struct TodayQuickRow: View {
    let compact: Bool
    let puzzle: Bool
    let cash: Bool
    let parcel: Bool

    var body: some View {
        HStack(spacing: compact ? 6 : 8) {
            TodayTasksTile(compact: compact)
            if puzzle { TodayPuzzleTile(compact: compact) }
            if cash { TodayCashTile(compact: compact) }
            if parcel { TodayParcelTile(compact: compact) }
        }
        .frame(height: compact ? 122 : 146)
    }
}

struct TodayTasksTile: View {
    let compact: Bool
    @ObservedObject private var daily = DailySystems.shared

    var body: some View {
        let done = daily.tasks.filter(\.isDone).count
        let claimable = daily.unclaimedDoneTasks
        let total = daily.tasks.count
        TodayQuickTile(panel: "ui_reward_tile", art: ["med_tasks"], symbol: "checklist", title: L("today.tasks"),
                       badge: claimable > 0 ? .count(claimable) : .none, compact: compact, pulse: claimable > 0,
                       accessibility: LF("today.tasks_progress", done, total),
                       action: { AppRouter.shared.push(.dailyTasks) }) {
            KitProgressBar(value: total > 0 ? Double(done) / Double(total) : 0, fill: .green, height: compact ? 18 : 20,
                           label: "\(done)/\(total)")
        }
    }
}

struct TodayPuzzleTile: View {
    let compact: Bool
    @ObservedObject private var daily = DailySystems.shared

    var body: some View {
        let isNew = daily.todayPuzzleResult == nil
        TodayQuickTile(panel: "panel_blue", fallback: Theme.blue, onDark: true, art: ["medal_puzzle"],
                       symbol: "puzzlepiece.fill", title: L("daily.title"), badge: isNew ? .dot : .none,
                       compact: compact, accessibility: isNew ? L("today.puzzle_new") : L("today.puzzle_done"),
                       action: { AppRouter.shared.push(.dailyPuzzle) }) {
            if isNew {
                TodayPillLabel(kind: .green, fontSize: 13, height: compact ? 26 : 30, fullWidth: true) {
                    SymbolArt("play.fill", art: "ic_play", size: 13, color: .white)
                }
            } else {
                TodayCheckBadge(size: compact ? 24 : 28)
            }
        }
    }
}

struct TodayCashTile: View {
    let compact: Bool
    @ObservedObject private var museum = Museum.shared

    var body: some View {
        TodayQuickTile(panel: "panel_gold", fallback: Theme.gold, art: ["med_piggy", "it_piggy_ladybug"],
                       symbol: "banknote.fill", title: L("museum.cash"), compact: compact,
                       pulse: museum.cash >= museum.cashCap && museum.cash > 0,
                       accessibility: "\(museum.cash)/\(museum.cashCap)",
                       action: { collect() }) {
            VStack(spacing: 4) {
                KitProgressBar(value: Double(museum.cash) / Double(max(1, museum.cashCap)), fill: .gold, height: 14)
                TodayPillLabel(kind: .green, fontSize: 13, height: compact ? 26 : 30, fullWidth: true) {
                    CoinIcon(size: 14)
                    Text("\(museum.cash)").monospacedDigit()
                }
                .opacity(museum.cash == 0 ? 0.5 : 1)
            }
        }
        .disabled(museum.cash == 0)
    }

    private func collect() {
        let got = museum.collectCash()
        if got > 0 {
            SoundEngine.shared.play(.coin)
            Haptics.shared.success()
        }
    }
}

struct TodayParcelTile: View {
    let compact: Bool
    @ObservedObject private var parcel = Parcel.shared

    var body: some View {
        let ready = parcel.state == .ready
        TodayQuickTile(panel: "panel_purple", fallback: Theme.purple, onDark: true,
                       art: parcel.state == .claimed ? ["ui_gift_open", "ui_gift"] : ["ui_gift", "it_icon_gift"],
                       symbol: "shippingbox.fill", title: L("parcel.title"), badge: ready ? .dot : .none,
                       compact: compact, pulse: ready, accessibility: statusText,
                       action: ready ? { claim() } : nil) {
            status
        }
    }

    private func claim() {
        if parcel.claim() != nil {
            SoundEngine.shared.play(.packOpen)
            Haptics.shared.success()
            if Economy.shared.totalPendingPacks > 0 { AppRouter.shared.push(.packOpen) }
        }
    }

    private var statusText: String? {
        switch parcel.state {
        case .waiting: return L("parcel.arrives")
        case .ready: return L("parcel.ready")
        case .claimed: return L("parcel.opened")
        case .none: return nil
        }
    }

    @ViewBuilder private var status: some View {
        switch parcel.state {
        case .waiting(let readyAt):
            TodayTimerChip(until: readyAt, fontSize: 11)
        case .ready:
            TodayPillLabel(kind: .green, fontSize: 13, height: compact ? 26 : 30, fullWidth: true) {
                Text(L("common.claim"))
            }
        case .claimed:
            TodayCheckBadge(size: compact ? 24 : 28)
        case .none:
            EmptyView()
        }
    }
}

// MARK: - Ads

/// Ad features: ladder strip, then daily goal / video piggy / week seals side by side - caps in plain numbers.
struct TodayAdsSection: View {
    var compact: Bool = false
    @ObservedObject private var daily = DailySystems.shared
    @ObservedObject private var ads = AdsService.shared

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            TodaySectionHeader(art: ["it_icon_ad_clapper", "medal_play"], symbol: "play.tv.fill", title: L("today.videos"),
                               tint: Theme.blue) {
                // Hard daily cap always visible (doc 09 4); the voluntary ladder cap is on the ladder strip.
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
            HStack(spacing: 6) {
                goalTile
                chestTile
                weekTile
            }
            .frame(height: compact ? 104 : 124)
        }
        .creamPanel(padding: compact ? 5 : 8)
    }

    /// Small blue "watch" pill with the clapper art.
    private func watchButton(_ placement: AdPlacement) -> some View {
        Button {
            ads.showRewarded(placement) { ok in if ok { Haptics.shared.success() } }
        } label: {
            SymbolArt("play.rectangle.fill", art: "it_icon_ad_clapper", size: 18, color: .white)
        }
        .buttonStyle(TodayPillStyle(kind: .blue, height: compact ? 28 : 32, fullWidth: true))
        .disabled(!ads.rewardedReady)
        .opacity(ads.rewardedReady ? 1 : 0.55)
    }

    private func claimButton(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(TodayPillStyle(kind: .green, fontSize: 13, height: compact ? 28 : 32, fullWidth: true))
    }

    // Ladder: blue glossy strip, clapper, "N more to the next reward" and the next reward's icon.
    private var ladderCard: some View {
        Button {
            SoundEngine.shared.play(.click)
            AppRouter.shared.push(.adLadder)
        } label: {
            HStack(spacing: 8) {
                TodayArtIcon(art: ["it_icon_ad_clapper"], symbol: "stairs", tint: Theme.blueDark, size: compact ? 34 : 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text(L("ladder.title"))
                        .font(Theme.heading(compact ? 15 : 17))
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
                    .font(Theme.font(compact ? 11 : 12, .heavy))
                    .foregroundColor(.white.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                nextRewardBubble
                TodayChevron()
            }
            .contentShape(Rectangle())
            .padding(.horizontal, 10)
            .padding(.vertical, compact ? 6 : 8)
            .background(TodayTileBackground(art: "panel_blue", fallback: Theme.blue))
        }
        .buttonStyle(TodayPressStyle())
    }

    private var nextRewardBubble: some View {
        let item = daily.nextLadderStep?.reward.displayItems.first
        let claimable = daily.claimableLadderSteps.count
        let size: CGFloat = compact ? 36 : 42
        return ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color.white, Theme.cream], center: .center, startRadius: 2, endRadius: 24))
                .overlay(Circle().strokeBorder(Theme.goldFrameGradient, lineWidth: 2.5))
            if let item {
                TodayRewardIcon(item: item, size: size * 0.6)
            } else {
                TodayCheckBadge(size: size * 0.6)
            }
        }
        .frame(width: size, height: size)
        .overlay(alignment: .topTrailing) {
            BadgeMark(value: claimable == 0 ? .none : .count(claimable)).offset(x: 6, y: -4)
        }
        .juicePulse(claimable > 0, amount: 0.06, period: 1.3)
    }

    // Daily goal: chest + bar + claim / watch.
    private var goalTile: some View {
        let g = daily.adGoal
        let ready = g.watched >= g.target && !g.claimed
        return TodayMiniTile(art: [g.claimed ? "ui_chest_gold_open" : "ui_chest_gold", "ui_chest_gold"],
                             symbol: "shippingbox.fill", title: L("today.ad_goal"), compact: compact, pulse: ready) {
            KitProgressBar(value: Double(g.watched) / Double(max(1, g.target)), fill: .green, height: compact ? 16 : 18,
                           label: "\(min(g.watched, g.target))/\(g.target)")
        } action: {
            if g.claimed {
                TodayCheckBadge(size: 24)
            } else if g.watched >= g.target {
                claimButton(L("common.claim")) {
                    if daily.claimAdGoal() != nil {
                        SoundEngine.shared.play(.packOpen)
                        Haptics.shared.success()
                        if Economy.shared.totalPendingPacks > 0 { AppRouter.shared.push(.packOpen) }
                    }
                }
            } else if ads.canOfferRewarded(.adGoal) {
                watchButton(.adGoal)
            } else {
                Color.clear
            }
        }
    }

    // Video piggy bank: ladybug piggy + coin bar + open / watch.
    private var chestTile: some View {
        let have = daily.adChestSeals
        let need = daily.adChestTarget
        return TodayMiniTile(art: ["it_piggy_ladybug", "med_piggy"], symbol: "shippingbox.circle.fill",
                             title: L("today.ad_chest"), tint: Color(hex: "#FFF3D6"), compact: compact,
                             pulse: daily.canOpenAdChest) {
            KitProgressBar(value: Double(have) / Double(max(1, need)), fill: .gold, height: compact ? 16 : 18,
                           label: "\(min(have, need))/\(need)")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("\(have)/\(need)"))
        } action: {
            if daily.canOpenAdChest {
                claimButton(L("today.open")) {
                    if daily.openAdChest() != nil {
                        SoundEngine.shared.play(.packOpen)
                        Haptics.shared.success()
                        if Economy.shared.totalPendingPacks > 0 { AppRouter.shared.push(.packOpen) }
                    }
                }
            } else if ads.canOfferRewarded(.adChest) {
                watchButton(.adChest)
            } else {
                Color.clear
            }
        }
    }

    // Week seals: painted stamps (grey until earned) and the count.
    private var weekTile: some View {
        let have = daily.weekSeals
        let need = daily.weekSealsTarget
        return TodayMiniTile(art: ["stamp_star", "medal_stars"], symbol: "seal.fill", title: L("today.week_seals"),
                             tint: Color(hex: "#F1E6FA"), compact: compact, pulse: false) {
            TodayStampsRow(have: have, need: need, compact: true)
        } action: {
            Text("\(min(have, need))/\(need)")
                .font(Theme.display(compact ? 16 : 18))
                .foregroundColor(Theme.purple)
                .monospacedDigit()
                .lineLimit(1)
        }
    }
}

struct TodayStampsRow: View {
    let have: Int
    let need: Int
    /// Mini tile (about 100 pt wide): up to 4 small stamps, else a bar.
    var compact: Bool = false

    static let stamps = ["stamp_beetle", "stamp_brush", "stamp_column", "stamp_crown",
                         "stamp_frame", "stamp_key", "stamp_magnifier", "stamp_star"]

    var body: some View {
        Group {
            if need <= (compact ? 4 : 7) {
                HStack(spacing: compact ? 2 : 6) {
                    if compact { Spacer(minLength: 0) }
                    ForEach(0..<max(0, need), id: \.self) { i in stamp(i) }
                    Spacer(minLength: 0)
                }
            } else {
                KitProgressBar(value: Double(have) / Double(max(1, need)), fill: .purple, height: compact ? 16 : 20,
                               label: "\(min(have, need))/\(need)")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(have)/\(need)"))
    }

    private var side: CGFloat {
        if compact { return need <= 3 ? 26 : 21 }
        return need <= 5 ? 44 : 34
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
                    .font(.system(size: side * 0.75, weight: .bold))
                    .foregroundColor(earned ? Theme.purple : Theme.inkSoft.opacity(0.5))
            }
        }
        // 7 stamps of 34 pt + gaps fit the 375-pt iPhone SE card; fewer stamps are drawn bigger.
        .frame(width: side, height: side)
        .shadow(color: .black.opacity(earned ? 0.3 : 0), radius: 2, x: 0, y: 2)
        .overlay(alignment: .bottomTrailing) {
            if earned { TodayCheckBadge(size: compact ? 12 : 18).offset(x: 3, y: 3) }
        }
    }
}
