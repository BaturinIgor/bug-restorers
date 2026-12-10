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
        VStack(spacing: 10) {
            EventHeader(event: event, onClose: onClose)
            VStack(spacing: 6) {
                HStack {
                    EventTokenIcon(size: 20)
                    Text(LF("pass.keys", p.progress))
                        .font(Theme.font(16, .heavy))
                        .foregroundColor(Theme.textOnDark)
                    Spacer()
                    GemLabel(amount: economy.gems, size: 14)
                    Text(LF("pass.step", reached, steps))
                        .font(Theme.font(15, .bold))
                        .foregroundColor(Theme.textOnDarkSoft)
                }
                ProgressBar(value: reached >= steps ? 1 : Double(p.progress % perStep) / Double(perStep), height: 14,
                            tint: Theme.gold,
                            label: reached >= steps ? L("pass.done") : "\(p.progress % perStep)/\(perStep)")
                purchaseButtons(gold: gold, platinum: platinum)
                if reached < steps && event.isActive(at: events.now) {
                    GemPriceButton(price: events.passSkipCostGems, kind: .secondary, fontSize: 15, fullWidth: true,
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
                }
            }
            .padding(.horizontal, 16)

            HStack(spacing: 6) {
                Text("").frame(width: 34)
                ForEach(tracks, id: \.self) { t in
                    Text(L("pass.\(t)")).frame(maxWidth: .infinity)
                }
            }
            .font(Theme.font(13, .heavy))
            .foregroundColor(Theme.goldLight)
            .padding(.horizontal, 12)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(1...steps, id: \.self) { k in
                            stepRow(k, reached: reached, progress: p, gold: gold, platinum: platinum)
                                .id(k)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 30)
                }
                .onAppear { proxy.scrollTo(max(1, min(steps, reached)), anchor: .center) }
            }
            // Winter Tale: the tracks scroll over the fireplace scene (art 279).
            .background(WinterRewardPanelBackground(event: event).padding(.horizontal, 6))
        }
        .eventBackground(event)
        .onAppear {
            if !events.isJoined(event) { events.join(event) }
        }
    }

    @ViewBuilder
    private func purchaseButtons(gold: Bool, platinum: Bool) -> some View {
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

    private func stepRow(_ k: Int, reached: Int, progress p: EventProgress, gold: Bool, platinum: Bool) -> some View {
        let tiers = events.tiers(for: event)
        let isReached = reached >= k
        return HStack(spacing: 6) {
            Text("\(k)")
                .font(Theme.font(14, .heavy))
                .foregroundColor(isReached ? .white : Theme.textOnDarkSoft)
                .frame(width: 34, height: 34)
                .background(Circle().fill(isReached ? Theme.green : Theme.backgroundLift))
                .overlay(Circle().strokeBorder(Theme.gold, lineWidth: 2))
            ForEach(tracks, id: \.self) { track in
                let unlocked = track == "free" || (track == "gold" ? gold : platinum)
                rewardCell(tiers.first { $0.id == "\(track)_\(k)" }, step: k, track: track, reached: isReached,
                           unlocked: unlocked, claimed: p.claimedTiers.contains("\(track)_\(k)"))
            }
        }
    }

    private func rewardCell(_ tier: EventTier?, step: Int, track: String, reached: Bool, unlocked: Bool, claimed: Bool) -> some View {
        let canClaim = reached && unlocked && !claimed
        let fill: AnyShapeStyle
        switch track {
        case "gold": fill = AnyShapeStyle(Theme.goldGradient)
        case "platinum": fill = AnyShapeStyle(LinearGradient(colors: [Color(hex: "#F4F6FA"), Color(hex: "#C9D3E0"), Color(hex: "#8E9BB0")],
                                                             startPoint: .top, endPoint: .bottom))
        default: fill = AnyShapeStyle(Theme.creamGradient)
        }
        return Button {
            guard canClaim else { return }
            if let r = events.claimPassStep(event, step: step, track: track) {
                SoundEngine.shared.play(.coin)
                Haptics.shared.success()
                if r.packs.values.reduce(0, +) > 0 { AppRouter.shared.push(.packOpen) }
            }
        } label: {
            VStack(spacing: 2) {
                if let tier {
                    ForEach(tier.reward.displayItems.prefix(2)) { item in
                        HStack(spacing: 3) {
                            if item.id == "coins" {
                                CoinIcon(size: 13)
                            } else if item.id == "gems" {
                                GemIcon(size: 13)
                            } else {
                                SymbolArt(item.systemImage, art: item.art, size: 13, color: item.color)
                            }
                            Text(item.amount)
                                .font(Theme.font(11, .heavy))
                                .foregroundColor(Theme.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(canClaim ? Theme.green : Color.clear, lineWidth: 3))
            .overlay(alignment: .topTrailing) {
                Image(systemName: claimed ? "checkmark.circle.fill" : (unlocked ? (reached ? "gift.fill" : "lock.open") : "lock.fill"))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(claimed ? Theme.green : (canClaim ? Theme.accentDark : Theme.inkSoft))
                    .padding(3)
            }
            .opacity(unlocked ? 1 : 0.6)
        }
        .buttonStyle(.plain)
        .disabled(!canClaim)
        .accessibilityLabel(Text("\(L("pass.\(track)")) \(step)"))
    }
}
