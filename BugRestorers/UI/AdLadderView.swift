//
//  AdLadderView.swift
//  UI
//
//  ad_ladder "Watch and earn": daily rewarded-video ladder (steps from RC `ad_ladder`, fallback 1/3/5/8/12
//  videos), daily cap, claim reached steps. Resets at local midnight. Tapping a non-obvious reward
//  (random booster "?", goal chest, week seal) shows a short explanation.
//

import SwiftUI

struct AdLadderView: View {
    let onClose: () -> Void
    @ObservedObject private var daily = DailySystems.shared
    @ObservedObject private var ads = AdsService.shared

    var body: some View {
        Popup(title: L("ladder.title"), onClose: onClose) {
            VStack(spacing: 12) {
                // Two lines (watched / reset timer): side by side both truncated in ru/de.
                VStack(spacing: 4) {
                    HStack(spacing: 6) {
                        SymbolArt("play.tv.fill", art: "it_icon_ad_clapper", size: 22, color: Theme.blue)
                        Text(LF("ladder.watched", daily.adsWatchedToday))
                            .font(Theme.display(16))
                            .foregroundColor(Theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                    }
                    TimerLabel(until: daily.nextResetDate, prefix: L("ladder.resets"), font: Theme.font(13, .bold), color: Theme.inkSoft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity)
                // The default 5 steps fit without scrolling; a long remote-config ladder still scrolls.
                ViewThatFits(in: .vertical) {
                    steps
                    ScrollView { steps }.frame(maxHeight: 360)
                }

                if ads.canOfferRewarded(.adLadder) {
                    PrimaryButton(L("ladder.watch"), systemImage: "play.rectangle.fill", art: "it_icon_ad_clapper", kind: .blue,
                                  fullWidth: true) {
                        ads.showRewarded(.adLadder) { ok in
                            if ok { Haptics.shared.success() }
                        }
                    }
                    .disabled(!ads.rewardedReady)
                    .onAppear { ads.rewardedOfferShown(.adLadder) }
                    if let next = daily.nextLadderStep {
                        Text(LF("ladder.more", next.step - daily.adsWatchedToday))
                            .font(Theme.captionFont)
                            .foregroundColor(Theme.inkSoft)
                    }
                } else if ads.rewardedOfferState(.adLadder) == .notLoaded {
                    Text(L("ladder.no_video"))
                        .font(Theme.font(14, .bold))
                        .foregroundColor(Theme.inkSoft)
                        .multilineTextAlignment(.center)
                } else if ads.rewardedOfferState(.adLadder) == .capReached {
                    Text(L("ladder.cap"))
                        .font(Theme.font(14, .bold))
                        .foregroundColor(Theme.inkSoft)
                        .multilineTextAlignment(.center)
                }
                // `.unavailable` (placement off): no "that's all for today" text, which would contradict
                // "Watched today: 0".
            }
        }
        .onAppear { Analytics.screen("ad_ladder") }
    }

    private var steps: some View {
        VStack(spacing: 6) {
            ForEach(daily.ladderSteps) { step in
                row(step)
            }
        }
        .padding(.vertical, 2)
    }

    private func row(_ step: AdLadderStep) -> some View {
        let reached = daily.isLadderStepReached(step.step)
        let claimed = daily.isLadderStepClaimed(step.step)
        let ready = reached && !claimed
        return HStack(spacing: 10) {
            // Step number on a glossy blue coin (grey until reached), gold rim.
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: reached ? [Color(hex: "#6FC3FF"), Theme.blueDark] : [Theme.cream, Theme.creamDark],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(Circle().strokeBorder(Theme.goldFrameGradient, lineWidth: 2.5))
                    .shadow(color: .black.opacity(0.25), radius: 1.5, x: 0, y: 1.5)
                Text("\(step.step)")
                    .font(Theme.display(16))
                    .foregroundColor(reached ? .white : Theme.inkSoft)
                    .shadow(color: reached ? Theme.blueDark : .clear, radius: 0, x: 0, y: 1)
            }
            .frame(width: 40, height: 40)
            rewardItems(step.reward)
            Spacer(minLength: 4)
            if claimed {
                TodayCheckBadge(size: 28)
            } else if reached {
                Button(L("common.claim")) {
                    if let r = daily.claimLadderStep(step.step) {
                        SoundEngine.shared.play(.coin)
                        if r.packs.values.reduce(0, +) > 0 {
                            AppRouter.shared.replace(.adLadder, with: .packOpen)
                        }
                    }
                }
                .buttonStyle(TodayPillStyle(kind: .green, fontSize: 14, height: 32))
                .fixedSize()
                .juicePulse(true, amount: 0.05, period: 1.3)
            } else if UIKitArt.has("ui_badge_lock") {
                KitImage(name: "ui_badge_lock")
                    .frame(width: 26, height: 26)
                    .opacity(0.85)
            } else {
                Image(systemName: "lock.fill").foregroundColor(Theme.inkSoft)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(TodayTileBackground(art: ready ? "panel_gold" : "ui_reward_tile",
                                        fallback: ready ? Theme.gold.opacity(0.5) : Theme.cream))
        .opacity(claimed ? 0.75 : 1)
    }

    /// Same look as `RewardRow`, but the non-obvious items explain themselves on tap.
    /// One line when it fits, else a grid: a fixed-size HStack wider than the screen stretched the popup.
    private func rewardItems(_ reward: RewardBundle) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                ForEach(reward.displayItems) { item in rewardItem(item) }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 8, alignment: .leading)],
                      alignment: .leading, spacing: 6) {
                ForEach(reward.displayItems) { item in rewardItem(item) }
            }
        }
    }

    private func rewardItem(_ item: RewardItem) -> some View {
        let tip = tooltip(for: item.id)
        return Button {
                    guard let tip else { return }
                    SoundEngine.shared.play(.click)
                    Haptics.shared.selection()
                    AppRouter.shared.showToast(tip)
                } label: {
                    HStack(spacing: 4) {
                        TodayRewardIcon(item: item, size: 22)
                        Text(item.amount)
                            .font(Theme.display(15))
                            .foregroundColor(Theme.ink)
                            .lineLimit(1)
                            .fixedSize()
                        if tip != nil {
                            Image(systemName: "info.circle.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(Theme.inkSoft.opacity(0.7))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(tip == nil)
    }

    private func tooltip(for itemID: String) -> String? {
        switch itemID {
        case "booster_random": return L("ladder.tip.random")
        case "chest": return L("ladder.tip.chest")
        case "seal": return LF("ladder.tip.seal", daily.weekSeals, daily.weekSealsTarget)
        default: return nil
        }
    }
}
