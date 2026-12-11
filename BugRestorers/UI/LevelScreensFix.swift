//
//  LevelScreensFix.swift
//  UI
//
//  Review round 8 helpers for the level screens (game HUD, rescue, level start, win):
//  - `CampaignCursor`: the one "current campaign level" the home / museum Play button and level_start use;
//  - `CellsLeftStrip`: "Cells left 21" + the cleaned-share bar, the same concept on the game screen (under the
//    board) and on the rescue screen (replaces "Cleared 36%");
//  - `CompactCountingText`: animatable counter in the HUD's number format (`CoinLabel.format`, 12.3K);
//  - `WinRewardTile`: big painted reward tile for the win screen reward row.
//

import SwiftUI

/// The level the home / museum "Play · N" button starts (HomeView.currentLevel, MuseumView.level).
enum CampaignCursor {
    @MainActor static var current: Int {
        min(Economy.shared.maxLevel, max(1, LevelStore.shared.count))
    }
}

/// "Cells left  21  [=====---]": grime cells still on the board and the cleaned share as a painted bar.
/// One concept on both the game screen and the rescue screen (no "Cleared N%" next to "Cells left").
struct CellsLeftStrip: View {
    let left: Int
    let total: Int
    /// Dark museum background (game screen) or the cream popup (rescue screen).
    var onDark = true
    var tint: KitBarFill = .green

    private var cleared: Double {
        guard total > 0 else { return 0 }
        return Double(max(0, min(total, total - left))) / Double(total)
    }

    var body: some View {
        HStack(spacing: 8) {
            icon
            Text(L("game.cells_left"))
                .font(Theme.font(14, .heavy))
                .foregroundColor(onDark ? Theme.textOnDarkSoft : Theme.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .layoutPriority(1)
            Text("\(left)")
                .font(Theme.display(22))
                .foregroundColor(onDark ? Theme.textOnDark : Theme.ink)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                .contentTransition(.numericText())
                .layoutPriority(2)
            KitProgressBar(value: cleared, fill: tint, height: 16)
                .frame(minWidth: 64, maxWidth: .infinity)
                // The bar fills left to right in every language (it mirrors the board, which never flips).
                .environment(\.layoutDirection, .leftToRight)
        }
        .padding(.horizontal, onDark ? 12 : 4)
        .padding(.vertical, onDark ? 6 : 2)
        .background {
            if onDark {
                Capsule().fill(Color.black.opacity(0.35))
                    .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.7), lineWidth: 1.5))
            }
        }
        .animation(.easeOut(duration: 0.3), value: left)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(L("game.cells_left")))
        .accessibilityValue(Text("\(left)"))
    }

    @ViewBuilder private var icon: some View {
        if UIKitArt.has("tile_soot") {
            KitImage(name: "tile_soot")
                .frame(width: 26, height: 26)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.gold.opacity(0.8), lineWidth: 1.5))
        } else {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color(hex: "#3A3436"))
                .frame(width: 26, height: 26)
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.gold.opacity(0.8), lineWidth: 1.5))
        }
    }
}

/// Animated counter in the HUD number format: "980", "1,234", "12.3K" (`CoinLabel.format`).
struct CompactCountingText: View, Animatable {
    var value: Double
    var font: Font = Theme.display(18)
    var color: Color = Theme.textOnDark

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(CoinLabel.format(Int(value.rounded())))
            .font(font)
            .foregroundColor(color)
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
    }
}

/// Win screen reward: painted tile (`ui_reward_tile`), a big icon on top and a big "+N" under it.
struct WinRewardTile<Icon: View, Value: View>: View {
    let highlight: Bool
    let icon: () -> Icon
    let value: () -> Value

    init(highlight: Bool = false, @ViewBuilder icon: @escaping () -> Icon, @ViewBuilder value: @escaping () -> Value) {
        self.highlight = highlight
        self.icon = icon
        self.value = value
    }

    var body: some View {
        VStack(spacing: 2) {
            icon()
                .frame(height: 36)
            value()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 6)
        .padding(.top, 7)
        .padding(.bottom, 6)
        .frame(minWidth: 62, maxWidth: 84)
        .background(TodayTileBackground(art: highlight ? "panel_gold" : "ui_reward_tile", fallback: Theme.cream))
    }
}

/// Win screen: centre of the coin reward tile in the "win" coordinate space (the coin flight starts there).
struct WinCoinTileKey: PreferenceKey {
    static let defaultValue: CGPoint? = nil
    static func reduce(value: inout CGPoint?, nextValue: () -> CGPoint?) {
        value = value ?? nextValue()
    }
}
