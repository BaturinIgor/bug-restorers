//
//  WinFix.swift
//  UI
//
//  Build 76 owner fixes for the win screen (WinView):
//  - `WinCardMetrics` / `winCardPanel`: the fragment card has a fixed width and its content sits inside the
//    wooden frame of `ui_panel_small` (frame measured from the PNG: ~36 px of 384 at scale 2.2 = ~16 pt) with a
//    comfortable margin, so the reward tiles never reach the frame (SE through Pro Max and iPad, any language).
//  - `WinFitTile` / `WinFitGiftTile`: the painted reward tile at an exact width (all tiles in a row equal).
//  - `WinStarGleam`: a thin, faint white highlight passing over the won star, masked to the star, plus the
//    painted sparkle (`it_sparkle`) on the star's own glint. The star's colours stay those of `ui_star_gold`.
//

import SwiftUI

/// Win card geometry: card width, the inset that keeps content off the panel frame, and reward tile sizing.
struct WinCardMetrics {
    let screenWidth: CGFloat
    let compact: Bool

    /// Gap between the card and the screen edges (the curtains keep ~13% of the width on each side).
    private var outer: CGFloat { 18 }
    /// `ui_panel_small` frame (~16.4 pt) + a margin.
    var horizontalInset: CGFloat { 29 }
    var verticalInset: CGFloat { compact ? 22 : 26 }

    var cardWidth: CGFloat { max(260, min(screenWidth - outer * 2, 420)) }
    var contentWidth: CGFloat { cardWidth - horizontalInset * 2 }
    var tileGap: CGFloat { screenWidth < 380 ? 7 : 9 }

    /// Equal tiles that fill at most the content width (capped so iPad tiles do not get huge).
    func tileWidth(count: Int) -> CGFloat {
        let n = CGFloat(max(1, count))
        let fit = (contentWidth - tileGap * (n - 1)) / n
        return max(44, min(84, floor(fit)))
    }
}

extension View {
    /// The win card: `ui_panel_small` 9-slice behind the content, padded so nothing sits on its frame.
    @ViewBuilder
    func winCardPanel(_ m: WinCardMetrics) -> some View {
        if UIKitArt.has(KitPanel.small.name) {
            self
                .padding(.horizontal, m.horizontalInset)
                .padding(.vertical, m.verticalInset)
                .background(SlicedArt(name: KitPanel.small.name, caps: KitPanel.small.caps, scale: KitPanel.small.scale)
                    .shadow(color: Color.black.opacity(0.3), radius: 5, x: 0, y: 3))
        } else {
            self
                .padding(.horizontal, m.horizontalInset - 16)
                .padding(.vertical, m.verticalInset - 16)
                .creamPanel(padding: 16)
        }
    }
}

/// Painted reward tile (`ui_reward_tile`, the coin one `panel_gold`) at an exact width: big icon, value under it.
/// The tile frame is ~11 pt (36 px of 256 at scale 3.2), so the content keeps 10 pt from the tile edge.
struct WinFitTile<Icon: View, Value: View>: View {
    let width: CGFloat
    var highlight: Bool = false
    let icon: () -> Icon
    let value: () -> Value

    init(width: CGFloat, highlight: Bool = false, @ViewBuilder icon: @escaping () -> Icon,
         @ViewBuilder value: @escaping () -> Value) {
        self.width = width
        self.highlight = highlight
        self.icon = icon
        self.value = value
    }

    var body: some View {
        VStack(spacing: 1) {
            icon()
                .frame(height: width * 0.5)
            value()
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 9)
        .padding(.top, 10)
        .padding(.bottom, 9)
        .frame(width: width)
        .background(TodayTileBackground(art: highlight ? "panel_gold" : "ui_reward_tile", fallback: Theme.cream))
    }
}

/// Win screen gift (booster "x2", blestki) as a fitted reward tile with the bow badge.
struct WinFitGiftTile: View {
    let width: CGFloat
    let art: String?
    let symbol: String
    let value: String
    let a11y: String

    var body: some View {
        WinFitTile(width: width) {
            SymbolArt(symbol, art: art, size: width * 0.42, color: Theme.blueDark, weight: .heavy)
        } value: {
            Text(value)
                .font(Theme.display(min(22, width * 0.3)))
                .foregroundColor(Theme.ink)
                .monospacedDigit()
                .environment(\.layoutDirection, .leftToRight)
        }
        .overlay(alignment: .topTrailing) {
            if UIKitArt.has("ui_badge_bow") {
                // Inside the tile's corner (not hanging off it), so a row of gifts never pokes out of the card.
                KitImage(name: "ui_badge_bow")
                    .frame(width: 22, height: 22)
                    .offset(x: 3, y: -4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(a11y))
    }
}

/// Won-star gloss: a thin faint white band crosses the star (masked to the star's alpha, normal blending at low
/// opacity, so the painted gold keeps its colour) while the painted sparkle `it_sparkle` twinkles on the art's own
/// glint (upper left of `ui_star_gold`).
/// Round 14: the twinkle is painted art (was the code-drawn `WinTwinkleShape`), the win screen puts the gleam on
/// one star only, and it is a 1 s burst every 3.6 s (`PeriodicBurst`: nothing runs in between, off screen, in the
/// background, when `decorPaused`) instead of two repeatForever animations per star.
struct WinStarGleam: View {
    let size: CGFloat
    let delay: Double
    let active: Bool

    static let sweep = 1.0

    var body: some View {
        if active {
            PeriodicBurst(period: 3.6, sweep: Self.sweep) { t in
                let k = CGFloat(min(1, max(0, (t ?? 0) / Self.sweep)))
                let twinkle = PaintedGlint.brightness(t, sweep: Self.sweep)
                ZStack {
                    LinearGradient(colors: [.clear, Color.white.opacity(0.38), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: size * 0.16, height: size * 1.5)
                        .rotationEffect(.degrees(22))
                        // Off the star at rest: a quick pass, then a rest.
                        .offset(x: -size * 1.8 + size * 3.6 * k)
                        .frame(width: size, height: size)
                        .clipped()
                        .mask { KitStar(kind: .gold, size: size) }
                        .opacity(t == nil ? 0 : 1)
                    if let art = PaintedGlint.art {
                        KitImage(name: art)
                            .frame(width: size * 0.3, height: size * 0.3)
                            .scaleEffect(CGFloat(0.3 + 0.7 * twinkle))
                            .opacity(twinkle)
                            .position(x: size * 0.34, y: size * 0.2)
                    }
                }
                .frame(width: size, height: size)
            }
            .frame(width: size, height: size)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// Round 14 (p. 25): the level chest progress above "Next" on the win screen: painted chest, a "7/10" bar and
/// "3 more levels to the chest!". Still (no animation of its own). Fixed bar width, the text takes the rest and may
/// wrap to two lines (13 pt, never under 12), so it fits an iPhone SE in every language.
struct WinChestStrip: View {
    let done: Int
    let every: Int
    let left: Int

    /// Levels done in the current chest cycle and levels still to win; nil when there is nothing to show
    /// (the chest was just opened, or the cycle is not a real one).
    static func progress(level: Int, every: Int) -> (done: Int, left: Int)? {
        guard every > 1, level > 0 else { return nil }
        let done = level % every
        guard done > 0 else { return nil }
        return (done, every - done)
    }

    var body: some View {
        let text = LP("win.chest_left", left)
        HStack(spacing: 8) {
            if UIKitArt.has("ui_chest_wood") {
                KitImage(name: "ui_chest_wood")
                    .frame(width: 28, height: 28)
            }
            ProgressBar(value: Double(done) / Double(max(1, every)), height: 20, label: "\(done)/\(every)")
                .frame(width: 92)
                .environment(\.layoutDirection, .leftToRight)
            Text(text)
                .font(Theme.font(13, .heavy))
                .foregroundColor(Theme.textOnDark)
                .lineLimit(2)
                .minimumScaleFactor(0.93)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black.opacity(0.45)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.gold.opacity(0.7), lineWidth: 1.2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(done)/\(every). " + text))
    }
}
