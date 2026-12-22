//
//  Components.swift
//  GameCore
//
//  Reusable SwiftUI pieces in the museum style: TopBar, PrimaryButton,
//  IconButton, Popup, CoinLabel, LivesLabel, TimerLabel, Badge, ProgressBar,
//  RarityStars, ProceduralAvatar, RewardRow. SF Symbols only, no emoji.
//

import SwiftUI

// MARK: - Time formatting

enum TimeFormat {
    /// 3d 04h · 5h 07m · 12:34 (m:ss) for short times.
    static func short(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let d = s / 86_400
        let h = (s % 86_400) / 3_600
        let m = (s % 3_600) / 60
        let sec = s % 60
        if d > 0 { return String(format: CoreLocale.text("time.d_h", fallback: "%dd %02dh"), d, h) }
        if h > 0 { return String(format: CoreLocale.text("time.h_m", fallback: "%dh %02dm"), h, m) }
        return String(format: "%d:%02d", m, sec)
    }

    /// The widest strings `short` can show for a timer that has `seconds` left (digits as 8, the widest figure):
    /// a ticking label reserves their width so it never jumps as "4d 01h" -> "23h 59m" -> "59:59".
    static func templates(_ seconds: Int) -> [String] {
        let days = max(0, seconds) / 86_400
        let dd = days >= 10 ? 88 : 8
        return [String(format: CoreLocale.text("time.d_h", fallback: "%dd %02dh"), dd, 88),
                String(format: CoreLocale.text("time.h_m", fallback: "%dh %02dm"), 88, 88),
                "88:88"]
    }

    /// Badge form for a narrow pill (home event medallion, 68 pt rail): "4d" / "1d" from one day on (the same
    /// leading unit as `short`, so "1d" on home matches "1d 06h" in the events hub; review round 13: "30h" next to
    /// "1d 06h" read as two different timers), "5h" under that, "12:34" in the last hour. Never wider than
    /// `compactTemplate`, so the pill never ends in "…".
    static func compact(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let d = s / 86_400
        let h = s / 3_600
        if d >= 1 { return String(format: CoreLocale.text("time.d_short", fallback: "%dd"), d) }
        if h > 0 { return String(format: CoreLocale.text("time.h_short", fallback: "%dh"), h) }
        return String(format: "%d:%02d", (s % 3_600) / 60, s % 60)
    }

    /// Widest strings `compact` can show (laid out hidden to fix the badge width).
    static var compactTemplates: [String] {
        [String(format: CoreLocale.text("time.d_short", fallback: "%dd"), 88),
         String(format: CoreLocale.text("time.h_short", fallback: "%dh"), 88),
         "88:88"]
    }
}

// MARK: - Short labels that must not break mid-word

/// How many lines a short label (name of a plant, card, skin, hall, achievement, tab...) may wrap to.
/// SwiftUI splits a single word that is wider than its box mid-word ("Колокольч/ик", "Postimpressionis/mus"),
/// so a one-word label gets one line and shrinks instead. Text that can break between words (a space, a
/// hyphen, or a script written without spaces: Thai, Chinese, Japanese, Korean) keeps `lines`.
enum LabelLines {
    static func limit(_ text: String, _ lines: Int = 2) -> Int {
        breakable(text) ? lines : 1
    }

    static func breakable(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.contains { s in
            switch s.value {
            case 0x20, 0x2D, 0x0A: return true          // space, hyphen, newline
            case 0x0E00...0x0EFF: return true           // Thai, Lao
            case 0x3040...0x9FFF: return true           // kana, CJK
            case 0xAC00...0xD7AF: return true           // Hangul
            default: return false
            }
        }
    }
}

extension View {
    /// `.lineLimit` for a short label: `lines` when `text` can wrap between words, otherwise one line that
    /// shrinks (never a word split in two, never "…").
    func labelLines(_ text: String, _ lines: Int = 2, minScale: CGFloat = 0.6) -> some View {
        self.lineLimit(LabelLines.limit(text, lines))
            .minimumScaleFactor(minScale)
            .allowsTightening(true)
    }
}

/// A label that switches between a few strings ("Restore" / "Wait...", "Flip" / "Next") and keeps the width of
/// the widest one, so the button around it never resizes. Font, colour, lineLimit and scale come from outside.
struct StableText: View {
    let text: String
    let variants: [String]

    init(_ text: String, variants: [String]) {
        self.text = text
        self.variants = variants
    }

    var body: some View {
        ZStack {
            ForEach(Array(variants.enumerated()), id: \.offset) { _, v in
                Text(v).hidden().accessibilityHidden(true)
            }
            Text(text)
        }
    }
}

// MARK: - Buttons

/// Main call-to-action button (bulging, SF Rounded). Plays a click and a light haptic.
struct PrimaryButton: View {
    let title: String
    var systemImage: String? = nil
    /// Painted icon (Resources/UIArt name) shown left of the title; wins over systemImage when the PNG exists.
    var art: String? = nil
    var kind: ButtonKind = .primary
    var fullWidth: Bool = false
    var fontSize: CGFloat = 20
    /// Painted icon after the title (e.g. "Restart −1" + heart).
    var trailingArt: String? = nil
    let action: () -> Void

    init(_ title: String, systemImage: String? = nil, art: String? = nil, kind: ButtonKind = .primary,
         fullWidth: Bool = false, fontSize: CGFloat = 20, trailingArt: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.art = art
        self.kind = kind
        self.fullWidth = fullWidth
        self.fontSize = fontSize
        self.trailingArt = trailingArt
        self.action = action
    }

    var body: some View {
        Button {
            ExitWatch.shared.crumb("tap \(systemImage ?? title)")
            SoundEngine.shared.play(.click)
            Haptics.shared.tap()
            action()
        } label: {
            HStack(spacing: 8) {
                if let art = art ?? systemImage.flatMap({ KitSymbol.art($0) }), UIKitArt.has(art) {
                    KitImage(name: art)
                        .frame(width: fontSize * 1.4, height: fontSize * 1.4)
                        .shadow(color: .black.opacity(0.25), radius: 1.5, x: 0, y: 1.5)
                } else if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                if let trailingArt, UIKitArt.has(trailingArt) {
                    KitImage(name: trailingArt)
                        .frame(width: fontSize * 1.2, height: fontSize * 1.2)
                        .shadow(color: .black.opacity(0.25), radius: 1.5, x: 0, y: 1.5)
                }
            }
        }
        .buttonStyle(BulgeButtonStyle(kind: kind, fullWidth: fullWidth, fontSize: fontSize))
    }
}

/// Round gold icon button (pause, settings, close...).
struct IconButton: View {
    let systemName: String
    var size: CGFloat = 44
    var kind: ButtonKind = .gold
    let action: () -> Void

    init(_ systemName: String, size: CGFloat = 44, kind: ButtonKind = .gold, action: @escaping () -> Void) {
        self.systemName = systemName
        self.size = size
        self.kind = kind
        self.action = action
    }

    var body: some View {
        Button {
            SoundEngine.shared.play(.click)
            Haptics.shared.tap()
            action()
        } label: {
            if let art = KitRound.art(for: systemName, kind: kind), UIKitArt.has(art.name) {
                ZStack {
                    KitImage(name: art.name)
                    if art.showsSymbol {
                        PaintedGlyph(systemName: systemName)
                            .font(.system(size: size * 0.4, weight: .heavy, design: .rounded))
                            .foregroundColor(Theme.ink)
                    }
                }
                .frame(width: size * 1.08, height: size * 1.08)
                .frame(width: size, height: size)
            } else {
                Image(systemName: systemName)
                    .font(.system(size: size * 0.42, weight: .heavy, design: .rounded))
                    .foregroundColor(kind.text)
                    .frame(width: size, height: size)
                    .background(
                        Circle().fill(LinearGradient(colors: [kind.top, kind.bottom], startPoint: .top, endPoint: .bottom))
                    )
                    .background(Circle().fill(kind.shadow).offset(y: 3))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 1.5))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(systemName))
    }
}

// MARK: - Currency labels

/// Gold coin drawn with shapes.
/// Event token (pass / daily tasks / events): a violet coin with a sparkle, so it does not read as a key
/// or as a gold coin. Built from the kit coin (hue-shifted) + kit sparkle; drawn shapes as a fallback.
/// Red badges visible on the home screen at once (museum controls + fame + greenhouse + bottom tab bar).
enum HomeBadgeSlot: Hashable {
    case fame, today, eventSlot, museumTask, tabCollections, tabEvents, tabShop, greenhouse
}

/// At most RC `home_badges_max` (2) red badges on the home screen, every medallion and tab counted together
/// (round 14: Fame and the Greenhouse sat outside the limit, the home showed 4 badges). Claimable things
/// (numbers) first, then dots, "today" first inside each group; the rest are hidden until the shown ones
/// are cleared.
@MainActor
enum HomeBadgeBudget {
    static var maxVisible: Int { max(0, RemoteConfigService.shared.int(.homeBadgesMax)) }

    static func visible() -> Set<HomeBadgeSlot> {
        let badges = Badges.shared
        let home = badges.homeBadges()
        func homeValue(_ p: BadgePlace) -> BadgeValue { home.contains(p) ? badges.badge(p) : .none }
        var all: [(HomeBadgeSlot, BadgeValue)] = []
        all.append((.today, homeValue(.today)))
        if Museum.shared.isUnlocked && MuseumFame.shared.hasClaimable { all.append((.fame, .count(1))) }
        all.append((.eventSlot, eventSlotValue))
        all.append((.tabCollections, badges.badge(.collections)))
        all.append((.tabEvents, badges.badge(.events)))
        let gh = Greenhouse.shared
        if gh.isUnlocked && gh.hasAction { all.append((.greenhouse, .count(max(1, gh.readyCount)))) }
        all.append((.museumTask, homeValue(.museumTask)))
        all.append((.tabShop, badges.badge(.shop)))
        return pick(all, limit: maxVisible)
    }

    /// The rule itself: numbers before dots, the given order inside each group, at most `limit` slots.
    nonisolated static func pick(_ all: [(HomeBadgeSlot, BadgeValue)], limit: Int) -> Set<HomeBadgeSlot> {
        let shown = all.filter { $0.1.isVisible }
        let counts = shown.filter { if case .count = $0.1 { return true } else { return false } }
        let dots = shown.filter { if case .count = $0.1 { return false } else { return true } }
        return Set((counts + dots).prefix(max(0, limit)).map { $0.0 })
    }

    static func allows(_ slot: HomeBadgeSlot) -> Bool { visible().contains(slot) }

    /// Same rule as the museum event slot: a ready tutorial race (claimable), else an unseen urgent event (dot).
    private static var eventSlotValue: BadgeValue {
        guard FeatureGate.shared.isRevealed(.events) else { return .none }
        let events = LiveEvents.shared
        if events.tutorialRaceStartsAt != nil, events.tutorialRace == nil || events.tutorialRaceReady {
            return events.tutorialRaceReady ? .count(1) : .none
        }
        let order: [LiveEventType] = [.race, .pass, .dig, .board, .merge, .special, .puzzleEvent, .stamp]
        let list = events.activeEvents.filter { $0.kind != nil && $0.kind != .double }
        guard let e = list.min(by: { a, b in
            (order.firstIndex(of: a.kind ?? .stamp) ?? 9) < (order.firstIndex(of: b.kind ?? .stamp) ?? 9)
        }) else { return .none }
        return events.progress(for: e).seen ? .none : .dot
    }
}

/// Set by the screenshot tests: skip delayed fly-ins / intro animations so captures are deterministic.
enum SnapshotMode {
    static var isActive = false
}

/// Event token. With art (Gemini 312) it shows the event's own token: token_snow_* (winter pass / stamps),
/// token_brush_* (dig), token_dice_* (board), token_gear_* (merge); `amount` 1 = single, 2 = pouch, 3 = chest.
/// `event` nil = pass tokens (snowflakes while a winter pass / event runs). Generic purple token otherwise.
struct EventTokenIcon: View {
    var size: CGFloat = 22
    var event: LiveEventDef? = nil
    var amount: Int = 1

    private var source: LiveEventDef? { event ?? EventArt.passTokenEvent }

    var body: some View {
        if let name = EventArt.tokenName(source, amount: amount) {
            KitImage(name: name).frame(width: size * 1.15, height: size * 1.15).frame(width: size, height: size)
        } else if let e = event, let legacy = legacyArt(e) {
            DigArt(name: legacy.art, fallback: legacy.symbol, tint: e.kind?.accent ?? Theme.gold)
                .frame(width: size, height: size)
        } else {
            generic
        }
    }

    /// Dig / board / merge art from before the token sheet (dig_brush, board_dice), SF symbol fallback.
    private func legacyArt(_ e: LiveEventDef) -> (art: String, symbol: String)? {
        switch e.kind {
        case .dig: return ("dig_brush", "paintbrush.fill")
        case .board: return ("board_dice", "dice.fill")
        case .merge: return ("merge_gear", "gearshape.fill")
        default: return nil
        }
    }

    private var generic: some View {
        ZStack {
            if UIKitArt.has("it_coin") {
                KitImage(name: "it_coin")
                    .frame(width: size * 1.15, height: size * 1.15)
                    .hueRotation(.degrees(235))
                    .saturation(1.15)
            } else {
                Circle().fill(LinearGradient(colors: [Color(hex: "#D9C2FF"), Theme.purple, Color(hex: "#4B2A86")],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                Circle().inset(by: size * 0.16).stroke(Color(hex: "#4B2A86").opacity(0.7), lineWidth: max(1, size * 0.07))
            }
            if UIKitArt.has("it_sparkle") {
                KitImage(name: "it_sparkle").frame(width: size * 0.62, height: size * 0.62)
            } else {
                Image(systemName: "sparkle")
                    .font(.system(size: size * 0.5, weight: .heavy))
                    .foregroundColor(.white)
            }
        }
        .frame(width: size, height: size)
    }
}

struct CoinIcon: View {
    var size: CGFloat = 22
    var body: some View {
        if UIKitArt.has("it_coin") {
            KitImage(name: "it_coin").frame(width: size * 1.15, height: size * 1.15).frame(width: size, height: size)
        } else {
            shapes
        }
    }
    private var shapes: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Theme.goldLight, Theme.coin, Theme.coinDark],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().inset(by: size * 0.16).stroke(Theme.coinDark.opacity(0.7), lineWidth: max(1, size * 0.07))
            Circle().inset(by: size * 0.3).fill(Theme.goldLight.opacity(0.6))
                .offset(x: -size * 0.08, y: -size * 0.08)
        }
        .frame(width: size, height: size)
    }
}

/// Coin amount in a dark pill. `onPlus` shows a "+" (opens the shop).
struct CoinLabel: View {
    let amount: Int
    var size: CGFloat = 18
    var onPlus: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 6) {
            CoinIcon(size: size + 6)
                .accessibilityHidden(true)
            // Fixed slot as wide as a 4-digit amount ("8 888"; bigger amounts are "12K" / "1.2M"):
            // 99 -> 100 -> 1 000 never resizes the pill.
            ZStack(alignment: .trailing) {
                Text(CoinLabel.format(8_888)).hidden().accessibilityHidden(true)
                // Ticks through the values (reward flights into the HUD land coin by coin).
                CompactCountingText(value: Double(amount), font: Theme.display(size), color: Theme.textOnDark)
            }
                .font(Theme.display(size))
                .foregroundColor(Theme.textOnDark)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                // VoiceOver (round 14): "Coins, 1 250" instead of a bare number.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(L("tip.coins.title")))
                .accessibilityValue(Text(CoinLabel.grouped(amount)))
            if let onPlus {
                Button(action: onPlus) {
                    PaintedGlyph(systemName: "plus.circle.fill")
                        .font(.system(size: size + 2, weight: .bold))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("\(L("tip.coins.title")): \(L("a11y.get_more"))"))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.black.opacity(0.35)))
        .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.7), lineWidth: 1.5))
        .animation(.easeOut(duration: 0.3), value: amount)
    }

    // MARK: Number format (one for the whole app)
    //
    // `grouped` - the full amount grouped by the app language: "2\u{202F}000" (ru, narrow no-break space),
    //   "2,000" (en), "2.000" (de), Arabic digits in ar like every other number the app formats for ar.
    //   Shop rows, prices, reward rows, results, stats: everything that has room.
    // `format` / `compact` - the HUD format where space is tight (coin / gem pills, the win-screen counter):
    //   below 10,000 exactly `grouped`; then whole thousands "20K" / "123K" (never "20.0K" vs "20,0K"),
    //   then millions with at most one decimal in the language's separator ("1.2M" en, "1,2M" de).
    //   Coins and gems use the same rule, so the HUD never shows "20.0K" next to "2,010".

    private static let formatterLock = NSLock()
    private static var formatterCache: [String: NumberFormatter] = [:]

    /// Cached decimal formatter of `locale` (NumberFormatter is costly; the HUD re-renders often).
    private static func formatter(_ locale: Locale, fractionDigits: Int) -> NumberFormatter {
        let key = "\(locale.identifier)|\(fractionDigits)"
        formatterLock.lock(); defer { formatterLock.unlock() }
        if let f = formatterCache[key] { return f }
        let f = NumberFormatter()
        f.locale = locale
        f.numberStyle = .decimal
        f.usesGroupingSeparator = true
        f.minimumFractionDigits = fractionDigits
        f.maximumFractionDigits = fractionDigits
        // Space-grouping languages (ru, uk, fr, ...): one narrow no-break space everywhere, whichever space
        // the OS's CLDR uses, so "2 000" never breaks across lines and looks the same on every iOS.
        if let sep = f.groupingSeparator, sep.unicodeScalars.allSatisfy({ $0.properties.isWhitespace }) {
            f.groupingSeparator = "\u{202F}"
        }
        formatterCache[key] = f
        return f
    }

    /// Full amount grouped by the app language: "20\u{202F}000" (ru), "20,000" (en), "20.000" (de).
    static func grouped(_ n: Int, locale: Locale = CoreLocale.locale) -> String {
        formatter(locale, fractionDigits: 0).string(from: NSNumber(value: n)) ?? "\(n)"
    }

    /// HUD format: "980", "2,010", "20K", "123K", "1.2M" (digits and separators of the app language).
    static func compact(_ n: Int, locale: Locale = CoreLocale.locale) -> String {
        let a = abs(n)
        if a < 10_000 { return grouped(n, locale: locale) }
        if a < 1_000_000 { return grouped(n / 1_000, locale: locale) + "K" }
        let tenths = n / 100_000                           // floor: a balance is never shown larger than it is
        if tenths % 10 == 0 { return grouped(tenths / 10, locale: locale) + "M" }
        let f = formatter(locale, fractionDigits: 1)
        return (f.string(from: NSNumber(value: Double(tenths) / 10)) ?? "\(Double(tenths) / 10)") + "M"
    }

    /// The HUD format (`compact`). Use `grouped` anywhere there is room for the full amount.
    static func format(_ n: Int) -> String { compact(n) }
}

/// Cut gem outline (crown + pavilion) for the hard currency icon.
struct GemShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height, x = rect.minX, y = rect.minY
        var p = Path()
        p.move(to: CGPoint(x: x + w * 0.22, y: y + h * 0.12))
        p.addLine(to: CGPoint(x: x + w * 0.78, y: y + h * 0.12))
        p.addLine(to: CGPoint(x: x + w, y: y + h * 0.38))
        p.addLine(to: CGPoint(x: x + w * 0.5, y: y + h * 0.95))
        p.addLine(to: CGPoint(x: x, y: y + h * 0.38))
        p.closeSubpath()
        return p
    }
}

/// Hard currency «Кристаллы» drawn with shapes (no emoji).
struct GemIcon: View {
    var size: CGFloat = 22
    var body: some View {
        Group {
            if UIKitArt.has("it_gem") {
                KitImage(name: "it_gem").frame(width: size * 1.2, height: size * 1.2).frame(width: size, height: size)
            } else {
                shapes
            }
        }
        .accessibilityLabel(Text(CoreLocale.text("common.gems", fallback: "Gems")))
    }
    private var shapes: some View {
        ZStack {
            GemShape()
                .fill(LinearGradient(colors: [Color(hex: "#B9F3FF"), Color(hex: "#3FB6E8"), Color(hex: "#2A5FB8")],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            GemShape()
                .stroke(Color(hex: "#1D3F7A").opacity(0.8), lineWidth: max(1, size * 0.06))
            Path { p in
                p.move(to: CGPoint(x: size * 0.0, y: size * 0.38))
                p.addLine(to: CGPoint(x: size, y: size * 0.38))
                p.move(to: CGPoint(x: size * 0.36, y: size * 0.12))
                p.addLine(to: CGPoint(x: size * 0.5, y: size * 0.95))
                p.addLine(to: CGPoint(x: size * 0.64, y: size * 0.12))
            }
            .stroke(Color.white.opacity(0.55), lineWidth: max(0.8, size * 0.04))
        }
        .frame(width: size, height: size)
        .accessibilityLabel(Text(CoreLocale.text("common.gems", fallback: "Gems")))
    }
}

/// Gem amount in a dark pill. `onPlus` shows a "+" (opens the shop on the gems tab).
struct GemLabel: View {
    let amount: Int
    var size: CGFloat = 18
    var onPlus: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 6) {
            GemIcon(size: size + 6)
                .accessibilityHidden(true)
            // Fixed slot as wide as a 4-digit amount ("8 888"; bigger amounts are "12K" / "1.2M"):
            // 99 -> 100 -> 1 000 never resizes the pill.
            ZStack(alignment: .trailing) {
                Text(CoinLabel.format(8_888)).hidden().accessibilityHidden(true)
                // Ticks through the values (reward flights into the HUD land coin by coin).
                CompactCountingText(value: Double(amount), font: Theme.display(size), color: Theme.textOnDark)
            }
                .font(Theme.display(size))
                .foregroundColor(Theme.textOnDark)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                // VoiceOver (round 14): "Gems, 146" instead of a bare number.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(L("common.gems")))
                .accessibilityValue(Text(CoinLabel.grouped(amount)))
            if let onPlus {
                Button(action: onPlus) {
                    PaintedGlyph(systemName: "plus.circle.fill")
                        .font(.system(size: size + 2, weight: .bold))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("\(L("common.gems")): \(L("a11y.get_more"))"))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.black.opacity(0.35)))
        .overlay(Capsule().strokeBorder(Color(hex: "#3FB6E8").opacity(0.8), lineWidth: 1.5))
        .animation(.easeOut(duration: 0.3), value: amount)
    }
}

/// "VIP" crown badge (Restorers Club member frame), shown in the top bar while VIP is active.
struct VIPBadge: View {
    var size: CGFloat = 16
    var body: some View {
        HStack(spacing: 3) {
            PaintedGlyph(systemName: "crown.fill")
                .font(.system(size: size, weight: .heavy))
            Text("VIP")
                .font(Theme.font(size * 0.85, .heavy))
        }
        .foregroundColor(Theme.ink)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(Theme.goldGradient))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.8), lineWidth: 1.2))
        .accessibilityLabel(Text(CoreLocale.text("vip.group_name", fallback: "Restorers Club")))
    }
}

/// Lives: heart with the count (or infinity) and the timer to the next life.
struct LivesLabel: View {
    @ObservedObject private var economy = Economy.shared
    var size: CGFloat = 18
    var onTap: (() -> Void)? = nil

    init(size: CGFloat = 18, onTap: (() -> Void)? = nil) {
        self.size = size
        self.onTap = onTap
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            HStack(spacing: 6) {
                ZStack {
                    let infiniteArt = economy.hasUnlimitedLives && UIKitArt.has("it_heart_infinite")
                    SymbolArt("heart.fill", art: infiniteArt ? "it_heart_infinite" : "it_heart", size: (size + 8) * 0.8, color: Theme.heart)
                    if infiniteArt {
                        EmptyView()
                    } else if economy.hasUnlimitedLives {
                        Image(systemName: "infinity")
                            .font(.system(size: size * 0.6, weight: .heavy))
                            .foregroundColor(.white)
                    } else {
                        Text("\(economy.lives)")
                            .font(Theme.display(size * 0.8))
                            .foregroundColor(.white)
                    }
                }
                // One fixed slot for the timer and "Full": the pill keeps its width when lives refill or run out.
                let full = L("lives.full_short")
                let shown: String = {
                    if let until = economy.unlimitedLivesUntil { return TimeFormat.short(Int(until.timeIntervalSinceNow)) }
                    if let secs = economy.secondsToNextLife() { return TimeFormat.short(secs) }
                    return full
                }()
                // Regen timer is under an hour ("29:59"); unlimited lives may show hours / days for their whole run.
                let tpl: [String] = economy.unlimitedLivesUntil != nil
                    ? TimeFormat.templates(Int(economy.unlimitedLivesUntil?.timeIntervalSinceNow ?? 0))
                    : ["88:88"]
                ZStack(alignment: .leading) {
                    ForEach(Array(tpl.enumerated()), id: \.offset) { _, t in
                        Text(t).hidden().accessibilityHidden(true)
                    }
                    Text(full).hidden().accessibilityHidden(true)
                    Text(shown)
                }
                    .font(Theme.font(size * 0.85, .bold))
                    .foregroundColor(Theme.textOnDark)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.black.opacity(0.35)))
            .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.7), lineWidth: 1.5))
            .contentShape(Capsule())
            .onTapGesture { onTap?() }
            // Hold to explain (UI/InfoTip.swift); the tap still opens the lives screen.
            .infoTip(LF("tip.lives", Int(economy.lifeRegenSeconds / 60), economy.maxLives),
                     title: L("tip.lives.title"), id: "lives", longPress: true)
            // VoiceOver (round 14): "Lives, 4" / "Lives, unlimited".
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(L("lives.title")))
            .accessibilityValue(Text(economy.hasUnlimitedLives ? L("lives.unlimited") : "\(economy.lives)"))
            .accessibilityAddTraits(onTap == nil ? [] : .isButton)
        }
    }
}

/// Countdown to a date, refreshed every second. Calls `onFinish` once when it reaches zero.
struct TimerLabel: View {
    let until: Date
    var prefix: String? = nil
    var font: Font = Theme.font(16, .bold)
    var color: Color = Theme.textOnDark
    var systemImage: String? = "clock.fill"
    var onFinish: (() -> Void)? = nil
    @State private var finished = false

    init(until: Date, prefix: String? = nil, font: Font = Theme.font(16, .bold), color: Color = Theme.textOnDark,
         systemImage: String? = "clock.fill", onFinish: (() -> Void)? = nil) {
        self.until = until
        self.prefix = prefix
        self.font = font
        self.color = color
        self.systemImage = systemImage
        self.onFinish = onFinish
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = Int(until.timeIntervalSince(context.date).rounded(.up))
            HStack(spacing: 4) {
                if let systemImage { PaintedGlyph(systemName: systemImage) }
                if let prefix { Text(prefix) }
                // Fixed width: the widest form of the timer is laid out hidden underneath.
                let tpl = TimeFormat.templates(left)
                ZStack(alignment: .leading) {
                    Text(tpl[0]).hidden().accessibilityHidden(true)
                    Text(tpl[1]).hidden().accessibilityHidden(true)
                    Text(tpl[2]).hidden().accessibilityHidden(true)
                    Text(TimeFormat.short(left))
                }
                .monospacedDigit()
            }
            .font(font)
            .foregroundColor(color)
            .onChange(of: left <= 0) { done in
                if done && !finished {
                    finished = true
                    onFinish?()
                }
            }
        }
    }
}

// MARK: - Badge

/// Red notification badge with a number or short text. Hidden when count is 0.
struct Badge: View {
    var text: String

    init(count: Int) { self.text = count > 99 ? "99+" : (count > 0 ? "\(count)" : "") }
    init(text: String) { self.text = text }

    var body: some View {
        if !text.isEmpty {
            Text(text)
                .font(Theme.font(12, .heavy))
                .foregroundColor(.white)
                .padding(.horizontal, 6)
                .frame(minWidth: 20, minHeight: 20)
                .background(Capsule().fill(Theme.red))
                .overlay(Capsule().strokeBorder(Color.white, lineWidth: 1.5))
        }
    }
}

// MARK: - Top bar

/// Home top bar: lives with timer, gems (+ opens the gems tab), coins (+ opens shop), settings.
/// VIP members get a gold frame and a crown badge. `onGemsTap` defaults to `onCoinsTap`.
struct TopBar: View {
    @ObservedObject private var economy = Economy.shared
    /// Reward flights into the counters (UI/LiveJuice.swift): the numbers wait for the coins to land.
    @ObservedObject private var flight = RewardFlight.shared
    var onCoinsTap: () -> Void = {}
    var onLivesTap: () -> Void = {}
    var onSettingsTap: (() -> Void)? = nil
    var onGemsTap: (() -> Void)? = nil
    var onVIPTap: (() -> Void)? = nil

    init(onCoinsTap: @escaping () -> Void = {}, onLivesTap: @escaping () -> Void = {}, onSettingsTap: (() -> Void)? = nil,
         onGemsTap: (() -> Void)? = nil, onVIPTap: (() -> Void)? = nil) {
        self.onCoinsTap = onCoinsTap
        self.onLivesTap = onLivesTap
        self.onSettingsTap = onSettingsTap
        self.onGemsTap = onGemsTap
        self.onVIPTap = onVIPTap
    }

    var body: some View {
        // The counters keep fixed-width slots (no jumping digits), so on narrow phones the whole row steps
        // down a size instead of growing past the screen edge (iPhone 16: lives pill and gear were cut).
        ViewThatFits(in: .horizontal) {
            bar(16, gear: 38, spacing: 8)
            bar(14, gear: 34, spacing: 6)
            bar(12, gear: 30, spacing: 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .overlay(alignment: .bottom) {
            if economy.isVIP {
                Rectangle().fill(Theme.goldGradient).frame(height: 2).padding(.horizontal, 12)
            }
        }
    }

    @ViewBuilder
    private func bar(_ size: CGFloat, gear: CGFloat, spacing: CGFloat) -> some View {
        let gemsTap = onGemsTap ?? onCoinsTap
        HStack(spacing: spacing) {
            LivesLabel(size: size, onTap: onLivesTap)
            if economy.isVIP {
                VIPBadge(size: size - 3)
                    .onTapGesture { onVIPTap?() }
            }
            Spacer(minLength: 2)
            // Round 3 (progressive shop): the gem counter appears with the Gems tab (or once the player has gems).
            if economy.gems > 0 || (RemoteConfigService.shared.json(.shopRevealLevels, as: ShopReveal.self) ?? ShopReveal())
                .gemsOpen(maxLevel: economy.maxLevel) {
                GemLabel(amount: flight.shown(.gems, balance: economy.gems), size: size, onPlus: gemsTap)
                    .hudAnchor(.gems, size: size)
                    .hudHop(.gems)
                    .onTapGesture { gemsTap() }
                    .infoTip(L("tip.gems"), title: L("common.gems"), id: "gems", longPress: true)
            }
            CoinLabel(amount: flight.shown(.coins, balance: economy.coins), size: size, onPlus: onCoinsTap)
                .hudAnchor(.coins, size: size)
                .hudHop(.coins)
                .onTapGesture { onCoinsTap() }
                .infoTip(L("tip.coins"), title: L("tip.coins.title"), id: "coins", longPress: true)
            if let onSettingsTap {
                IconButton("gearshape.fill", size: gear, action: onSettingsTap)
            }
        }
    }
}

// MARK: - Popup

/// Modal popup: dimmed background, cream panel with gold frame, title ribbon, close button.
struct Popup<Content: View>: View {
    let title: String
    var onClose: (() -> Void)? = nil
    /// Grey torn banner (ui_fail_banner) instead of the burgundy ribbon: fail / rescue screens.
    var fail: Bool = false
    let content: Content

    init(title: String, onClose: (() -> Void)? = nil, fail: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.onClose = onClose
        self.fail = fail
        self.content = content()
    }

    var body: some View {
        // docs/15 rule 9: the panel is the window width - 2 x 16 (at most 520 pt on iPad), centred, and the close
        // button stays >= 10 pt inside the screen. The width comes from PopupMetrics (window clamped to the
        // screen): a home screen behind the popup that is wider than the window widened the old
        // `.padding(.horizontal, 24)` layout and the frame ran to the screen edges (round 10).
        GeometryReader { geo in
            let panelWidth = PopupMetrics.panelWidth(geo.size.width)
            ZStack {
                Theme.dim.ignoresSafeArea()
                    .onTapGesture { onClose?() }
                content
                    .padding(.top, 34)
                    .frame(maxWidth: .infinity)
                    .kitPanel(.popup)
                    .overlay(alignment: .top) {
                        if fail && UIKitArt.has("ui_fail_banner") {
                            KitFailBanner(title: title).offset(y: -44)
                        } else {
                            // panelWidth - 40 (was - 88): on the SE (343 pt panel) long ru titles ("Стартовое
                            // предложение", "Сезон скоро закончится") ended in "…" at the 12 pt floor (round 12).
                            // The tail tip may tuck under the close button; the title stays whole.
                            KitRibbon(title: title)
                                .frame(maxWidth: max(200, panelWidth - 40))
                                .offset(y: -24)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if let onClose {
                            IconButton("xmark", size: 36, kind: .red, action: onClose)
                                // At most 6 pt past the panel corner: >= 10 pt from the screen edge.
                                .offset(x: PopupMetrics.closeOverhang, y: -10)
                        }
                    }
                    .frame(width: panelWidth)
                    // Taller than the screen (iPhone SE): the whole panel shrinks to fit, ribbon included,
                    // instead of running off the bottom (review round 12, CompactFit.swift).
                    .shrinkToFit(height: geo.size.height, margin: 56)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .transition(.scale(scale: 0.85).combined(with: .opacity))
    }
}

/// Shared popup geometry (docs/15 rule 9): 16 pt side margin on phones, a 520 pt panel on iPad, close button
/// 6 pt past the panel corner (so 10 pt inside the screen). The available width is clamped to the screen width,
/// so a parent laid out wider than the window (an overflowing home screen behind the popup) cannot push the
/// frame to the screen edges.
enum PopupMetrics {
    static let screenMargin: CGFloat = 16
    static let maxPanelWidth: CGFloat = 520
    static let closeOverhang: CGFloat = 6

    static func visibleWidth(_ available: CGFloat) -> CGFloat {
        let screen = UIScreen.main.bounds.width
        guard available > 0 else { return screen }
        return screen > 0 ? min(available, screen) : available
    }

    static func panelWidth(_ available: CGFloat, max cap: CGFloat = maxPanelWidth) -> CGFloat {
        Swift.max(200, Swift.min(visibleWidth(available) - 2 * screenMargin, cap))
    }
}

// MARK: - Progress

/// Rounded progress bar (0...1) with a gold frame and optional label.
struct ProgressBar: View {
    let value: Double
    var height: CGFloat = 18
    var tint: Color = Theme.green
    var label: String? = nil

    var body: some View {
        GeometryReader { geo in
            let art = UIKitArt.has("ui_progress_track") && UIKitArt.has("ui_progress_fill")
            ZStack(alignment: .leading) {
                if art {
                    PillArt(name: "ui_progress_track")
                    Group {
                        if tint == Theme.green {
                            PillArt(name: "ui_progress_fill")
                        } else {
                            Capsule().fill(LinearGradient(colors: [tint.opacity(0.85), tint], startPoint: .top, endPoint: .bottom))
                                .overlay(Capsule().strokeBorder(Color.black.opacity(0.45), lineWidth: 1.5))
                        }
                    }
                        .padding(.horizontal, height * 0.16)
                        .padding(.vertical, height * 0.2)
                        .frame(width: max(height, geo.size.width * CGFloat(min(1, max(0, value)))))
                        .opacity(value > 0 ? 1 : 0)
                } else {
                    Capsule().fill(Color.black.opacity(0.3))
                    Capsule()
                        .fill(LinearGradient(colors: [tint.opacity(0.85), tint], startPoint: .top, endPoint: .bottom))
                        .frame(width: max(height, geo.size.width * CGFloat(min(1, max(0, value)))))
                        .opacity(value > 0 ? 1 : 0)
                }
                if let label {
                    Text(label)
                        .font(Theme.display(height * 0.65))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.5), radius: 0, x: 0, y: 1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(height: height)
        .overlay {
            if !UIKitArt.has("ui_progress_track") { Capsule().strokeBorder(Theme.gold, lineWidth: 2) }
        }
        .animation(.easeOut(duration: 0.4), value: value)
    }
}

/// 1...5 stars in the rarity color: painted ui_star_rarity_1..5 (silver, green, blue, purple, gold), SF fallback.
struct RarityStars: View {
    let rarity: Int
    var size: CGFloat = 12

    var body: some View {
        let tier = max(1, min(5, rarity))
        let art = "ui_star_rarity_\(tier)"
        HStack(spacing: 1) {
            ForEach(0..<tier, id: \.self) { _ in
                if UIKitArt.has(art) {
                    KitImage(name: art)
                        .frame(width: size * 1.2, height: size * 1.2)
                } else {
                    Image(systemName: "star.fill")
                        .font(.system(size: size, weight: .bold))
                        .foregroundColor(Theme.rarityColor(rarity))
                        .shadow(color: .black.opacity(0.35), radius: 0, x: 0, y: 1)
                }
            }
        }
    }
}

// MARK: - Procedural avatar

/// Avatar from AvatarParams (race bots, league, profile). Review r10: a painted bug portrait (species / visitor /
/// legendary sprite picked deterministically from the params) on a hue-tinted round plate in a frame; the old
/// shape + pattern + initials look stays only as the fallback when no sprite art is bundled.
struct ProceduralAvatar: View {
    let params: AvatarParams
    var size: CGFloat = 44
    /// Explicit sprite id (e.g. from `distinctSprites` so a podium never shows two alike); nil = from params.
    var sprite: String? = nil
    /// Frame colour (league tier); gold by default.
    var ring: Color = Theme.gold

    /// Sprite ids that can stand for a rival, in a fixed order (only those with bundled art are used).
    static let spritePool: [String] = [
        "ant", "ladybug", "bee", "longhorn", "scarab", "caterpillar",
        "visitor_beetle", "visitor_grandma", "visitor_kid", "visitor_critic",
        "leg_golden_ladybug", "leg_clockwork_longhorn", "leg_crystal_dragonfly",
        "leg_snowflake_ant", "leg_spring_caterpillar", "leg_faberge_scarab"
    ]

    private static var available: [String] { spritePool.filter { BugSprites.has($0) } }

    private static func baseIndex(_ p: AvatarParams, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let h = Int((p.hue * 1000).rounded()) + Int((p.accentHue * 100).rounded()) * 7 + p.pattern * 5 + p.shape * 3
        return ((h % count) + count) % count
    }

    /// The deterministic portrait for these params (nil when no sprite art is bundled).
    static func spriteId(for p: AvatarParams) -> String? {
        let pool = available
        guard !pool.isEmpty else { return nil }
        return pool[baseIndex(p, count: pool.count)]
    }

    /// Portraits for a group shown together (podium, lobby): same picks as `spriteId`, but a clash moves on to the
    /// next free portrait in the pool, so no two visible avatars look alike.
    static func distinctSprites(_ list: [AvatarParams]) -> [String?] {
        let pool = available
        guard !pool.isEmpty else { return list.map { _ in nil } }
        var used = Set<String>()
        var out: [String?] = []
        for p in list {
            var i = baseIndex(p, count: pool.count)
            var tries = 0
            while used.contains(pool[i]) && tries < pool.count {
                i = (i + 1) % pool.count
                tries += 1
            }
            used.insert(pool[i])
            out.append(pool[i])
        }
        return out
    }

    var body: some View {
        if let id = sprite ?? Self.spriteId(for: params), let img = BugSprites.image(id, pose: "master") {
            portrait(img)
        } else {
            legacy
        }
    }

    private func portrait(_ img: Image) -> some View {
        let light = Theme.hueColor(params.hue, saturation: 0.30, brightness: 0.98)
        let deep = Theme.hueColor(params.hue, saturation: 0.60, brightness: 0.70)
        return ZStack {
            Circle()
                .fill(RadialGradient(colors: [light, deep], center: UnitPoint(x: 0.5, y: 0.4),
                                     startRadius: 1, endRadius: size * 0.62))
            img.resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: size * 0.9, height: size * 0.9)
                .shadow(color: .black.opacity(0.3), radius: 1, x: 0, y: 1)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(ring, lineWidth: max(2, size * 0.07)))
        .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 1).padding(max(2, size * 0.07)))
        .frame(width: size, height: size)
    }

    @ViewBuilder
    private var legacy: some View {
        let main = Theme.hueColor(params.hue)
        let accent = Theme.hueColor(params.accentHue, saturation: 0.6, brightness: 0.65)
        ZStack {
            avatarShape.fill(LinearGradient(colors: [main, main.opacity(0.75)], startPoint: .top, endPoint: .bottom))
            Canvas { ctx, canvasSize in
                drawPattern(ctx: ctx, size: canvasSize, color: accent)
            }
            .clipShape(avatarShape)
            Text(params.initials)
                .font(Theme.font(size * 0.42, .heavy))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.5), radius: 0, x: 0, y: 1)
            avatarShape.stroke(ring, lineWidth: max(1.5, size * 0.06))
        }
        .frame(width: size, height: size)
    }

    private var avatarShape: AnyShape {
        switch params.shape % 4 {
        case 0: return AnyShape(Circle())
        case 1: return AnyShape(RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
        case 2: return AnyShape(PolygonShape(sides: 6))
        default: return AnyShape(ShieldShape())
        }
    }

    private func drawPattern(ctx: GraphicsContext, size: CGSize, color: Color) {
        let w = size.width
        let shading = GraphicsContext.Shading.color(color.opacity(0.55))
        switch params.pattern % 6 {
        case 1: // dots
            for i in 0..<3 { for j in 0..<3 {
                let r = CGRect(x: w * (0.15 + 0.3 * CGFloat(i)), y: w * (0.15 + 0.3 * CGFloat(j)), width: w * 0.1, height: w * 0.1)
                ctx.fill(Path(ellipseIn: r), with: shading)
            } }
        case 2: // stripes
            for i in 0..<4 {
                let r = CGRect(x: 0, y: w * (0.1 + 0.25 * CGFloat(i)), width: w, height: w * 0.09)
                ctx.fill(Path(r), with: shading)
            }
        case 3: // spots
            ctx.fill(Path(ellipseIn: CGRect(x: w * 0.1, y: w * 0.55, width: w * 0.3, height: w * 0.3)), with: shading)
            ctx.fill(Path(ellipseIn: CGRect(x: w * 0.6, y: w * 0.1, width: w * 0.25, height: w * 0.25)), with: shading)
        case 4: // zigzag
            var p = Path()
            p.move(to: CGPoint(x: 0, y: w * 0.75))
            for i in 1...6 {
                p.addLine(to: CGPoint(x: w * CGFloat(i) / 6, y: i % 2 == 0 ? w * 0.75 : w * 0.6))
            }
            ctx.stroke(p, with: shading, lineWidth: w * 0.07)
        case 5: // stars (small diamonds)
            for (x, y) in [(0.2, 0.2), (0.75, 0.3), (0.3, 0.78), (0.8, 0.8)] {
                var d = Path()
                let cx = w * CGFloat(x)
                let cy = w * CGFloat(y)
                let r = w * 0.07
                d.move(to: CGPoint(x: cx, y: cy - r))
                d.addLine(to: CGPoint(x: cx + r, y: cy))
                d.addLine(to: CGPoint(x: cx, y: cy + r))
                d.addLine(to: CGPoint(x: cx - r, y: cy))
                d.closeSubpath()
                ctx.fill(d, with: shading)
            }
        default:
            break
        }
    }
}

/// Regular polygon.
struct PolygonShape: Shape {
    var sides: Int
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let n = max(3, sides)
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        for i in 0..<n {
            let a = Double(i) / Double(n) * 2 * Double.pi - Double.pi / 2
            let pt = CGPoint(x: c.x + r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

/// Heraldic shield.
struct ShieldShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width
        let h = rect.height
        p.move(to: CGPoint(x: rect.minX + w * 0.1, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - w * 0.1, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + h * 0.15), control: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + h * 0.5))
        p.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.minY + h * 0.85))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY + h * 0.5), control: CGPoint(x: rect.minX, y: rect.minY + h * 0.85))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + h * 0.15))
        p.addQuadCurve(to: CGPoint(x: rect.minX + w * 0.1, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Reward row

/// One item of a reward for display (icon + amount).
struct RewardItem: Identifiable, Equatable {
    var id: String
    var systemImage: String
    var amount: String
    var color: Color
    /// Painted icon in Resources/UIArt (SF Symbol fallback).
    var art: String? = nil
}

// MARK: - Reward icon (one resolver: reward kind -> painted art)

/// The one place that says which painted art (Resources/UIArt) shows a reward kind. Every reward surface
/// (reward rows, fame levels, ladders, passes, events, shop, wheel, daily calendar) draws through
/// `RewardIcon` / `RewardIcon.artName(_:)`; the SF Symbol in `RewardItem.systemImage` is only the last
/// fallback when no PNG of the list ships.
struct RewardIcon: View {
    let item: RewardItem
    var size: CGFloat = 24

    /// Painted candidates per RewardItem id, best first.
    static func candidates(for id: String) -> [String] {
        switch id {
        case "coins": return ["it_coin", "it_coins_stack"]
        case "gems": return ["it_gem", "it_gems_pile"]
        case "lives": return ["it_heart"]
        case "unlimited": return ["it_heart_infinite", "it_heart"]
        case "booster_random": return ["board_mystery", "it_icon_gift"]
        case "stars": return ["icon_blestki", "it_sparkle"]
        case "tokens": return ["it_sparkle"]
        case "card": return ["medal_cards"]
        case "skin": return ["medal_beetle", "medal_brush"]
        case "joker": return ["medal_stars", "medal_cards"]
        case "photo": return ["medal_frame"]
        case "frame": return ["it_frame_gold", "medal_frame"]
        case "decor": return ["decor_lamp", "decor_statue"]
        case "chest": return ["ui_chest_wood", "ui_chest_silver"]
        case "seal": return ["stamp_star", "stamp_crown"]
        case "seeds": return ["gh_seed_t5", "gh_seed_t4", "gh_seed_gift"]
        case "nectar": return ["gh_icon_nectar"]
        case "rolls": return ["board_dice", "token_dice_3", "dice_front"]
        default:
            if id.hasPrefix("booster_"), let b = BoosterID(rawValue: String(id.dropFirst("booster_".count))) {
                return [b.artName]
            }
            if id.hasPrefix("pack_"), let p = PackType(rawValue: String(id.dropFirst("pack_".count))) {
                return [p.artName, "it_pack_blue"]
            }
            return ["it_icon_gift"]
        }
    }

    /// First shipped art of `id` (nil -> SF fallback).
    static func art(for id: String) -> String? {
        candidates(for: id).first(where: { UIKitArt.has($0) })
    }

    /// The legendary frame cosmetics have their own painted frame; others the gold frame.
    static func frameArt(_ frameID: String?) -> String? {
        let id = frameID ?? ""
        let own: String?
        if id.contains("faberge") { own = "sc_faberge" }
        else if id.contains("cherubs") { own = "sc_cherubs" }
        else if id.contains("aurora") { own = "sc_aurora" }
        else { own = nil }
        if let own, UIKitArt.has(own) { return own }
        return art(for: "frame")
    }

    /// Art for an item: its own art (booster / pack / frame chosen by `displayItems`) when shipped, else the kind's.
    static func artName(_ item: RewardItem) -> String? {
        if let a = item.art, UIKitArt.has(a) { return a }
        return art(for: item.id)
    }

    /// Hollow frame art gets a little painted canvas inside, so it never reads as an empty white box.
    private static func isHollowFrame(_ art: String) -> Bool {
        art.hasPrefix("it_frame_") || art.hasPrefix("sc_faberge") || art.hasPrefix("sc_cherubs") || art.hasPrefix("sc_aurora")
    }

    var body: some View {
        Group {
            if item.id == "coins" {
                CoinIcon(size: size)
            } else if item.id == "gems" {
                GemIcon(size: size)
            } else if item.id == "tokens" {
                EventTokenIcon(size: size)
            } else if let art = Self.artName(item) {
                ZStack {
                    if Self.isHollowFrame(art) {
                        RoundedRectangle(cornerRadius: size * 0.06)
                            .fill(LinearGradient(colors: [Color(hex: "#9FD3E8"), Color(hex: "#E9D9A6"), Color(hex: "#6E9A4E")],
                                                 startPoint: .top, endPoint: .bottom))
                            .frame(width: size * 0.62, height: size * 0.78)
                    }
                    KitImage(name: art)
                }
                // Painted item PNGs carry more transparent margin than the coin: a bit larger than CoinIcon.
                .frame(width: size * 1.25, height: size * 1.25)
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1.5)
            } else {
                PaintedGlyph(systemName: item.systemImage)
                    .font(.system(size: size * 0.8, weight: .bold))
                    .foregroundColor(item.color)
                    .frame(width: size, height: size)
            }
        }
    }
}

extension RewardBundle {
    /// Display items for reward rows; `art` comes from `RewardIcon` (SF Symbol only as the last fallback).
    var displayItems: [RewardItem] {
        var out: [RewardItem] = []
        if coins > 0 { out.append(RewardItem(id: "coins", systemImage: "circle.circle.fill", amount: CoinLabel.grouped(coins), color: Theme.coin, art: RewardIcon.art(for: "coins"))) }
        if lives > 0 { out.append(RewardItem(id: "lives", systemImage: "heart.fill", amount: "+\(lives)", color: Theme.heart, art: RewardIcon.art(for: "lives"))) }
        if unlimitedLivesMinutes > 0 {
            let text = unlimitedLivesMinutes >= 60
                ? String(format: CoreLocale.text("time.h_short", fallback: "%dh"), unlimitedLivesMinutes / 60)
                : String(format: CoreLocale.text("time.m_short", fallback: "%dm"), unlimitedLivesMinutes)
            out.append(RewardItem(id: "unlimited", systemImage: "infinity.circle.fill", amount: text, color: Theme.heart, art: RewardIcon.art(for: "unlimited")))
        }
        for key in boosters.keys.sorted() where key == "random" && (boosters[key] ?? 0) > 0 {
            out.append(RewardItem(id: "booster_random", systemImage: "questionmark.circle.fill", amount: "x\(boosters[key] ?? 0)", color: Theme.accent, art: RewardIcon.art(for: "booster_random")))
        }
        for b in BoosterID.allCases where boosterCount(b) > 0 {
            out.append(RewardItem(id: "booster_\(b.rawValue)", systemImage: b.symbolName, amount: "x\(boosterCount(b))", color: Theme.accent, art: RewardIcon.art(for: "booster_\(b.rawValue)")))
        }
        for p in PackType.allCases where packCount(p) > 0 {
            let color: Color
            switch p {
            case .gold: color = Theme.gold
            case .rare: color = Theme.blue
            default: color = Theme.green
            }
            out.append(RewardItem(id: "pack_\(p.rawValue)", systemImage: "rectangle.stack.fill", amount: "x\(packCount(p))", color: color, art: RewardIcon.art(for: "pack_\(p.rawValue)")))
        }
        if stars + blestki > 0 { out.append(RewardItem(id: "stars", systemImage: "sparkles", amount: "\(stars + blestki)", color: Theme.goldLight, art: RewardIcon.art(for: "stars"))) }
        if eventTokens > 0 { out.append(RewardItem(id: "tokens", systemImage: "sparkle", amount: "\(eventTokens)", color: Theme.purple, art: RewardIcon.art(for: "tokens"))) }
        if !cards.isEmpty || exclusiveCard {
            out.append(RewardItem(id: "card", systemImage: "rectangle.portrait.fill", amount: "x\(max(1, cards.count))", color: Theme.purple, art: RewardIcon.art(for: "card")))
        }
        if gems > 0 { out.append(RewardItem(id: "gems", systemImage: "diamond.fill", amount: CoinLabel.grouped(gems), color: Theme.blue, art: RewardIcon.art(for: "gems"))) }
        if !skins.isEmpty {
            out.append(RewardItem(id: "skin", systemImage: "paintbrush.pointed.fill", amount: "x\(skins.count)", color: Theme.purple, art: RewardIcon.art(for: "skin")))
        }
        let jokerCount = jokers.values.reduce(0, +)
        if jokerCount > 0 {
            out.append(RewardItem(id: "joker", systemImage: "suit.club.fill", amount: "x\(jokerCount)", color: Theme.purple, art: RewardIcon.art(for: "joker")))
        }
        if photos > 0 { out.append(RewardItem(id: "photo", systemImage: "photo.fill", amount: "x\(photos)", color: Theme.blue, art: RewardIcon.art(for: "photo"))) }
        if !frames.isEmpty {
            out.append(RewardItem(id: "frame", systemImage: "photo.artframe", amount: "x\(frames.count)", color: Theme.gold, art: RewardIcon.frameArt(frames.first)))
        }
        if decor != nil { out.append(RewardItem(id: "decor", systemImage: "lamp.table.fill", amount: "x1", color: Theme.gold, art: RewardIcon.art(for: "decor"))) }
        if chest != nil { out.append(RewardItem(id: "chest", systemImage: "shippingbox.fill", amount: "x1", color: Theme.gold, art: RewardIcon.art(for: "chest"))) }
        if weekSeal > 0 { out.append(RewardItem(id: "seal", systemImage: "seal.fill", amount: "x\(weekSeal)", color: Theme.accent, art: RewardIcon.art(for: "seal"))) }
        let seedCount = seeds.values.reduce(0, +)
        if seedCount > 0 { out.append(RewardItem(id: "seeds", systemImage: "leaf.fill", amount: "x\(seedCount)", color: Theme.green, art: RewardIcon.art(for: "seeds"))) }
        if nectar > 0 { out.append(RewardItem(id: "nectar", systemImage: "drop.fill", amount: "\(nectar)", color: Theme.goldLight, art: RewardIcon.art(for: "nectar"))) }
        if boardRolls > 0 { out.append(RewardItem(id: "rolls", systemImage: "die.face.5.fill", amount: "x\(boardRolls)", color: Theme.accent, art: RewardIcon.art(for: "rolls"))) }
        return out
    }
}

/// Horizontal list of reward icons with amounts.
struct RewardRow: View {
    let reward: RewardBundle
    var iconSize: CGFloat = 22
    var textColor: Color = Theme.ink
    /// Wrap the items onto several rows instead of one HStack (which can be wider than the screen
    /// for big bundles like the starter pack and push the whole ScrollView content sideways).
    var wrap: Bool = false

    var body: some View {
        if wrap {
            grid
        } else {
            // One line when it fits, else rows: a single HStack wider than the screen stretched the whole
            // root view on device (starter pack popup, TestFlight 43).
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    ForEach(reward.displayItems) { item in itemView(item, fixed: true) }
                }
                centeredGrid
            }
        }
    }

    private var grid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: iconSize * 3.6), spacing: 8, alignment: .leading)],
                  alignment: .leading, spacing: 6) {
            ForEach(reward.displayItems) { item in itemView(item, fixed: false) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var centeredGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: min(3, max(1, reward.displayItems.count))),
                  alignment: .center, spacing: 8) {
            ForEach(reward.displayItems) { item in itemView(item, fixed: false) }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func itemView(_ item: RewardItem, fixed: Bool) -> some View {
        HStack(spacing: 4) {
            RewardIcon(item: item, size: iconSize)
            if !fixed {
                // Grid cell: shrink a long amount instead of overflowing the cell.
                Text(item.amount)
                    .font(Theme.display(iconSize * 0.8))
                    .foregroundColor(textColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            } else {
                Text(item.amount)
                    .font(Theme.display(iconSize * 0.8))
                    .foregroundColor(textColor)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
    }
}
