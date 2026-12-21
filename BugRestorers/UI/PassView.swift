//
//  PassView.swift
//  UI
//
//  event_pass «Сезонный пропуск» (14 days, 30 tiers): event keys (wins, daily tasks) move along
//  the tiers; three tracks: free, gold (event_pass) and platinum (event_pass_platinum, or
//  event_pass_upgrade over gold; includes gold and skips `season_pass_platinum_skip` tiers).
//  Each reached tier is claimed by hand; the next tier can be bought for gems.
//

import SwiftUI

struct PassView: View {
    let event: LiveEventDef
    let onClose: () -> Void
    @ObservedObject private var events = LiveEvents.shared
    @ObservedObject private var storeService = StoreService.shared
    @ObservedObject private var economy = Economy.shared

    private static let allTracks = ["free", "gold", "platinum"]

    /// Round 3: platinum is off at soft launch (RC `pass_platinum_enabled`); owners still see their track.
    private var platinumOnSale: Bool { RemoteConfigService.shared.bool(.passPlatinumEnabled) }

    private var tracks: [String] {
        platinumOnSale || events.hasPlatinumTrack(event) ? PassView.allTracks : ["free", "gold"]
    }

    var body: some View {
        let steps = max(1, events.goal(for: event))
        let reached = events.progressValue(for: event)
        let p = events.progress(for: event)
        let perStep = max(1, event.int("tokens_per_step", 3))
        let gold = events.hasGoldTrack(event)
        let platinum = events.hasPlatinumTrack(event)
        // Pinned to the screen width: nothing inside can push the header or the track past the edges.
        GeometryReader { geo in
            VStack(spacing: 8) {
                EventHeader(event: event, onClose: onClose)
                VStack(spacing: 8) {
                    // Review round 12: one progress line instead of three counters ("Keys: 0", "0/3",
                    // "Tier 0/30"): the tier reached, then the keys toward the next tier on one bar.
                    HStack(spacing: 8) {
                        let stepText = LF("pass.step", reached, steps)
                        Text(stepText)
                            .font(Theme.font(16, .heavy))
                            .foregroundColor(Theme.textOnDark)
                            .labelLines(stepText, 1, minScale: 0.8)
                            .fixedSize()
                        EventTokenIcon(size: 22)
                        KitProgressBar(value: reached >= steps ? 1 : Double(p.progress % perStep) / Double(perStep), fill: .gold, height: 20,
                                       label: reached >= steps ? L("pass.done") : "\(p.progress % perStep)/\(perStep)")
                            .frame(maxWidth: .infinity)
                        GemLabel(amount: economy.gems, size: 14)
                            .fixedSize()
                    }
                    .accessibilityElement(children: .combine)
                    PassPrizeBanner(grandPrize: grandPrize(steps: steps),
                                    caption: LF("pass.banner.grand_step", steps),
                                    headline: gold ? L("pass.banner.owned") : L("pass.banner.gold_more"),
                                    total: goldTotal)
                    purchaseButtons(gold: gold, platinum: platinum)
                    if reached < steps && event.isActive(at: events.now) {
                        // Round 11: one hero button per screen. While the gold track is on sale its BuyButton
                        // is the hero, so "next tier" is a smaller cream secondary button.
                        GemPriceButton(price: events.passSkipCostGems, kind: gold ? .primary : .secondary,
                                       fontSize: gold ? 15 : 13, fullWidth: gold,
                                       title: L("pass.skip_tier")) {
                            events.skipPassTierWithGems(event)
                        } onShort: {
                            // Opened from the shop overlay: the shop is already in the stack (a second push is
                            // ignored), so close the pass to reveal it; otherwise open the shop above the pass.
                            if AppRouter.shared.overlays.contains(where: { $0.id == "shop" }) {
                                onClose()
                            } else {
                                AppRouter.shared.openShop(source: "pass_gems")
                            }
                        }
                        // Round 14: the full gem price of the road to the grand prize, next to the one-step button.
                        PassGemsToPrizeLabel(gems: events.passReach(event).gemsToGrandPrize)
                    }
                }
                .padding(.horizontal, 16)

                // Vertical track over the rest of the screen: free on the left, the step rail, paid tracks on
                // the right; opens on the next step to reach.
                PassTrackList(steps: steps, reached: reached, current: max(1, min(steps, reached + 1)),
                              columns: trackRows) { c, k in
                    trackCell(track: tracks[c], step: k, reached: reached, progress: p, gold: gold, platinum: platinum)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .frame(maxHeight: .infinity)
                // Winter Tale: the tracks scroll over the fireplace scene (art 279).
                .background(WinterRewardPanelBackground(event: event).padding(.horizontal, 6))
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
        .eventBackground(event)
        .onAppear {
            if !events.isJoined(event) { events.join(event) }
        }
    }

    /// Grand prize: the last step of the gold track.
    private func grandPrize(steps: Int) -> RewardBundle {
        events.tiers(for: event).first { $0.id == "gold_\(steps)" }?.reward ?? .empty
    }

    /// Everything the gold track gives over the whole season.
    private var goldTotal: RewardBundle {
        events.tiers(for: event).filter { $0.id.hasPrefix("gold_") }.reduce(RewardBundle.empty) { $0 + $1.reward }
    }

    /// Review round 14 (GameCore/PassSaleGuard.swift, RC `pass_sale_guard`): when the last step is out of reach
    /// the gold track is not sold; the timer to the next pass and the honest forecast stand in its place.
    @ViewBuilder
    private func purchaseButtons(gold: Bool, platinum: Bool) -> some View {
        if case .blocked(let reachable, let total, let nextStart) = events.passSaleState(event) {
            PassSaleBlockedNote(eventId: event.id, reachable: reachable, total: total, nextPassStart: nextStart)
        } else {
            saleButtons(gold: gold, platinum: platinum)
        }
    }

    @ViewBuilder
    private func saleButtons(gold: Bool, platinum: Bool) -> some View {
        if !gold {
            HStack(spacing: 8) {
                BuyButton(product: .eventPass, placement: "pass", title: L("pass.buy_gold"))
                if platinumOnSale {
                    BuyButton(product: .eventPassPlatinum, placement: "pass", title: L("pass.buy_platinum"))
                }
            }
            if platinumOnSale {
                Text(LF("pass.platinum_note", RemoteConfigService.shared.int(.seasonPassPlatinumSkip)))
                    .font(Theme.font(12, .semibold))
                    .foregroundColor(Theme.textOnDarkSoft)
                    .multilineTextAlignment(.center)
            }
        } else if !platinum && platinumOnSale {
            BuyButton(product: .eventPassUpgrade, placement: "pass", title: L("pass.upgrade_platinum"))
        }
        if !platinum {
            // Paid tracks contain card packs: odds before the purchase (loot box rule).
            PackOddsButton(types: paidTrackPackTypes, color: Theme.goldLight)
        }
    }

    /// Pack types found on the gold / platinum tracks of this pass.
    private var paidTrackPackTypes: [PackType] {
        let paid = events.tiers(for: event).filter { $0.id.hasPrefix("gold_") || $0.id.hasPrefix("platinum_") }
        return PackType.allCases.filter { t in paid.contains { $0.reward.packCount(t) > 0 } }
    }

    /// Track rows of the horizontal track (labels, tints, painted icons).
    private var trackRows: [(title: String, tint: ShopTint, art: String?)] {
        tracks.map { t -> (title: String, tint: ShopTint, art: String?) in
            (title: L("pass.\(t)"), tint: Self.tint(t), art: Self.rowArt(t))
        }
    }

    static func tint(_ track: String) -> ShopTint {
        switch track {
        case "gold": return .gold
        case "platinum": return .purple
        default: return .blue
        }
    }

    static func rowArt(_ track: String) -> String? {
        switch track {
        case "gold": return "it_icon_crown"
        case "platinum": return "ui_star_silver"
        default: return "it_icon_gift"
        }
    }

    private func trackCell(track: String, step: Int, reached: Int, progress p: EventProgress, gold: Bool, platinum: Bool) -> some View {
        let tier = events.tiers(for: event).first { $0.id == "\(track)_\(step)" }
        let isReached = reached >= step
        let unlocked = track == "free" || (track == "gold" ? gold : platinum)
        let claimed = p.claimedTiers.contains("\(track)_\(step)")
        let state: TrackCellState = claimed ? .claimed : (!unlocked ? .locked : (isReached ? .claimable : .pending))
        return PassRewardTile(reward: tier?.reward, tint: Self.tint(track), state: state) {
            guard state == .claimable else { return }
            if let r = events.claimPassStep(event, step: step, track: track) {
                SoundEngine.shared.play(.coin)
                Haptics.shared.success()
                if r.packs.values.reduce(0, +) > 0 { AppRouter.shared.push(.packOpen) }
            }
        }
        .accessibilityLabel(Text("\(L("pass.\(track)")) \(step)"))
    }
}
