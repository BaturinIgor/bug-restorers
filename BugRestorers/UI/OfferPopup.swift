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
        if pid.isGemPack {
            GemIcon(size: 52)
        } else {
            SymbolArt(pid.symbolName, art: pid.artName, size: 52, color: Theme.accentDark, weight: .bold)
        }
        Text(L("product.\(pid.rawValue)"))
            .font(Theme.display(22))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundColor(Theme.ink)
        if pid.contents.isEmpty {
            Text(L("product.\(pid.rawValue).desc"))
                .font(Theme.bodyFont)
                .foregroundColor(Theme.inkSoft)
                .multilineTextAlignment(.center)
        } else {
            RewardRow(reward: pid.contents, iconSize: 24)
        }
        if StoreService.shared.firstPurchaseBonusAvailable(pid) {
            Text(LF("shop.gems.first_bonus", StoreService.shared.gemsFirstPurchaseMultiplier))
                .font(Theme.font(14, .heavy))
                .foregroundColor(Theme.red)
        }
        if pid == .starterPack, let exp = StoreService.shared.starterOfferExpiresAt {
            TimerLabel(until: exp, color: Theme.red)
        }
        // Loot box rule: pack odds before the purchase (starter pack, rare packs).
        PackOddsButton(reward: pid.contents)
        BuyButton(product: pid, placement: "offer_\(offer.trigger)", onSuccess: onClose)
            .simultaneousGesture(TapGesture().onEnded { StoreService.shared.offerClicked(offer) })
    }

    @ViewBuilder
    private func gemOffer(reward: RewardBundle, price: Int) -> some View {
        Image(systemName: "gift.fill")
            .font(.system(size: 52, weight: .bold))
            .foregroundColor(Theme.accentDark)
        RewardRow(reward: reward, iconSize: 24)
        HStack(spacing: 6) {
            Text(L("offer.your_gems"))
            GemIcon(size: 16)
            Text("\(economy.gems)")
        }
        .font(Theme.font(14, .bold))
        .foregroundColor(Theme.inkSoft)
        GemPriceButton(price: price, kind: .green, fontSize: 18, fullWidth: true) {
            StoreService.shared.offerClicked(offer)
            guard let r = StoreService.shared.buyOfferWithGems(offer) else { return false }
            AppRouter.shared.showToast(L("common.reward_received"))
            if r.packs.values.reduce(0, +) > 0 { AppRouter.shared.push(.packOpen) }
            onClose()
            return true
        }
    }
}
