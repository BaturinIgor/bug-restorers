//
//  GemsUI.swift
//  UI
//
//  Small shared pieces for spending gems (hard currency): a price button with the gem icon
//  and the "not enough gems" feedback. GemIcon / GemLabel / VIPBadge live in
//  GameCore/UIKitBits/Components.swift (TopBar uses them).
//

import SwiftUI

/// Button "<gem> 30" that runs `action` (which returns false when gems are short).
struct GemPriceButton: View {
    let price: Int
    var kind: ButtonKind = .blue
    var fontSize: CGFloat = 15
    var fullWidth: Bool = false
    var title: String? = nil
    /// UIArt image before the title (event token pouch / chest on token packs).
    var leadingArt: String? = nil
    let action: () -> Bool
    var onShort: (() -> Void)? = nil

    var body: some View {
        Button {
            if action() {
                SoundEngine.shared.play(.coin)
                Haptics.shared.success()
            } else {
                Haptics.shared.warning()
                GemsFeedback.notEnoughGems()
                onShort?()
            }
        } label: {
            HStack(spacing: 5) {
                if let leadingArt, UIKitArt.has(leadingArt) {
                    KitImage(name: leadingArt).frame(width: fontSize + 13, height: fontSize + 13)
                }
                if let title { Text(title) }
                GemIcon(size: fontSize + 3)
                Text(CoinLabel.grouped(price)).monospacedDigit()
            }
        }
        .buttonStyle(BulgeButtonStyle(kind: kind, fullWidth: fullWidth, fontSize: fontSize))
        .accessibilityLabel(Text(LF("gems.price_a11y", price)))
    }
}

@MainActor
enum GemsFeedback {
    /// Toast, then the `low_gems` offer (one automatic offer per session) or, outside the shop,
    /// the shop on the gems tab.
    static func notEnoughGems(openShop: Bool = false) {
        AppRouter.shared.showToast(L("gems.not_enough"))
        if let offer = StoreService.shared.offer(for: .lowGems) {
            AppRouter.shared.push(.offer(offer))
        } else if openShop {
            AppRouter.shared.openShop(source: "gems_short")
        }
    }
}
