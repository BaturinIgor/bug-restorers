//
//  GemPiggyCard.swift
//  UI
//
//  Shop card of the paid gem piggy bank (IAP gem_piggy, GameCore/GemPiggy.swift): the painted piggy with a gem,
//  a fill bar "N / cap", and the price button - grey with "Opens at 40" until it holds RC gem_piggy.min_open.
//  Top of the Gems tab.
//

import SwiftUI

struct GemPiggyCard: View {
    let placement: String
    @ObservedObject private var economy = Economy.shared
    @ObservedObject private var storeService = StoreService.shared

    /// Shown once the App Store returned the product, RC gem_piggy is enabled and the Gems tab is open for the
    /// player (RC shop_reveal_levels.gems). The win screen's "+2" tile uses the same rule.
    @MainActor static var isShown: Bool {
        let economy = Economy.shared
        guard economy.gemPiggyConfig.enabled, StoreService.shared.products[.gemPiggy] != nil else { return false }
        let reveal = RemoteConfigService.shared.json(.shopRevealLevels, as: ShopReveal.self) ?? ShopReveal()
        return reveal.gemsOpen(maxLevel: economy.maxLevel)
    }

    /// Painted piggy (the cash-desk piggy; the video piggy uses it_piggy_ladybug), else the SF glyph.
    @MainActor static var art: String? { ["med_piggy", "it_piggy_ladybug"].first { UIKitArt.has($0) } }

    var body: some View {
        let cfg = economy.gemPiggyConfig
        let gems = economy.gemPiggyGems
        let canOpen = economy.gemPiggyCanOpen
        let full = gems >= cfg.cap
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                piggyIcon
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("product.gem_piggy"))
                        .font(Theme.heading(18))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.45), radius: 0, y: 1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(full ? L("shop.piggy.full") : L("shop.piggy.sub"))
                        .font(Theme.font(13, .heavy))
                        .foregroundColor(.white.opacity(0.95))
                        .shadow(color: .black.opacity(0.4), radius: 0, y: 1)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        GemIcon(size: 18)
                        KitProgressBar(value: Double(gems) / Double(max(1, cfg.cap)), fill: .purple, height: 22,
                                       label: "\(gems) / \(cfg.cap)")
                            .environment(\.layoutDirection, .leftToRight)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            BuyButton(product: .gemPiggy, placement: placement, title: L("shop.piggy.open"))
                .disabled(!canOpen)
                .grayscale(canOpen ? 0 : 1)
                .opacity(canOpen ? 1 : 0.6)
            if !canOpen {
                Text(LF("shop.piggy.min", cfg.minOpen))
                    .font(Theme.font(13, .heavy))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.45), radius: 0, y: 1)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .glossyTile(.purple, cornerRadius: 18, highlight: canOpen)
        .accessibilityElement(children: .contain)
    }

    private var piggyIcon: some View {
        ZStack(alignment: .bottomTrailing) {
            if let art = Self.art {
                KitImage(name: art).frame(width: 64, height: 64)
            } else {
                Image(systemName: "gift.fill")
                    .font(.system(size: 40, weight: .heavy))
                    .foregroundColor(Theme.goldLight)
                    .frame(width: 64, height: 64)
            }
            GemIcon(size: 24)
                .offset(x: 4, y: 2)
        }
        .frame(width: 68, height: 66)
    }
}
