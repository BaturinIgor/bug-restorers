//
//  MetaScreensFix.swift
//  UI
//
//  Shared bits for the meta screens (ad ladder, daily tasks, fame, achievements, settings, support):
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

    /// Ad ladder: one amount format for every item of a row ("x30" coins, "x3" gems, "x1" pack), coins and
    /// gems in the HUD's number format; durations ("1h") stay as they are.
    static func countAmount(_ item: RewardItem, in reward: RewardBundle) -> String {
        switch item.id {
        case "coins": return "x" + CoinLabel.format(reward.coins)
        case "gems": return "x" + CoinLabel.format(reward.gems)
        default:
            var raw = item.amount
            if raw.hasPrefix("x") || raw.hasPrefix("+") { raw.removeFirst() }
            return !raw.isEmpty && raw.allSatisfy(\.isNumber) ? "x" + raw : item.amount
        }
    }
}

/// Daily task reward: what the task keys really give. A pass running -> the painted pass ticket with
/// "+N" pass steps (keys / tokens_per_step), or the pass token with the key count when they don't make
/// whole steps; no pass -> the coins the keys convert to (LiveEvents.onTokens), so it never shows a
/// dice / brush token that reads as another event's currency.
struct DailyTaskRewardLabel: View {
    let tokens: Int
    let pass: LiveEventDef?
    var iconSize: CGFloat = 24
    var fontSize: CGFloat = 18
    var color: Color = Theme.goldDark

    var body: some View {
        HStack(spacing: 3) {
            icon
            Text(text)
                .font(Theme.display(fontSize))
                .foregroundColor(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(pass != nil ? L("pass.season.title") + " " + text : text))
    }

    private var perStep: Int { max(1, pass?.int("tokens_per_step", 3) ?? 1) }
    private var wholeSteps: Bool { pass != nil && tokens > 0 && tokens % perStep == 0 }
    private var coins: Int { tokens * max(0, RemoteConfigService.shared.int(.eventTokensToCoins)) }

    private var text: String {
        if wholeSteps { return "+\(tokens / perStep)" }
        if pass == nil && coins > 0 { return CoinLabel.format(coins) }
        return "\(tokens)"
    }

    @ViewBuilder private var icon: some View {
        if wholeSteps, let art = ["med_pass", "ev_pass"].first(where: { UIKitArt.has($0) }) {
            KitImage(name: art)
                .frame(width: iconSize * 1.1, height: iconSize * 1.1)
                .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
        } else if pass == nil && coins > 0 {
            CoinIcon(size: iconSize)
        } else {
            EventTokenIcon(size: iconSize, event: pass)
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

// MARK: - Medal tiers (build 76 review: every medal read as the same grey disc)

/// Bronze / silver / gold look of a painted medal_* (the art itself is gold): bronze is the gold art multiplied
/// by a copper tone, silver the desaturated art under a cool white. Locked = the same art as a dark silhouette.
enum MedalTier: Int, Comparable {
    case bronze, silver, gold

    static func < (a: MedalTier, b: MedalTier) -> Bool { a.rawValue < b.rawValue }

    /// Glow behind an earned medal.
    var glow: Color {
        switch self {
        case .bronze: return Color(hex: "#E08A4A")
        case .silver: return Color(hex: "#CFE3FF")
        case .gold: return Theme.gold
        }
    }

    /// Tier for a stat value against the thresholds of silver and gold (profile stat medals).
    static func forValue(_ v: Int, silver: Int, gold: Int) -> MedalTier {
        v >= gold ? .gold : (v >= silver ? .silver : .bronze)
    }
}

/// A painted medal tinted by tier; `locked` draws it as a dark, colourless silhouette of the same art.
struct TieredMedalArt: View {
    let art: String
    let tier: MedalTier
    var locked = false
    var size: CGFloat = 58
    var glow = true

    var body: some View {
        KitImage(name: art)
            .frame(width: size, height: size)
            .modifier(MedalTierTint(tier: tier, locked: locked))
            .shadow(color: (!locked && glow) ? tier.glow.opacity(0.65) : .black.opacity(0.25),
                    radius: (!locked && glow) ? 6 : 2, y: (!locked && glow) ? 0 : 1.5)
    }
}

/// The tint itself (colorMultiply / saturation / brightness on the painted art).
struct MedalTierTint: ViewModifier {
    let tier: MedalTier
    var locked = false

    func body(content: Content) -> some View {
        if locked {
            content
                .saturation(0)
                .brightness(-0.6)
                .opacity(0.9)
        } else {
            switch tier {
            case .gold:
                content
            case .silver:
                content
                    .saturation(0)
                    .brightness(0.06)
                    .colorMultiply(Color(hex: "#EEF3FA"))
                    .contrast(1.08)
            case .bronze:
                content
                    .saturation(0.55)
                    .colorMultiply(Color(hex: "#E7A577"))
                    .contrast(1.05)
            }
        }
    }
}

extension Achievement {
    /// Bronze for the easy goals, silver for the medium ones, gold for the hard / very hard (same tiers as the
    /// gem reward, `gemMultiplier`).
    var medalTier: MedalTier {
        switch gemMultiplier {
        case ..<2: return .bronze
        case 2..<5: return .silver
        default: return .gold
        }
    }
}

/// Category tabs of the achievements screen (each fits one 3x3 grid, so there is no pager): the path
/// (levels and stars), the collections (paintings and album) and the daily / event goals.
enum AchievementCategory: Int, CaseIterable, Identifiable {
    case path, collections, daily

    var id: Int { rawValue }

    var achievements: [Achievement] {
        Achievement.allCases.filter { $0.category == self }
    }

    /// Existing tab titles (no new strings).
    var title: String {
        switch self {
        case .path: return L("tab.map")
        case .collections: return L("tab.collections")
        case .daily: return L("today.title")
        }
    }

    var art: String {
        switch self {
        case .path: return "medal_checkered"
        case .collections: return "medal_frame"
        case .daily: return "medal_calendar"
        }
    }

    var symbol: String {
        switch self {
        case .path: return "flag.checkered"
        case .collections: return "photo.artframe"
        case .daily: return "calendar"
        }
    }
}

extension Achievement {
    var category: AchievementCategory {
        switch self {
        case .firstWin, .levels10, .levels50, .levels100, .levels200, .stars3x10, .stars3x50:
            return .path
        case .firstSet, .uniqueCards50, .albumComplete, .firstPainting, .paintings10, .paintings25, .paintings50:
            return .collections
        case .login7Days, .ads25Day, .dailyPuzzle7, .raceWinFirst, .raceWin10, .starChestFirst:
            return .daily
        }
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
