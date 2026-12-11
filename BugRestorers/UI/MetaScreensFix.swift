//
//  MetaScreensFix.swift
//  UI
//
//  Shared bits for the meta screens (ad ladder, fame, achievements, settings, support):
//  painted reward icons (never the orange SF "?" / seal / photo glyphs), HUD-style amounts,
//  a compact reward tile, painted icons for support topics and the medal art per achievement.
//

import SwiftUI

/// Painted reward icon: the RewardItem art when there is one, else the painted stand-in the shop uses
/// (random booster -> gift, week seal -> star stamp, photo -> framed medal...). Coins / gems / tokens keep
/// their dedicated icons.
struct PaintedRewardIcon: View {
    let item: RewardItem
    var size: CGFloat = 30

    static func art(for item: RewardItem) -> String? {
        if let a = item.art, UIKitArt.has(a) { return a }
        if let a = RewardItemIcon.fallbackArt(item.id), UIKitArt.has(a) { return a }
        if item.id == "chest", UIKitArt.has("ui_chest_wood") { return "ui_chest_wood" }
        return nil
    }

    var body: some View {
        if item.id == "coins" || item.id == "gems" || item.id == "tokens" {
            TodayRewardIcon(item: item, size: size)
        } else if let art = Self.art(for: item) {
            KitImage(name: art)
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1.5)
        } else {
            TodayRewardIcon(item: item, size: size)
        }
    }
}

enum PaintedRewardText {
    /// The amount in the HUD's number format (1,234 / 12.3K) for coins and gems, the item's own text otherwise.
    static func amount(_ item: RewardItem, in reward: RewardBundle) -> String {
        switch item.id {
        case "coins": return CoinLabel.format(reward.coins)
        case "gems": return CoinLabel.format(reward.gems)
        default: return item.amount
        }
    }
}

/// Compact reward tile (fame "next rewards"): a small caption on top, then each item as a big painted icon
/// with its amount, all amounts in one font size, sized to content (no tall empty card).
struct CompactRewardTile: View {
    let caption: String
    let reward: RewardBundle
    var highlighted: Bool = false

    var body: some View {
        let items = Array(reward.displayItems.prefix(3))
        let single = items.count == 1
        VStack(spacing: 4) {
            Text(caption)
                .font(Theme.font(12, .heavy))
                .foregroundColor(Theme.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            if single, let item = items.first {
                PaintedRewardIcon(item: item, size: 42)
                Text(PaintedRewardText.amount(item, in: reward))
                    .font(Theme.display(17))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(items) { item in
                        HStack(spacing: 4) {
                            PaintedRewardIcon(item: item, size: 28)
                            Text(PaintedRewardText.amount(item, in: reward))
                                .font(Theme.display(16))
                                .foregroundColor(Theme.ink)
                                .lineLimit(1)
                                .fixedSize()
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 8)
        // maxHeight: tiles in a row (with .fixedSize(vertical) on the row) share the tallest tile's height.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(TodayTileBackground(art: highlighted ? "panel_gold" : "ui_reward_tile",
                                        fallback: highlighted ? Theme.gold.opacity(0.4) : Theme.cream))
        .accessibilityElement(children: .combine)
    }
}

extension SupportTopic {
    /// Painted icon for the topic row (SF `symbol` stays as the fallback).
    var art: String {
        switch self {
        case .purchase: return "it_coins_stack"
        case .bug: return "ic_beetle"
        case .level: return "medal_puzzle"
        case .ads: return "it_icon_ad_clapper"
        case .idea: return "it_sparkle"
        case .other: return "med_tasks"
        }
    }
}

extension Achievement {
    /// A distinct painted medal per achievement (16 medals for 20 achievements: only the two-step pairs share
    /// one), so a page of the grid never shows nine look-alike medals. Falls back to `medalArt`.
    var distinctMedalArt: String {
        let name: String
        switch self {
        case .firstWin: name = "medal_flag"
        case .levels10: name = "medal_checkered"
        case .levels50: name = "medal_heart"
        case .levels100: name = "medal_beetle"
        case .levels200: name = "medal_crown"
        case .firstSet, .uniqueCards50: name = "medal_cards"
        case .albumComplete: name = "medal_album"
        case .login7Days: name = "medal_calendar"
        case .ads25Day: name = "medal_play"
        case .firstPainting, .paintings50: name = "medal_frame"
        case .paintings10: name = "medal_brush"
        case .paintings25: name = "medal_magnifier"
        case .stars3x10, .stars3x50: name = "medal_stars"
        case .raceWinFirst, .raceWin10: name = "medal_trophy"
        case .starChestFirst: name = "medal_chest"
        case .dailyPuzzle7: name = "medal_puzzle"
        }
        return UIKitArt.has(name) ? name : medalArt
    }
}

/// ON / OFF badge of a settings switch tile: painted green check when on (ui_badge_check), a grey dot when off.
struct SettingsStateBadge: View {
    let isOn: Bool

    var body: some View {
        Group {
            if isOn, UIKitArt.has("ui_badge_check") {
                KitImage(name: "ui_badge_check")
            } else if !isOn, UIKitArt.has("ui_badge_dot") {
                KitImage(name: "ui_badge_dot").saturation(0).opacity(0.75)
            } else {
                ZStack {
                    Circle().fill(isOn ? Theme.green : Color(white: 0.6))
                    Image(systemName: isOn ? "checkmark" : "xmark")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundColor(.white)
                }
                .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.5))
            }
        }
        .frame(width: 20, height: 20)
    }
}

/// Copy-ID button face: the painted gold round button with the copy glyph on it (no painted copy icon yet).
struct SettingsCopyGlyph: View {
    var body: some View {
        ZStack {
            if UIKitArt.has("ui_round_gold") {
                KitImage(name: "ui_round_gold")
            } else {
                Circle().fill(Theme.goldGradient)
            }
            Image(systemName: "doc.on.doc.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(Color(hex: "#5A2A12"))
        }
        .frame(width: 40, height: 40)
        .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1.5)
    }
}
