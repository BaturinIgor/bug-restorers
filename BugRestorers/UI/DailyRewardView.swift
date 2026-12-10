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
                // 4 + 3: day 7 spans two cells, so the second row is full (no empty 8th slot).
                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                    GridRow {
                        ForEach(0..<4, id: \.self) { d in dayTile(d) }
                    }
                    GridRow {
                        ForEach(4..<6, id: \.self) { d in dayTile(d) }
                        dayTile(6).gridCellColumns(2)
                    }
                }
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
        if item.id == "coins" {
            CoinIcon(size: size * 1.18)
        } else if item.id == "gems" {
            GemIcon(size: size * 1.18)
        } else {
            SymbolArt(item.systemImage, art: item.art, size: size, color: item.color)
        }
    }

    @ViewBuilder private func prizeArt(_ reward: RewardBundle, size: CGFloat) -> some View {
        if let item = reward.displayItems.first {
            itemArt(item, size: size)
        } else {
            SymbolArt("gift.fill", art: "it_icon_gift", size: size, color: Theme.accent)
        }
    }

    private func dayTile(_ d: Int) -> some View {
        let today = daily.rewardCycleDay
        let reward = daily.rewardCycle[d]
        let isPast = d < today
        let isToday = d == today && daily.canClaimDailyReward
        let big = d == 6
        return Group {
            if big {
                // Day 7: the big prize, wide tile; every prize of the bundle is shown (e.g. rare pack + 5 gems),
                // not just the first one.
                VStack(spacing: 4) {
                    Text(LF("daily_reward.day", d + 1))
                        .font(Theme.font(14, .heavy))
                        .foregroundColor(isToday ? .white : Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    let items = reward.displayItems
                    HStack(spacing: items.count > 2 ? 4 : 10) {
                        if items.isEmpty {
                            prizeArt(reward, size: 30).frame(width: 44, height: 44)
                        }
                        ForEach(items) { item in
                            VStack(spacing: 1) {
                                itemArt(item, size: items.count > 2 ? 22 : 28)
                                    .frame(width: 44, height: 40)
                                    .background(
                                        RadialGradient(colors: [Color(hex: "#FFF3B0").opacity(0.95), Color(hex: "#FFC94A").opacity(0.5), .clear],
                                                       center: .center, startRadius: 2, endRadius: 26)
                                    )
                                    .juicePulse(true, amount: 0.05, period: 1.6)
                                Text(item.amount)
                                    .font(Theme.font(13, .heavy))
                                    .foregroundColor(isToday ? .white : Theme.ink)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                            }
                        }
                    }
                }
                .padding(.horizontal, 6)
            } else {
                VStack(spacing: 4) {
                    Text(LF("daily_reward.day", d + 1))
                        .font(Theme.font(12, .heavy))
                        .foregroundColor(isToday ? .white : Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    prizeArt(reward, size: 22)
                        .frame(height: 28)
                    Text(reward.displayItems.first?.amount ?? "")
                        .font(Theme.font(12, .heavy))
                        .foregroundColor(isToday ? .white : Theme.ink)
                }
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
        .overlay {
            if isPast {
                ZStack {
                    RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.35))
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(Theme.green)
                }
            }
        }
    }
}
