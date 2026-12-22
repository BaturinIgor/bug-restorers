//
//  GemPiggyCard.swift
//  UI
//
//  Shop card of the paid gem piggy bank (IAP gem_piggy, GameCore/GemPiggy.swift): the painted piggy with a gem,
//  a fill bar "N / cap", a "x1.2 better value" ribbon (full piggy vs the best gem pack per dollar), and a
//  fixed-width price button - greyed with "Can be broken from 250 [gem]" until it holds RC gem_piggy.min_open.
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
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .fixedSize(horizontal: false, vertical: true)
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
                .frame(maxWidth: 260)
                .disabled(!canOpen)
                // Round 14: the same green pill, toned down (grey read as a broken button).
                .mutedWhen(!canOpen)
            if !canOpen {
                HStack(spacing: 5) {
                    Text(LF("shop.piggy.min_gems", cfg.minOpen))
                        .font(Theme.font(13, .heavy))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.45), radius: 0, y: 1)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    GemIcon(size: 16)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .glossyTile(.purple, cornerRadius: 18, highlight: canOpen)
        .overlay(alignment: .topTrailing) { valueRibbon(storeService.gemPiggyValueRatio) }
        .accessibilityElement(children: .contain)
    }

    /// "x1.2 better value" corner ribbon: the gems inside now vs the real gem packs next to the piggy in price
    /// (review round 14, GemPiggyValue); hidden until the piggy can be opened and while it is no better deal.
    @ViewBuilder private func valueRibbon(_ ratio: Double) -> some View {
        if ratio > 1.05 {
            let shown = (ratio * 10).rounded(.down) / 10
            Text(LF("shop.piggy.value", String(format: "%.1f", shown)))
                .font(Theme.font(12, .heavy))
                .foregroundColor(.white)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color(hex: "#D8342C")))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.9), lineWidth: 1.2))
                .rotationEffect(.degrees(6))
                .offset(x: 4, y: -8)
                .accessibilityLabel(Text(LF("shop.piggy.value", String(format: "%.1f", shown))))
        }
    }

    private var piggyIcon: some View {
        ZStack(alignment: .bottomTrailing) {
            if let art = Self.art {
                KitImage(name: art).frame(width: 64, height: 64)
            } else {
                PaintedGlyph(systemName: "gift.fill")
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
