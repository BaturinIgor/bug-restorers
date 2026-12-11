//
//  DailyRewardView.swift
//  UI
//
//  daily_reward: 7-day cycle (day 7 = rare pack + gems, all prizes shown on the wide tile), shown automatically once a day.
//  Game feel (docs/08-game-feel.md 6): today's tile wobbles while it can be claimed; claiming flashes
//  the tile and bursts sparks and confetti.
//

import SwiftUI

struct DailyRewardView: View {
    let onClose: () -> Void
    @ObservedObject private var daily = DailySystems.shared
    @State private var claimed: RewardBundle?
    @State private var burst = 0
    @State private var claimedDay = -1
    @State private var tileFlash: Double = 0

    var body: some View {
        Popup(title: L("daily_reward.title"), onClose: onClose) {
            VStack(spacing: 14) {
                // 4 + 3: day 7 spans two columns, so the second row is full (no empty 8th slot).
                // Nested HStacks of flexible tiles instead of a Grid: every column has the same width
                // ((W - 3 * 8) / 4 in both rows) and no tile can push the popup wider than the screen.
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(0..<4, id: \.self) { d in dayTile(d) }
                    }
                    HStack(spacing: 8) {
                        HStack(spacing: 8) {
                            ForEach(4..<6, id: \.self) { d in dayTile(d) }
                        }
                        .frame(maxWidth: .infinity)
                        dayTile(6)
                    }
                }
                .frame(maxWidth: .infinity)
                if claimed == nil && daily.canFreezeStreak {
                    // Missed exactly one day: keep the streak for gems (gem sink, docs/09).
                    VStack(spacing: 6) {
                        Text(L("daily_reward.freeze.title"))
                            .font(Theme.font(16, .heavy))
                            .foregroundColor(Theme.ink)
                        Text(LF("daily_reward.freeze.body", daily.loginStreak, DailySystems.streakFreezeGems))
                            .font(Theme.font(13, .bold))
                            .foregroundColor(Theme.inkSoft)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        PrimaryButton(LF("daily_reward.freeze.button", DailySystems.streakFreezeGems), kind: .blue, fontSize: 17) {
                            if daily.freezeStreak() { Haptics.shared.success() }
                        }
                    }
                }
                Text(LF("daily_reward.streak", daily.loginStreak))
                    .font(Theme.font(14, .bold))
                    .foregroundColor(Theme.inkSoft)
                if let claimed {
                    RewardRow(reward: claimed, iconSize: 24)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                    PrimaryButton(L("common.great"), kind: .green, fullWidth: true) {
                        if claimed.packs.values.reduce(0, +) > 0 {
                            AppRouter.shared.replace(.dailyReward, with: .packOpen)
                        } else {
                            onClose()
                        }
                    }
                } else if daily.canClaimDailyReward {
                    PrimaryButton(L("common.claim"), systemImage: "gift.fill", kind: .green, fullWidth: true) {
                        let day = daily.rewardCycleDay
                        if let r = daily.claimDailyReward() {
                            SoundEngine.shared.play(.coin)
                            SoundEngine.shared.play(.sparkle)
                            Haptics.shared.success()
                            claimedDay = day
                            burst += 1
                            tileFlash = 0.8
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                                withAnimation(.easeOut(duration: 0.5)) { tileFlash = 0 }
                            }
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { claimed = r }
                        }
                    }
                } else {
                    TimerLabel(until: daily.nextResetDate, prefix: L("daily_reward.next"), color: Theme.ink)
                }
            }
        }
        .onAppear { Analytics.screen("daily_reward") }
    }

    @ViewBuilder private func itemArt(_ item: RewardItem, size: CGFloat) -> some View {
        RewardIcon(item: item, size: size * 1.18)
    }

    @ViewBuilder private func prizeArt(_ reward: RewardBundle, size: CGFloat) -> some View {
        if let item = reward.displayItems.first {
            itemArt(item, size: size)
        } else {
            SymbolArt("gift.fill", art: "it_icon_gift", size: size, color: Theme.accent)
        }
    }

    /// Day 7 (review 11): one big painted chest instead of 4 tiny icons; a tap on it lists what is inside
    /// (InfoTip), so nothing is drawn below 12 pt and nothing overlaps the chest.
    private func bigPrize(_ reward: RewardBundle, isToday: Bool) -> some View {
        Group {
            if UIKitArt.has("ui_chest_gold") {
                KitImage(name: "ui_chest_gold")
            } else {
                prizeArt(reward, size: 44)
            }
        }
        .frame(width: 58, height: 52)
        .background(SoftGlow().frame(width: 84, height: 84))
        .juicePulse(true, amount: 0.05, period: 1.6)
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(Theme.accentDark)
                .background(Circle().fill(Color.white))
                .offset(x: 6, y: 2)
                .accessibilityHidden(true)
        }
        .infoTip(Self.contentsText(reward), title: LF("daily_reward.day", 7), id: "daily_day7")
    }

    /// "300 монет · Редкий набор x1 · Сеть x1 · 5 кристаллов": every prize of the bundle, one per part.
    private static func contentsText(_ reward: RewardBundle) -> String {
        var parts: [String] = []
        if reward.coins > 0 { parts.append("\(CoinLabel.grouped(reward.coins)) \(L("gh.coins_short"))") }
        for p in PackType.allCases where reward.packCount(p) > 0 {
            parts.append("\(p.displayName) x\(reward.packCount(p))")
        }
        for b in BoosterID.allCases where reward.boosterCount(b) > 0 {
            parts.append("\(b.displayName) x\(reward.boosterCount(b))")
        }
        if reward.gems > 0 { parts.append("\(CoinLabel.grouped(reward.gems)) \(L("gh.gems_short"))") }
        if reward.stars + reward.blestki > 0 {
            parts.append("\(reward.stars + reward.blestki) \(L("gh.blestki_short"))")
        }
        // Anything else (lives, jars, cards...) by its shown amount, so the list is never shorter than the bundle.
        let named: Set<String> = ["coins", "gems", "stars"]
        for item in reward.displayItems where !named.contains(item.id)
            && !item.id.hasPrefix("pack_") && !(item.id.hasPrefix("booster_") && item.id != "booster_random") {
            parts.append(PaintedRewardText.amount(item, in: reward))
        }
        return parts.joined(separator: " · ")
    }

    private func dayTile(_ d: Int) -> some View {
        let today = daily.rewardCycleDay
        let reward = daily.rewardCycle[d]
        let isPast = d < today
        let isToday = d == today && daily.canClaimDailyReward
        let big = d == 6
        return Group {
            if big {
                // Day 7: the big prize, wide tile; every prize of the bundle is listed next to the chest
                // (e.g. coins + jar + rare pack + gems), not just the first one.
                VStack(spacing: 4) {
                    Text(LF("daily_reward.day", d + 1))
                        .font(Theme.font(14, .heavy))
                        .foregroundColor(isToday ? .white : Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    bigPrize(reward, isToday: isToday)
                }
                .padding(.horizontal, 5)
            } else {
                VStack(spacing: 4) {
                    Text(LF("daily_reward.day", d + 1))
                        .font(Theme.font(12, .heavy))
                        .foregroundColor(isToday ? .white : Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    // Past days: the prize stays visible but dimmed; the tick sits in the tile's corner.
                    prizeArt(reward, size: 24)
                        .frame(height: 30)
                        .saturation(isPast ? 0.25 : 1)
                        .opacity(isPast ? 0.55 : 1)
                    Text(reward.displayItems.first.map { PaintedRewardText.amount($0, in: reward) } ?? "")
                        .font(Theme.font(12, .heavy))
                        .foregroundColor(isToday ? .white : Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .opacity(isPast ? 0.6 : 1)
                }
                .padding(.horizontal, 3)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 82)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(isToday ? AnyShapeStyle(LinearGradient(colors: [Theme.accent, Theme.accentDark], startPoint: .top, endPoint: .bottom))
                  : (d == 6 ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.creamDark))))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(isToday ? Theme.goldLight : Theme.goldDark.opacity(0.4), lineWidth: isToday ? 3 : 1))
        .juiceWobble(isToday, angle: 5, period: 2.4)
        .overlay(RoundedRectangle(cornerRadius: 12).fill(Color.white).opacity(d == claimedDay ? tileFlash : 0)
            .allowsHitTesting(false))
        .overlay(SparkBurst(trigger: d == claimedDay ? burst : 0, count: 30, speed: 260, confetti: true))
        .zIndex(d == claimedDay ? 1 : 0)
        .overlay(alignment: .topTrailing) {
            if isPast {
                TodayCheckBadge(size: 22)
                    .offset(x: 5, y: -5)
                    .allowsHitTesting(false)
            }
        }
    }
}
