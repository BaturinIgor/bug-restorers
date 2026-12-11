//
//  WinFix.swift
//  UI
//
//  Build 76 owner fixes for the win screen (WinView):
//  - `WinCardMetrics` / `winCardPanel`: the fragment card has a fixed width and its content sits inside the
//    wooden frame of `ui_panel_small` (frame measured from the PNG: ~36 px of 384 at scale 2.2 = ~16 pt) with a
//    comfortable margin, so the reward tiles never reach the frame (SE through Pro Max and iPad, any language).
//  - `WinFitTile` / `WinFitGiftTile`: the painted reward tile at an exact width (all tiles in a row equal).
//  - `WinStarGleam`: a thin, faint white highlight passing over the won star, masked to the star, plus a
//    twinkle on the star's own painted glint. The star's colours stay those of `ui_star_gold`.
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

/// Won-star gloss: a thin faint white band crossing the star now and then (masked to the star's alpha, normal
/// blending at low opacity, so the painted gold keeps its colour) and a twinkle on the art's own glint
/// (upper left of `ui_star_gold`). Plain repeatForever animations, no TimelineView.
struct WinStarGleam: View {
    let size: CGFloat
    let delay: Double
    let active: Bool
    @State private var sweep = false
    @State private var twinkle = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [.clear, Color.white.opacity(0.38), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: size * 0.16, height: size * 1.5)
                .rotationEffect(.degrees(22))
                // Off the star for most of the cycle: a quick pass, then a rest.
                .offset(x: sweep ? size * 1.8 : -size * 1.8)
                .frame(width: size, height: size)
                .clipped()
                .mask { KitStar(kind: .gold, size: size) }
            WinTwinkleShape()
                .fill(Color.white)
                .frame(width: size * 0.2, height: size * 0.2)
                .shadow(color: Color.white.opacity(0.9), radius: 3)
                .scaleEffect(twinkle ? 1 : 0.2)
                .opacity(twinkle ? 0.95 : 0)
                .position(x: size * 0.34, y: size * 0.2)
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .opacity(active ? 1 : 0)
        // stops while covered / hot / off screen (heat audit, Dec 11)
        .decorLoop(enabled: active, start: start, stop: { sweep = false; twinkle = false })
    }

    private func start() {
        guard !SnapshotMode.isActive else { return }
        sweep = false
        twinkle = false
        withAnimation(.easeInOut(duration: 3.2).delay(0.6 + delay).repeatForever(autoreverses: false)) { sweep = true }
        withAnimation(.easeInOut(duration: 0.8).delay(1.0 + delay).repeatForever(autoreverses: true)) { twinkle = true }
    }
}

/// Four-point glint (drawn, not an SF symbol).
struct WinTwinkleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        let k = r * 0.22
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: c.y - r))
        p.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: CGPoint(x: c.x + k, y: c.y - k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: CGPoint(x: c.x + k, y: c.y + k))
        p.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: CGPoint(x: c.x - k, y: c.y + k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: CGPoint(x: c.x - k, y: c.y - k))
        p.closeSubpath()
        return p
    }
}
