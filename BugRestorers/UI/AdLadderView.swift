//
//  AdLadderView.swift
//  UI
//
//  ad_ladder "Watch and earn": daily rewarded-video ladder (1, 3, 5, 10, 25 videos),
//  daily cap, claim reached steps. Resets at local midnight.
//

import SwiftUI

struct AdLadderView: View {
    let onClose: () -> Void
    @ObservedObject private var daily = DailySystems.shared
    @ObservedObject private var ads = AdsService.shared

    var body: some View {
        Popup(title: L("ladder.title"), onClose: onClose) {
            VStack(spacing: 12) {
                HStack {
                    Image(systemName: "play.tv.fill").foregroundColor(Theme.blue)
                    Text(LF("ladder.watched", daily.adsWatchedToday))
                        .font(Theme.font(16, .heavy))
                        .foregroundColor(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    Spacer()
                    TimerLabel(until: daily.nextResetDate, font: Theme.font(13, .bold), color: Theme.inkSoft)
                }
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(daily.ladderSteps) { step in
                            row(step)
                        }
                    }
                }
                .frame(maxHeight: 320)

                if ads.canOfferRewarded(.adLadder) {
                    PrimaryButton(L("ladder.watch"), systemImage: "play.rectangle.fill", kind: .blue, fullWidth: true) {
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
                } else {
                    Text(L("ladder.cap"))
                        .font(Theme.font(14, .bold))
                        .foregroundColor(Theme.inkSoft)
                }
            }
        }
        .onAppear { Analytics.screen("ad_ladder") }
    }

    private func row(_ step: AdLadderStep) -> some View {
        let reached = daily.isLadderStepReached(step.step)
        let claimed = daily.isLadderStepClaimed(step.step)
        return HStack(spacing: 10) {
            ZStack {
                Circle().fill(reached ? Theme.blue : Theme.creamDark).frame(width: 38, height: 38)
                Text("\(step.step)")
                    .font(Theme.font(15, .heavy))
                    .foregroundColor(reached ? .white : Theme.inkSoft)
            }
            RewardRow(reward: step.reward, iconSize: 18)
            Spacer()
            if claimed {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(Theme.green)
            } else if reached {
                Button(L("common.claim")) {
                    if let r = daily.claimLadderStep(step.step) {
                        SoundEngine.shared.play(.coin)
                        if r.packs.values.reduce(0, +) > 0 {
                            AppRouter.shared.replace(.adLadder, with: .packOpen)
                        }
                    }
                }
                .buttonStyle(BulgeButtonStyle(kind: .green, fontSize: 14))
            } else {
                Image(systemName: "lock.fill").foregroundColor(Theme.inkSoft)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.cream))
    }
}
