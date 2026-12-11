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
        // Own frame (AdLadderFix.swift): content clears the painted rim, the ribbon clears the close button.
        LadderPopup(title: L("ladder.title"), onClose: onClose) {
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
                            .font(Theme.font(13, .bold))
                            .foregroundColor(Theme.inkSoft)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else if ads.rewardedOfferState(.adLadder) == .notLoaded {
                    // No fill right now: the same Watch button, greyed out, with the "try later" line under it
                    // (instead of a bare footnote), so the screen still reads as "watch a video here".
                    VStack(spacing: 6) {
                        PrimaryButton(L("ladder.watch"), systemImage: "play.rectangle.fill", art: "it_icon_ad_clapper", kind: .blue,
                                      fullWidth: true) {}
                            .disabled(true)
                            .saturation(0)
                            .opacity(0.7)
                            .accessibilityHint(Text(L("ladder.no_video")))
                        Text(L("ladder.no_video"))
                            .font(Theme.font(13, .bold))
                            .foregroundColor(Theme.inkSoft)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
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
        VStack(spacing: 8) {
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
        // The next step to reach is the goal: gold panel + pulsing coin, so the ladder never reads as
        // "everything locked" when nothing is watched yet.
        let isNext = daily.nextLadderStep?.step == step.step
        let lit = reached || isNext
        // The top step is the day's jackpot: always on the gold panel, its rewards on a glow.
        let isTop = step.step == daily.ladderSteps.last?.step
        return HStack(spacing: 10) {
            // Step number on a glossy blue coin (cream until reached / next), gold rim.
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: lit ? [Color(hex: "#6FC3FF"), Theme.blueDark] : [Theme.cream, Theme.creamDark],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(Circle().strokeBorder(Theme.goldFrameGradient, lineWidth: 2.5))
                    .shadow(color: .black.opacity(0.25), radius: 1.5, x: 0, y: 1.5)
                Text("\(step.step)")
                    .font(Theme.display(17))
                    .foregroundColor(lit ? .white : Theme.ink)
                    .shadow(color: lit ? Theme.blueDark : .clear, radius: 0, x: 0, y: 1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: 40, height: 40)
            .juicePulse(isNext && !reached, amount: 0.05, period: 1.6)
            // Amounts as claimed: VIP doubles them (Economy.adLadderMultiplier).
            rewardItems(step.reward.multiplied(by: Economy.shared.adLadderMultiplier), big: isTop)
            Group {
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
                } else if isNext, UIKitArt.has("it_icon_ad_clapper") {
                    // The goal row shows the clapper (watch to unlock) instead of a lock.
                    KitImage(name: "it_icon_ad_clapper")
                        .frame(width: 30, height: 30)
                } else if UIKitArt.has("ui_badge_lock") {
                    KitImage(name: "ui_badge_lock")
                        .frame(width: 26, height: 26)
                        .opacity(0.85)
                } else {
                    PaintedGlyph(systemName: "lock.fill").foregroundColor(Theme.inkSoft)
                }
            }
            // Same fixed trailing slot in every row (a claim pill may grow it), so the number, reward and
            // status columns line up from row to row.
            .frame(minWidth: 48)
        }
        // Inside the painted row frame (11 pt rim at the thin scale): 14 pt sides, 8 pt top / bottom, so the
        // number coin and the lock never sit on the gold border (owner, build 76).
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        // One fixed row height for every step (review round 12: uneven rows).
        .frame(height: 72)
        .background(TodayTileBackground(art: (ready || isNext || isTop) ? "panel_gold" : "ui_reward_tile",
                                        fallback: (ready || isNext || isTop) ? Theme.gold.opacity(0.5) : Theme.cream,
                                        rewardTileScale: TodayTileBackground.thinRim))
        .opacity(claimed ? 0.75 : 1)
    }

    /// Every reward of the row, centred and big (round 10: fixed columns left most rows empty). A single
    /// reward sits as a big icon with its amount beside it; several share the line, shrinking only when the
    /// row is too narrow; never wider than the row (the last fallback shows two and "+N").
    private func rewardItems(_ reward: RewardBundle, big: Bool) -> some View {
        let all = reward.displayItems
        return Group {
            if all.count == 1, let item = all.first {
                // Review round 12: one template for every row (icon over its number), a lone reward too
                // (rows 1/3 had "x50" beside the coin, rows 5/8/12 under the icons).
                rewardItem(item, in: reward, size: big ? 36 : 32, font: 16, inline: false)
            } else {
                ViewThatFits(in: .horizontal) {
                    itemsLine(all, extra: 0, in: reward, size: big ? 36 : 32, spacing: 14)
                    itemsLine(all, extra: 0, in: reward, size: 28, spacing: 8)
                    itemsLine(Array(all.prefix(2)), extra: max(0, all.count - 2), in: reward, size: 26, spacing: 6)
                }
            }
        }
        .background(ShopGlow().frame(width: 150, height: 70).opacity(big ? 0.9 : 0))
        .frame(maxWidth: .infinity)
    }

    private func itemsLine(_ items: [RewardItem], extra: Int, in reward: RewardBundle, size: CGFloat, spacing: CGFloat) -> some View {
        HStack(alignment: .center, spacing: spacing) {
            ForEach(items) { item in
                rewardItem(item, in: reward, size: size, font: size >= 30 ? 16 : 14, inline: false)
            }
            if extra > 0 {
                Text("+\(extra)")
                    .font(Theme.display(14))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 8)
                    .frame(height: 26)
                    .background(Capsule().fill(Theme.accentDark))
            }
        }
    }

    /// Painted reward icon + amount. Items with an explanation (random booster, goal chest, week seal) are
    /// buttons; the rest are plain (a disabled button dimmed them, which read as "locked").
    @ViewBuilder
    private func rewardItem(_ item: RewardItem, in reward: RewardBundle, size: CGFloat, font: CGFloat, inline: Bool) -> some View {
        if let tip = tooltip(for: item.id) {
            Button {
                SoundEngine.shared.play(.click)
                Haptics.shared.selection()
                AppRouter.shared.showToast(tip)
            } label: {
                rewardItemLabel(item, in: reward, size: size, font: font, inline: inline)
            }
            .buttonStyle(.plain)
        } else {
            rewardItemLabel(item, in: reward, size: size, font: font, inline: inline)
        }
    }

    /// Icon over (or, for a lone reward, beside) its amount, every amount in one format
    /// ("x30", "x3", "x1": PaintedRewardText.countAmount).
    @ViewBuilder
    private func rewardItemLabel(_ item: RewardItem, in reward: RewardBundle, size: CGFloat, font: CGFloat, inline: Bool) -> some View {
        let amount = PaintedRewardText.countAmount(item, in: reward)
        if inline {
            HStack(spacing: 6) {
                PaintedRewardIcon(item: item, size: size)
                    .frame(width: size + 2, height: size + 2)
                Text(amount)
                    .font(Theme.display(font))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .fixedSize()
            }
            .contentShape(Rectangle())
        } else {
            VStack(spacing: 1) {
                PaintedRewardIcon(item: item, size: size)
                    .frame(width: size + 2, height: size + 2)
                Text(amount)
                    .font(Theme.display(font))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .fixedSize()
            }
            .contentShape(Rectangle())
        }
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
