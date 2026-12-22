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

    /// Same answer as the app-wide resolver (`RewardIcon`).
    static func art(for item: RewardItem) -> String? { RewardIcon.artName(item) }

    var body: some View {
        if item.id == "coins" || item.id == "gems" || item.id == "tokens" {
            TodayRewardIcon(item: item, size: size)
        } else {
            RewardIcon(item: item, size: size)
        }
    }
}

enum PaintedRewardText {
    /// The full amount grouped by the app language ("1 234" ru, "1,234" en) for coins and gems, the item's own text otherwise.
    static func amount(_ item: RewardItem, in reward: RewardBundle) -> String {
        switch item.id {
        case "coins": return CoinLabel.grouped(reward.coins)
        case "gems": return CoinLabel.grouped(reward.gems)
        default: return item.amount
        }
    }

    /// Ad ladder: one amount format for every item of a row ("x30" coins, "x3" gems, "x1" pack), coins and
    /// gems grouped by the app language; durations ("1h") stay as they are.
    static func countAmount(_ item: RewardItem, in reward: RewardBundle) -> String {
        switch item.id {
        case "coins": return "x" + CoinLabel.grouped(reward.coins)
        case "gems": return "x" + CoinLabel.grouped(reward.gems)
        default:
            var raw = item.amount
            if raw.hasPrefix("x") || raw.hasPrefix("+") { raw.removeFirst() }
            return !raw.isEmpty && raw.allSatisfy(\.isNumber) ? "x" + raw : item.amount
        }
    }
}

/// Daily task reward: what a claim really gives (round 10: the label showed "12" while the claim gave
/// 30 coins + 6 keys). The task coins always show with the coin icon. Round 14 (item 12): the pass keys show
/// with the one key icon of the whole game (`EventTokenIcon`, the same as on the win screen and the pass
/// header) and their real count: "+6" for a task, "+1" for a win. (Before, whole pass steps were drawn as the
/// `med_pass` ticket with "+1", so "+1" meant 6 keys here and 1 key on the win screen.) No pass -> the keys
/// turn into coins (LiveEvents.onTokens) and are added to the coin amount, so it never shows a dice / brush
/// token that reads as another event's currency.
struct DailyTaskRewardLabel: View {
    let tokens: Int
    var coins: Int = 0
    let pass: LiveEventDef?
    var iconSize: CGFloat = 24
    var fontSize: CGFloat = 18
    var color: Color = Theme.goldDark
    /// Coins above the keys (the narrow reward column of a task row) instead of one line.
    var stacked: Bool = false
    /// A tap or a hold on an icon explains it (off inside buttons: the tap is theirs).
    var tips: Bool = false

    var body: some View {
        Group {
            if stacked {
                VStack(alignment: .leading, spacing: 3) {
                    coinPart
                    keyPart
                }
            } else {
                HStack(spacing: 7) {
                    coinPart
                    keyPart
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityText))
    }

    /// The key amount as shown: the real number of keys, never "pass steps".
    static func keyText(_ tokens: Int) -> String { "+\(max(0, tokens))" }

    /// Coins shown for a task: its own coins plus, with no pass running, the keys at `rate` coins each.
    static func coinTotal(coins: Int, tokens: Int, passRunning: Bool, rate: Int) -> Int {
        max(0, coins) + (passRunning ? 0 : max(0, tokens) * max(0, rate))
    }

    private var coinTotal: Int {
        Self.coinTotal(coins: coins, tokens: tokens, passRunning: pass != nil,
                       rate: RemoteConfigService.shared.int(.eventTokensToCoins))
    }

    private var showsKeys: Bool { pass != nil && tokens > 0 }

    @ViewBuilder private var coinPart: some View {
        if coinTotal > 0 {
            let part = HStack(spacing: 3) {
                CoinIcon(size: iconSize)
                Text(CoinLabel.grouped(coinTotal))
                    .font(Theme.display(fontSize))
                    .foregroundColor(color)
                    .lineLimit(1)
                    .fixedSize()
            }
            if tips { part.rewardTip(id: "coins") } else { part }
        }
    }

    @ViewBuilder private var keyPart: some View {
        if showsKeys {
            let part = HStack(spacing: 3) {
                EventTokenIcon(size: iconSize, event: pass)
                Text(Self.keyText(tokens))
                    .font(Theme.display(fontSize))
                    .foregroundColor(color)
                    .lineLimit(1)
                    .fixedSize()
            }
            if tips { part.rewardTip(id: "tokens") } else { part }
        }
    }

    private var accessibilityText: String {
        var parts: [String] = []
        if coinTotal > 0 { parts.append(CoinLabel.grouped(coinTotal)) }
        if showsKeys { parts.append(LF("pass.keys", tokens)) }
        return parts.joined(separator: ", ")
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
            // 12 pt, never smaller: a caption wider than the tile ("Уровень 10" on iPhone SE) wraps.
            Text(caption)
                .font(Theme.font(12, .heavy))
                .foregroundColor(Theme.inkSoft)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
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
        // Round 14 (SE): the caption still lay on the painted rim (15 pt rim, 8 pt inset). The rim is now
        // the thin 11 pt one and the content clears it on every side.
        .padding(.horizontal, 10)
        .padding(.top, 15)
        .padding(.bottom, 13)
        // maxHeight: tiles in a row (with .fixedSize(vertical) on the row) share the tallest tile's height.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(TodayTileBackground(art: highlighted ? "panel_gold" : "ui_reward_tile",
                                        fallback: highlighted ? Theme.gold.opacity(0.4) : Theme.cream,
                                        rewardTileScale: TodayTileBackground.thinRim))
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
    /// A distinct painted medal per achievement (19 medals for 20 achievements: only the 3-star pair shares one),
    /// so a page of the grid never shows look-alike medals. The newer medals (quill, sun, key, bell) list the
    /// medal they replaced as the next candidate; `medalArt` is the last fallback.
    var distinctMedalArt: String {
        let names: [String]
        switch self {
        case .firstWin: names = ["medal_flag"]
        case .levels10: names = ["medal_checkered"]
        case .levels50: names = ["medal_key", "medal_heart"]          // levels unlock the next halls
        case .levels100: names = ["medal_beetle"]
        case .levels200: names = ["medal_crown"]
        case .firstSet: names = ["medal_cards"]
        case .uniqueCards50: names = ["medal_heart", "medal_cards"]
        case .albumComplete: names = ["medal_album"]
        case .login7Days: names = ["medal_sun", "medal_calendar"]     // daily login streak
        case .ads25Day: names = ["medal_play"]
        case .firstPainting: names = ["medal_frame"]
        case .paintings10: names = ["medal_brush"]
        case .paintings25: names = ["medal_magnifier"]
        case .paintings50: names = ["medal_quill", "medal_frame"]     // the curator's quill
        case .stars3x10, .stars3x50: names = ["medal_stars"]
        case .raceWinFirst: names = ["medal_bell", "medal_trophy"]    // event race
        case .raceWin10: names = ["medal_trophy"]
        case .starChestFirst: names = ["medal_chest"]
        case .dailyPuzzle7: names = ["medal_puzzle", "medal_calendar"]
        }
        return names.first { UIKitArt.has($0) } ?? medalArt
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
                    PaintedGlyph(systemName: isOn ? "checkmark" : "xmark")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundColor(.white)
                }
                .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.5))
            }
        }
        .frame(width: 20, height: 20)
    }
}

/// Copy-ID button face: the painted gold round button with the painted copy icon (ui_icon_copy) on it.
struct SettingsCopyGlyph: View {
    var body: some View {
        ZStack {
            if UIKitArt.has("ui_round_gold") {
                KitImage(name: "ui_round_gold")
            } else {
                Circle().fill(Theme.goldGradient)
            }
            if UIKitArt.has("ui_icon_copy") {
                KitImage(name: "ui_icon_copy").frame(width: 26, height: 26)
            } else {
                PaintedGlyph(systemName: "doc.on.doc.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(Color(hex: "#5A2A12"))
            }
        }
        .frame(width: 40, height: 40)
        .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1.5)
    }
}
