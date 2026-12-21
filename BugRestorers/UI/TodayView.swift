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
//  Spacing (Dec 11, owner on build 76 "everything is pressed to the edges"; rules in docs/15-ui-ux-lessons.md):
//  20 pt screen margins, content inset past every painted rim (measured from the PNGs), one 4/8/12/16/24
//  spacing scale, tiles sized to their content (no half-empty tiles), day 7 as the calendar's hero.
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
            // iPad: one centred column (docs/15: content ≤ 560 pt); phones: centred between header and bottom
            // so spare height on tall phones is split evenly instead of pooling under the last card.
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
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
    @ObservedObject private var daily = DailySystems.shared

    /// Round 14: one pulse per screen. The first claimable thing in reading order is the hub's hero; every
    /// other ready tile keeps its static badge / highlight.
    private var hero: TodayHero? {
        let ads = gate.isRevealed(.adLadder)
        let goal = daily.adGoal
        return TodayHero.pick(reward: daily.canClaimDailyReward,
                              tasks: daily.unclaimedDoneTasks > 0,
                              parcel: parcel.state == .ready,
                              cash: museum.cashUnlocked && museum.cash >= museum.cashCap && museum.cash > 0,
                              ladder: ads && !daily.claimableLadderSteps.isEmpty,
                              adGoal: ads && goal.watched >= goal.target && !goal.claimed,
                              adChest: ads && daily.canOpenAdChest)
    }

    var body: some View {
        // Spacing scale (docs/15): 12 pt between cards, growing to 28 pt when the screen has room;
        // 20 pt screen margins (16 in the compact layout) so no card touches the screen edge.
        VStack(spacing: 0) {
            TodayRewardCard(compact: compact)
            TodayGap(compact: compact)
            TodayQuickRow(compact: compact,
                          puzzle: gate.isRevealed(.dailyPuzzle),
                          cash: museum.cashUnlocked,
                          parcel: parcel.state != .none)
            if gate.isRevealed(.adLadder) {
                // Room for the caps chip that sits on the videos panel's top rim.
                TodayGap(compact: compact, minimum: 14)
                TodayAdsSection(compact: compact)
            }
        }
        .padding(.horizontal, compact ? 16 : 20)
        .padding(.vertical, compact ? 4 : 8)
        .environment(\.todayHero, hero)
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
            PaintedGlyph(systemName: symbol)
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
    var iconSize: CGFloat = 38
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 8) {
            TodayArtIcon(art: art, symbol: symbol, tint: tint, size: iconSize)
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
        if UIKitArt.has("ui_arrow_small") {
            KitArrow(direction: .forward, size: 24)
                .frame(width: 26, height: 26)
                .shadow(color: .black.opacity(0.25), radius: 1, x: 0, y: 1)
        } else {
            Image(systemName: "chevron.forward")
                .font(.system(size: 13, weight: .heavy))
                .foregroundColor(.white)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Theme.goldGradient))
                .overlay(Circle().strokeBorder(Theme.goldDark, lineWidth: 1.5))
                .shadow(color: .black.opacity(0.25), radius: 1, x: 0, y: 1)
        }
    }
}

/// Glossy UIArt panel (panel_gold / panel_purple / ui_reward_tile...) as a tile background; rounded fill fallback.
struct TodayTileBackground: View {
    let art: String
    var fallback: Color = Theme.cream
    /// Source px per pt for ui_reward_tile. Default 3.2 (rim 15 pt) keeps other screens as they were;
    /// the Today hub and the ad ladder pass `TodayTileBackground.thinRim` (rim 11 pt) for more room inside.
    var rewardTileScale: CGFloat = 3.2
    static let thinRim: CGFloat = 4.4

    var body: some View {
        if UIKitArt.has(art) {
            if art == "ui_reward_tile" {
                // Border 47 px of 256 (measured): scale 4.4 -> 11 pt, so a tile's content clears it with an 11-14 pt inset.
                SlicedArt(name: art, caps: EdgeInsets(top: 64, leading: 64, bottom: 64, trailing: 64), scale: rewardTileScale)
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
            PaintedGlyph(systemName: "checkmark.circle.fill")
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
            RewardIcon(item: item, size: size)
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
        // Inside the painted rim (11 pt): the day label sits on the cream, never on the frame (docs/15 #2).
        .padding(.horizontal, big ? 12 : 9)
        .padding(.vertical, compact ? 8 : 11)
        .frame(maxWidth: .infinity, minHeight: compact ? 64 : 76)
        .background(TodayTileBackground(art: isToday ? "panel_gold" : (big ? "panel_purple" : "ui_reward_tile"),
                                        fallback: isToday ? Theme.gold : (big ? Theme.purple : Theme.cream),
                                        rewardTileScale: TodayTileBackground.thinRim))
        // Round 14: claimed days keep their colour (a grey coin read as a silver one), only lighter.
        .saturation(phase == .claimed ? 0.8 : 1)
        .opacity(phase == .claimed ? 0.7 : (phase == .future ? 0.9 : 1))
        .overlay(alignment: .bottomTrailing) {
            if phase == .claimed || phase == .todayClaimed {
                TodayCheckBadge(size: compact ? 20 : 22).offset(x: 3, y: 3)
            }
        }
        // Today's tile glows; the pulse belongs to the "Claim" pill alone (one pulse per screen).
        .shadow(color: phase == .today ? Theme.goldLight.opacity(0.95) : .clear, radius: phase == .today ? 8 : 0)
        .zIndex(phase == .today ? 1 : 0)
    }

    private var dayLabel: some View {
        Text(LF("daily.day", day))
            .font(Theme.display(compact ? 12 : 13))
            .foregroundColor(textColor)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private var textColor: Color {
        if phase == .today || phase == .todayClaimed { return Theme.ink }
        return big ? .white : Theme.ink
    }

    private var content: some View {
        let items = Array(reward.displayItems.prefix(2))
        return VStack(spacing: compact ? 1 : 4) {
            dayLabel
            HStack(spacing: 4) {
                ForEach(items) { item in
                    VStack(spacing: 1) {
                        TodayRewardIcon(item: item, size: items.count > 1 ? (compact ? 18 : 20) : (compact ? 20 : 26))
                        Text(item.amount)
                            .font(Theme.display(items.count > 1 ? 12 : (compact ? 13 : 14)))
                            .foregroundColor(textColor)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
            }
        }
    }

    /// Day 7, the calendar's hero: chest on the left, the label over one row of equal reward cells
    /// (icon over amount, like every other day) - the three items no longer stack into a cramped column.
    /// Too narrow for chest + cells (tiny screens, long amounts): the cells alone, the chest moves behind them.
    private func bigContent(onPurple: Bool) -> some View {
        let items = Array(reward.displayItems.prefix(3))
        let color = onPurple ? Color.white : Theme.ink
        // Widest first: big chest (Pro Max, iPad), smaller chest (iPhone SE: 115 pt inside the tile), cells only.
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                chest(size: compact ? 42 : 48)
                bigColumn(items, color: color, onPurple: onPurple)
            }
            HStack(spacing: 5) {
                chest(size: compact ? 34 : 38)
                bigColumn(items, color: color, onPurple: onPurple)
            }
            bigColumn(items, color: color, onPurple: onPurple)
                .background(chest(size: compact ? 40 : 46).opacity(0.35))
        }
    }

    private func chest(size: CGFloat) -> some View {
        Group {
            if UIKitArt.has("ui_chest_gold") {
                KitImage(name: phase == .claimed || phase == .todayClaimed ? "ui_chest_gold_open" : "ui_chest_gold")
            } else {
                PaintedGlyph(systemName: "shippingbox.fill")
                    .font(.system(size: size * 0.68, weight: .bold))
                    .foregroundColor(Theme.goldLight)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.35), radius: 2, x: 0, y: 2)
    }

    private func bigColumn(_ items: [RewardItem], color: Color, onPurple: Bool) -> some View {
        VStack(spacing: compact ? 2 : 4) {
            dayLabel
                .shadow(color: onPurple ? Color(hex: "#3B1D5A") : .clear, radius: 0, x: 0, y: 1)
            HStack(alignment: .top, spacing: 3) {
                ForEach(items) { item in
                    VStack(spacing: 1) {
                        TodayRewardIcon(item: item, size: compact ? 18 : 20)
                        Text(item.amount)
                            .font(Theme.display(12))
                            .foregroundColor(color)
                            .shadow(color: onPurple ? Color(hex: "#3B1D5A") : .clear, radius: 0, x: 0, y: 1)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}


struct TodayRewardCard: View {
    var compact: Bool = false
    @ObservedObject private var daily = DailySystems.shared
    @Environment(\.todayHero) private var hero

    var body: some View {
        let cycle = daily.rewardCycle
        let n = min(7, cycle.count)
        VStack(alignment: .leading, spacing: compact ? 8 : 12) {
            TodaySectionHeader(art: ["med_today", "it_icon_calendar"], symbol: "calendar", title: L("today.daily_reward"),
                               iconSize: compact ? 32 : 38) {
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
                    .claimPulse(hero == .reward, amount: 0.05)
                } else {
                    TodayTimerChip(until: daily.nextResetDate)
                        .fixedSize()
                }
            }
            if n == 7 {
                // Days 1-4, then 5, 6 and a double-width chest tile for day 7 (no empty cell).
                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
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
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                    ForEach(0..<n, id: \.self) { i in tile(i, cycle) }
                }
            }
        }
        // ui_panel_small rim is 17 pt (37 px / 2.2, measured): 15-18 + 6 pt keeps content off the wood (docs/15 #2).
        .creamPanel(padding: compact ? 13 : 18)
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
            // Round 14: a tap or a hold on any other day says what its prize is.
            t.rewardTip(bundle: cycle[i])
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
        // Height from the content (no fixed 146 pt with an empty middle): every tile takes the tallest one's height.
        HStack(spacing: 8) {
            TodayTasksTile(compact: compact)
            if puzzle { TodayPuzzleTile(compact: compact) }
            if cash { TodayCashTile(compact: compact) }
            if parcel { TodayParcelTile(compact: compact) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct TodayTasksTile: View {
    let compact: Bool
    @ObservedObject private var daily = DailySystems.shared
    @Environment(\.todayHero) private var hero

    var body: some View {
        let done = daily.tasks.filter(\.isDone).count
        let claimable = daily.unclaimedDoneTasks
        let total = daily.tasks.count
        TodayQuickTile(panel: "ui_reward_tile", art: ["med_tasks"], symbol: "checklist", title: L("today.tasks"),
                       badge: claimable > 0 ? .count(claimable) : .none, compact: compact, pulse: hero == .tasks,
                       accessibility: LF("today.tasks_progress", done, total),
                       action: { AppRouter.shared.push(.dailyTasks) }) {
            KitProgressBar(value: total > 0 ? Double(done) / Double(total) : 0, fill: .green, height: compact ? 22 : 24,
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
    @Environment(\.todayHero) private var hero

    var body: some View {
        TodayQuickTile(panel: "panel_gold", fallback: Theme.gold, art: ["med_piggy", "it_piggy_ladybug"],
                       symbol: "banknote.fill", title: L("museum.cash"), compact: compact,
                       pulse: hero == .cash,
                       accessibility: "\(museum.cash)/\(museum.cashCap)",
                       action: { collect() }) {
            VStack(spacing: 4) {
                KitProgressBar(value: Double(museum.cash) / Double(max(1, museum.cashCap)), fill: .gold, height: compact ? 10 : 14)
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
    @Environment(\.todayHero) private var hero

    var body: some View {
        let ready = parcel.state == .ready
        TodayQuickTile(panel: "panel_purple", fallback: Theme.purple, onDark: true,
                       art: parcel.state == .claimed ? ["ui_gift_open", "ui_gift"] : ["ui_gift", "it_icon_gift"],
                       symbol: "shippingbox.fill", title: L("parcel.title"), badge: ready ? .dot : .none,
                       compact: compact, pulse: hero == .parcel, accessibility: statusText,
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
    @Environment(\.todayHero) private var hero

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 12) {
            ladderCard
            // Height from the content, every well as tall as the tallest (no half-empty wells, docs/15 #5).
            HStack(spacing: 8) {
                goalTile
                chestTile
                weekTile
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        // ui_panel_small rim is 17 pt (37 px / 2.2, measured): 13-18 + 6 pt keeps content off the wood (docs/15 #2).
        .creamPanel(padding: compact ? 13 : 18)
        // No separate "Videos" title row (the ladder strip already says "Watch and earn", docs/15 #10): the hard
        // daily cap (doc 09 4, always visible) rides on the panel's top rim like a label tab.
        .overlay(alignment: .topTrailing) {
            TodayChip {
                SymbolArt("play.rectangle.fill", art: "it_icon_ad_clapper", size: 14, color: .white)
                Text(LF("ads.left_today", ads.rewardedLeftToday))
                    .font(Theme.display(12))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .fixedSize()
            .padding(.trailing, 28)
            .offset(y: -13)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(L("today.videos")))
    }

    /// Small blue "watch" pill with the clapper art.
    private func watchButton(_ placement: AdPlacement) -> some View {
        Button {
            ads.showRewarded(placement) { ok in if ok { Haptics.shared.success() } }
        } label: {
            SymbolArt("play.rectangle.fill", art: "it_icon_ad_clapper", size: 18, color: .white)
        }
        .buttonStyle(TodayPillStyle(kind: .blue, height: compact ? 28 : 30, fullWidth: true))
        .disabled(!ads.rewardedReady)
        .opacity(ads.rewardedReady ? 1 : 0.55)
    }

    /// The same pill, grey and inert, when no video can be offered now: the slot keeps its button
    /// (docs/15 #7: a missing button reads as a bug, a grey one as "not now").
    private var idleWatchPill: some View {
        TodayPillLabel(kind: .blue, fontSize: 14, height: compact ? 28 : 30, fullWidth: true) {
            SymbolArt("play.rectangle.fill", art: "it_icon_ad_clapper", size: 18, color: .white)
        }
        .saturation(0)
        .opacity(0.5)
        .accessibilityHidden(true)
    }

    private func claimButton(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(TodayPillStyle(kind: .green, fontSize: 13, height: compact ? 28 : 30, fullWidth: true))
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
            // Clear of the blue panel's rim (11 pt): 14 pt sides, 10-12 pt top / bottom.
            .padding(.horizontal, 14)
            .padding(.vertical, compact ? 8 : 12)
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
        .claimPulse(hero == .ladder, amount: 0.06)
    }

    // Daily goal: chest + bar + claim / watch.
    private var goalTile: some View {
        let g = daily.adGoal
        let ready = g.watched >= g.target && !g.claimed
        return TodayMiniTile(art: [g.claimed ? "ui_chest_gold_open" : "ui_chest_gold", "ui_chest_gold"],
                             symbol: "shippingbox.fill", title: L("today.ad_goal"), compact: compact,
                             pulse: ready && hero == .adGoal) {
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
                idleWatchPill
            }
        }
    }

    // Video piggy bank: ladybug piggy + coin bar + open / watch.
    private var chestTile: some View {
        let have = daily.adChestSeals
        let need = daily.adChestTarget
        return TodayMiniTile(art: ["it_piggy_ladybug", "med_piggy"], symbol: "shippingbox.circle.fill",
                             title: L("today.ad_chest"), tint: Color(hex: "#FFF3D6"), compact: compact,
                             pulse: hero == .adChest) {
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
                idleWatchPill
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
            // The count in the action row's slot, on a soft purple pill like the neighbours' buttons.
            Text("\(min(have, need))/\(need)")
                .font(Theme.display(compact ? 15 : 16))
                .foregroundColor(Theme.purple)
                .monospacedDigit()
                .lineLimit(1)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Capsule().fill(Theme.purple.opacity(0.12)))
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
        if compact { return need <= 3 ? 24 : 18 }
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
                PaintedGlyph(systemName: earned ? "seal.fill" : "seal")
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
