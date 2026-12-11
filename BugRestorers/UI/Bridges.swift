//
//  Bridges.swift
//  UI
//
//  Small UI-side extensions over GameCore / Game types (no edits to those layers):
//  localization helper honoring the in-app language override, display names,
//  default bug looks, booster prices, masterpiece fragment pixels, links.
//

import SwiftUI

// MARK: - Localization

/// Looks up `key` in Localizable.xcstrings for the effective language (`CoreLocale.language`:
/// the in-app choice of 20 languages, or the best match of the device languages).
/// The String Catalog is compiled into `<lang>.lproj/Localizable.strings`; the lookup reads the
/// chosen language's .lproj bundle and falls back to en.lproj, then to the key itself.
enum Loc {
    static var bundle: Bundle { CoreLocale.bundle }

    static var locale: Locale { CoreLocale.locale }

    static func string(_ key: String) -> String { CoreLocale.lookup(key) ?? key }
}

/// Localized string for a catalog key.
func L(_ key: String) -> String { Loc.string(key) }

/// Localized format string for a catalog key (%d, %@ placeholders).
func LF(_ key: String, _ args: CVarArg...) -> String {
    String(format: Loc.string(key), locale: Loc.locale, arguments: args)
}

// MARK: - RTL helpers

/// `.offset(x:y:)` that mirrors `x` in right-to-left layouts, for badges pinned to a
/// `.topLeading` / `.topTrailing` overlay (SwiftUI mirrors the alignment, not the offset).
private struct DirectionalOffset: ViewModifier {
    @Environment(\.layoutDirection) private var direction
    let x: CGFloat
    let y: CGFloat
    func body(content: Content) -> some View {
        content.offset(x: direction == .rightToLeft ? -x : x, y: y)
    }
}

/// `.rotationEffect` that mirrors the angle in right-to-left layouts.
private struct DirectionalRotation: ViewModifier {
    @Environment(\.layoutDirection) private var direction
    let degrees: Double
    func body(content: Content) -> some View {
        content.rotationEffect(.degrees(direction == .rightToLeft ? -degrees : degrees))
    }
}

extension View {
    func directionalOffset(x: CGFloat = 0, y: CGFloat = 0) -> some View {
        modifier(DirectionalOffset(x: x, y: y))
    }

    func directionalRotation(degrees: Double) -> some View {
        modifier(DirectionalRotation(degrees: degrees))
    }
}

// MARK: - Species

extension Species {
    var displayName: String { L(nameKey) }
    var ruleText: String { L(ruleKey) }

    /// Look used when no card is equipped.
    var defaultArt: CardArt {
        switch self {
        case .ant: return CardArt(shell: "#B5523B", shell2: "#6E2A1C", pattern: "none", eyes: "round", accessory: "none", glow: false)
        case .longhorn: return CardArt(shell: "#3F6FA8", shell2: "#1E3556", pattern: "dots", eyes: "round", accessory: "none", glow: false)
        case .bee: return CardArt(shell: "#F2C230", shell2: "#3A2A22", pattern: "stripes", eyes: "big", accessory: "none", glow: false)
        case .caterpillar: return CardArt(shell: "#7DB356", shell2: "#3E7228", pattern: "dots", eyes: "round", accessory: "none", glow: false)
        case .scarab: return CardArt(shell: "#2E9C8A", shell2: "#1B4F55", pattern: "none", eyes: "round", accessory: "horn", glow: false)
        case .ladybug: return CardArt(shell: "#E0473B", shell2: "#8E2A1E", pattern: "spots", eyes: "big", accessory: "none", glow: false)
        }
    }

    /// Equipped card look (album "Take into squad") or the default look.
    @MainActor var currentArt: CardArt { Album.shared.equippedArt(for: rawValue) ?? defaultArt }

    @MainActor var isGolden: Bool { Album.shared.isGoldenLook(rawValue) }

    /// Signature color of the species (share grid, chips).
    var tint: Color {
        switch self {
        case .ant: return Theme.red
        case .longhorn: return Theme.blue
        case .bee: return Theme.coin
        case .caterpillar: return Theme.green
        case .scarab: return Theme.purple
        case .ladybug: return Theme.heart
        }
    }
}

// MARK: - Halls, boosters, packs

extension Hall {
    var displayName: String { L(nameKey) }
}

extension BoosterID {
    var displayName: String { L("booster.\(rawValue).name") }
    var descriptionText: String { L("booster.\(rawValue).desc") }

    /// Coin price when the player has none in stock (bought and used at once): Remote Config
    /// `booster_price_<id>` via `Economy.boosterPrice(_:)` (defaults 270 / 180 / 180).
    @MainActor var priceCoins: Int { Economy.shared.boosterPrice(self) }
}

extension PackType {
    var displayName: String { L("pack.\(rawValue).name") }
    var tint: Color {
        switch self {
        case .single, .common: return Theme.green
        case .rare: return Theme.blue
        case .gold: return Theme.gold
        }
    }
}

extension LiveEventType {
    var accent: Color {
        switch self {
        case .race: return Theme.red
        case .puzzleEvent: return Theme.blue
        case .stamp: return Theme.purple
        case .pass: return Theme.gold
        case .double: return Theme.green
        case .special: return Theme.accent
        case .dig: return Theme.accentDark
        case .board: return Theme.red
        case .merge: return Theme.green
        }
    }
}

// MARK: - Paintings

extension RGB {
    var color: Color { Color(red: r, green: g, blue: b) }
}

extension Painting {
    /// xcstrings `painting.<id>.title|author|fact` when present, else en / ru field.
    var localizedTitle: String { CoreLocale.content(key: "painting.\(id).title", en: titleEn, ru: titleRu) }
    var localizedAuthor: String { CoreLocale.content(key: "painting.\(id).author", en: author, ru: authorRu) }
    var localizedFact: String { CoreLocale.content(key: "painting.\(id).fact", en: factEn, ru: factRu) }
    var hallName: String { isMasterpiece ? L("hall.masterpieces") : (hallKind?.displayName ?? hall) }

    /// "Masterpiece of the week": the painting split 3x3; fragment `k` (0...8, row-major)
    /// resampled to the level's W x H.
    func masterpiecePixels(fragment k: Int, width w: Int, height h: Int) -> [RGB] {
        let fx = k % 3, fy = (k / 3) % 3
        var out: [RGB] = []
        out.reserveCapacity(max(0, w * h))
        for r in 0..<max(0, h) {
            for c in 0..<max(0, w) {
                let sy = (fy * h + r) * height / max(1, 3 * h)
                let sx = (fx * w + c) * width / max(1, 3 * w)
                out.append(color(x: sx, y: sy))
            }
        }
        return out
    }
}

/// "Masterpiece of the week" paintings for the gallery's "Masterpieces" hall.
@MainActor
enum MasterpieceGallery {
    /// Painting shown / played for a special event (same rule as the gallery).
    static func painting(for event: LiveEventDef) -> Painting {
        PaintingStore.shared.masterpiece(eventId: event.id, paintingId: event.string("painting_id"))
    }

    /// Paintings of completed "special" events (sorted by event id), without duplicates.
    /// Events that already left the schedule fall back to a stable pick by event id.
    static func completed(_ state: PlayerState) -> [Painting] {
        var seen = Set<String>()
        return state.events.values
            .filter { $0.type == LiveEventType.special.rawValue && $0.completed }
            .sorted { $0.eventId < $1.eventId }
            .map { p -> Painting in
                PaintingStore.shared.masterpiece(eventId: p.eventId,
                                                 paintingId: LiveEvents.shared.event(id: p.eventId)?.string("painting_id"))
            }
            .filter { seen.insert($0.id).inserted }
    }

    static func isCompleted(_ paintingId: String, state: PlayerState) -> Bool {
        completed(state).contains { $0.id == paintingId }
    }
}

// MARK: - Levels

extension LevelDef {
    /// 1 hard (orange), 2 very hard (red, x2 reward).
    var hardnessColor: Color? {
        switch LevelDifficulty.of(self) {
        case .hard: return Theme.hardLabel
        case .veryHard: return Theme.veryHardLabel
        case .normal: return nil
        }
    }
}

// MARK: - Links

enum AppLinks {
    /// GitHub Pages (repo BaturinIgor.github.io); support page: /bug-restorers/
    static let privacyPolicy = URL(string: "https://baturinigor.github.io/bug-restorers/privacy.html")!
    /// Apple's standard EULA (Terms of Use); required next to auto-renewable subscriptions (Guideline 3.1.2).
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let supportEmail = "dawnwell.app+bugrestorers@gmail.com"
}

// MARK: - Small shared views

/// Cream "pill" with an SF Symbol and a value, used in headers.
struct InfoPill: View {
    let systemImage: String
    let text: String
    var tint: Color = Theme.gold
    /// Painted icon (UIArt) drawn instead of the SF symbol when present.
    var art: String? = nil

    var body: some View {
        HStack(spacing: 5) {
            SymbolArt(systemImage, art: art, size: 14, color: tint)
            Text(text)
                .font(Theme.display(15))
                .foregroundColor(Theme.textOnDark)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.black.opacity(0.35)))
        .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.7), lineWidth: 1.5))
    }
}

/// Screen header with a back button and a title (full-screen overlays).
struct ScreenHeader: View {
    let title: String
    var onBack: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            IconButton("chevron.backward", size: 40, action: onBack)
            // Long event titles (th "ฤดูใบไม้ผลิ · เวิร์กช็อป…") wrap to two lines instead of shrinking into the
            // header art; a dark shadow keeps them readable over the painted backdrops.
            Text(title)
                .font(Theme.heading(24))
                .foregroundColor(Theme.textOnDark)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
                .shadow(color: .black.opacity(0.75), radius: 2, y: 1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
    }
}

/// A short floating toast message.
struct ToastView: View {
    let text: String
    var body: some View {
        Text(text)
            .font(Theme.font(16, .heavy))
            .foregroundColor(Theme.ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Capsule().fill(Theme.creamGradient))
            .overlay(Capsule().strokeBorder(Theme.gold, lineWidth: 2))
            .shadow(color: .black.opacity(0.3), radius: 6, x: 0, y: 3)
    }
}

/// Horizontal shake for illegal taps.
struct ShakeEffect: GeometryEffect {
    var amount: CGFloat = 8
    var shakes: CGFloat = 3
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: amount * sin(animatableData * .pi * shakes * 2), y: 0))
    }
}
