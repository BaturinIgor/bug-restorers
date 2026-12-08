//
//  DailyRewardView.swift
//  UI
//
//  daily_reward: 7-day cycle (day 7 = rare pack), shown automatically once a day.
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
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                    ForEach(0..<7, id: \.self) { d in
                        dayTile(d)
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

    private func dayTile(_ d: Int) -> some View {
        let today = daily.rewardCycleDay
        let reward = daily.rewardCycle[d]
        let isPast = d < today
        let isToday = d == today && daily.canClaimDailyReward
        return VStack(spacing: 4) {
            Text(LF("daily_reward.day", d + 1))
                .font(Theme.font(12, .heavy))
                .foregroundColor(isToday ? .white : Theme.ink)
            Group {
                if let item = reward.displayItems.first {
                    if item.id == "coins" {
                        CoinIcon(size: 26)
                    } else {
                        Image(systemName: item.systemImage)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(item.color)
                    }
                } else {
                    Image(systemName: "gift.fill").foregroundColor(Theme.accent)
                }
            }
            .frame(height: 28)
            Text(reward.displayItems.first?.amount ?? "")
                .font(Theme.font(12, .heavy))
                .foregroundColor(isToday ? .white : Theme.ink)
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
