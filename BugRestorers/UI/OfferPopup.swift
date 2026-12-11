//
//  OfferPopup.swift
//  UI
//
//  offer: the automatic offer popup (starter / fail streak / low coins / low gems / season end),
//  one per session (StoreService rules). An offer is either an IAP product or gem-priced
//  (`product: "gems"`, `gems` price, `reward` contents; only offered when affordable).
//

import SwiftUI

struct OfferPopup: View {
    let offer: OfferDef
    let onClose: () -> Void
    @ObservedObject private var economy = Economy.shared

    var body: some View {
        Popup(title: L("offer.\(offer.trigger)"), onClose: {
            StoreService.shared.offerClosed(offer)
            onClose()
        }) {
            VStack(spacing: 14) {
                if offer.isGemOffer, let reward = offer.reward, let price = offer.gems {
                    gemOffer(reward: reward, price: price)
                } else {
                    iapOffer(offer.productId ?? .starterPack)
                }
                Button(L("common.no_thanks")) {
                    StoreService.shared.offerClosed(offer)
                    onClose()
                }
                .font(Theme.font(15, .bold))
                .foregroundColor(Theme.inkSoft)
            }
        }
        .onAppear {
            Analytics.screen("offer")
            StoreService.shared.offerShown(offer)
        }
    }

    @ViewBuilder
    private func iapOffer(_ pid: ProductID) -> some View {
        let pct = ShopValue.valuePercent(pid)
        Group {
            if let art = Self.packArt(pid) {
                // Gem / coin pack picture (gems_1...6, coins_1...6), as on the shop tile.
                KitImage(name: art)
                    .frame(height: 96)
                    .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1.5)
            } else if pid.isGemPack {
                GemIcon(size: 72)
            } else if let art = ShopOfferArt.art(for: pid) {
                KitImage(name: art)
                    .frame(width: 96, height: 96)
                    .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1.5)
            } else {
                SymbolArt(pid.symbolName, art: pid.artName, size: 64, color: Theme.accentDark, weight: .bold)
            }
        }
        .frame(maxWidth: .infinity)
        // Review round 10: the shop's "+N% value" ribbon on the offer too (the popup sold nothing over the price).
        .overlay(alignment: .topTrailing) {
            if let pct { ShopValueRibbon(percent: pct, fontSize: 15) }
        }
        // One heading: the ribbon already says "Starter offer", so the starter pack's name is not repeated
        // under it (review round 10: two titles in a row).
        if pid != .starterPack {
            Text(L("product.\(pid.rawValue)"))
                .font(Theme.heading(22))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundColor(Theme.ink)
        }
        if pid.contents.isEmpty {
            Text(L("product.\(pid.rawValue).desc"))
                .font(Theme.bodyFont)
                .foregroundColor(Theme.inkSoft)
                .multilineTextAlignment(.center)
        } else {
            // 4 + 3 grid as in the shop; the card pack (the one random item) carries its own "%" odds chip, so
            // no separate "Odds" link under a fixed bundle.
            ShopContentsGrid(reward: pid.contents, columns: 4, iconSize: 30)
        }
        if StoreService.shared.firstPurchaseBonusAvailable(pid) {
            Text(LF("shop.gems.first_bonus", StoreService.shared.gemsFirstPurchaseMultiplier))
                .font(Theme.font(14, .heavy))
                .foregroundColor(Theme.red)
        }
        if pid == .starterPack, let exp = StoreService.shared.starterOfferExpiresAt {
            TimerLabel(until: exp, color: Theme.red)
        }
        // Price anchor: the contents' worth at base prices, crossed out, at a store price point ($5.99).
        HStack(spacing: 10) {
            if let worth = ShopValue.worthPrice(pid) {
                ShopWorthPrice(worth: worth, fontSize: 18)
            }
            BuyButton(product: pid, placement: "offer_\(offer.trigger)", onSuccess: onClose)
                .simultaneousGesture(TapGesture().onEnded { StoreService.shared.offerClicked(offer) })
        }
    }

    /// Painted pack art of a gem or coin pack product (nil for other products or missing art).
    static func packArt(_ pid: ProductID) -> String? {
        if let i = ProductID.gemPacks.firstIndex(of: pid) {
            let name = "gems_\(i + 1)"
            return UIKitArt.has(name) ? name : nil
        }
        return ProductTile.coinArt(pid)
    }

    @ViewBuilder
    private func gemOffer(reward: RewardBundle, price: Int) -> some View {
        Image(systemName: "gift.fill")
            .font(.system(size: 64, weight: .bold))
            .foregroundColor(Theme.accentDark)
        RewardRow(reward: reward, iconSize: 32)
        HStack(spacing: 6) {
            Text(L("offer.your_gems"))
            GemIcon(size: 16)
            Text(CoinLabel.grouped(economy.gems))
        }
        .font(Theme.font(14, .bold))
        .foregroundColor(Theme.inkSoft)
        GemPriceButton(price: price, kind: .green, fontSize: 18, fullWidth: true) {
            StoreService.shared.offerClicked(offer)
            guard let r = StoreService.shared.buyOfferWithGems(offer) else { return false }
            if r.displayItems.isEmpty {
                AppRouter.shared.showToast(L("common.reward_received"))
            } else {
                // Same big reveal as an IAP; it opens the packs (if any) when claimed.
                AppRouter.shared.push(.purchaseReward(r))
            }
            onClose()
            return true
        }
    }
}
