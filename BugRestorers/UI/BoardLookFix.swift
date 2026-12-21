//
//  BoardLookFix.swift
//  UI
//
//  Audit Dec 11, top-15 #2 / #6 / #8 (visible part):
//  - `BoardLook`: the in-level board look. The painting under the board is drawn at full saturation (no "dusty
//    glass" veil) and also under the grime, which becomes raised, slightly translucent growths (3 texture
//    variants per grime, a glossy top-left highlight, a per-cell tone jitter). The light-grey dust is re-tinted
//    once to a cool slate blue, so it no longer reads like the grey stone / sky of the painting under it.
//    A freshly cleared cell gets a 0.3 s "varnish" flash (warm glaze + a shine band sweeping across).
//    Everything is either cached (tile images, resampled once per board size) or a couple of cheap fills per cell.
//  - `GrimeBadgeIcon`: painted grime icon (2x2 grime tiles + the restorer's brush) for "Cells left".
//  - `MovesLeftBox`: the HUD moves box - moves LEFT in the current star tier, large, with the 3 stars dimming as
//    the thresholds pass (3 stars <= par, 2 stars <= par + 1; the next star at risk pulses at 0 left).
//  - `StreakHUDChip` / `StreakLossLine`: the first-try win streak as a ribbon of 3 painted lights (tiers 3 / 6 / 10:
//    Net / Anthill / Ladybug gifts) on the game HUD, and "your streak of N will burn" with the gifts that go with it
//    on the rescue screen. Display only, the streak economy is unchanged (Boosters.swift).
//

import SwiftUI
import UIKit

enum BoardLook {

    /// The painting under the board is shown at 100 % saturation (audit 2.1a); the RC "dusty glass" veil is off
    /// on the board (the fragment reveal keeps its white flash and shine).
    static let fullSaturationUnderlay = true

    /// Grime colour index of the dust (light grey), re-tinted to slate blue on the board.
    static let dustIndex = 1
    static let dustSlate = Color(red: 0.47, green: 0.55, blue: 0.70)

    /// Board colour of a grime (particles, flat fallback, colour chips): the theme colour, dust in slate blue.
    static func grimeColor(_ g: Int) -> Color {
        let n = Theme.grimeColors.count
        let k = ((g % n) + n) % n
        return k == dustIndex ? dustSlate : Theme.grimeColors[k]
    }

    /// Single grime layer lets a little of the painting through; a double layer is almost opaque.
    static func grimeOpacity(layers: Int) -> Double { layers >= 2 ? 0.95 : 0.87 }

    /// Texture variant of a cell (0...2), stable per cell.
    static func variant(_ p: Pos) -> Int {
        min(2, Int(BoardRenderer.noise(p.r, p.c, 71) * 3))
    }

    // MARK: Drawing

    /// Raised growth on top of the painted tile: a per-cell tone jitter and a soft glossy highlight top-left.
    static func drawGrowthGloss(_ ctx: GraphicsContext, path: Path, tile: CGRect, p: Pos, layers: Int) {
        var c = ctx
        c.clip(to: path)
        let j = BoardRenderer.noise(p.r, p.c, 73)
        if j < 0.5 {
            c.fill(path, with: .color(Color.black.opacity(Double(0.5 - j) * 0.14)))
        } else {
            c.fill(path, with: .color(Color.white.opacity(Double(j - 0.5) * 0.10)))
        }
        let w = tile.width
        let gloss = CGRect(x: tile.minX + w * 0.1, y: tile.minY + w * 0.07, width: w * 0.48, height: w * 0.26)
        c.fill(Path(ellipseIn: gloss), with: .color(Color.white.opacity(layers >= 2 ? 0.10 : 0.16)))
        let dot = CGRect(x: tile.minX + w * 0.18, y: tile.minY + w * 0.12, width: w * 0.12, height: w * 0.08)
        c.fill(Path(ellipseIn: dot), with: .color(Color.white.opacity(0.35)))
    }

    /// Varnish flash of a freshly cleared cell (0.3 s): a warm glaze fading out and a shine band sweeping across.
    static func drawVarnishFlash(_ ctx: GraphicsContext, rect: CGRect, dt: Double) {
        let dur = 0.3
        guard dt >= 0, dt < dur, rect.width > 0 else { return }
        let u = dt / dur
        var c = ctx
        c.clip(to: Path(rect))
        c.opacity = 0.45 * (1 - u)
        c.fill(Path(rect), with: .linearGradient(Gradient(colors: [Theme.goldLight, Theme.goldLight.opacity(0.2)]),
                                                 startPoint: CGPoint(x: rect.minX, y: rect.minY),
                                                 endPoint: CGPoint(x: rect.maxX, y: rect.maxY)))
        c.opacity = sin(u * .pi)
        let w = rect.width * 0.45
        let x = rect.minX - w - rect.height + (rect.width + rect.height + 2 * w) * CGFloat(u)
        var band = Path()
        band.move(to: CGPoint(x: x, y: rect.maxY))
        band.addLine(to: CGPoint(x: x + w, y: rect.maxY))
        band.addLine(to: CGPoint(x: x + w + rect.height, y: rect.minY))
        band.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
        band.closeSubpath()
        c.fill(band, with: .linearGradient(Gradient(colors: [Color.white.opacity(0), Color.white.opacity(0.85), Color.white.opacity(0)]),
                                           startPoint: CGPoint(x: x, y: rect.maxY),
                                           endPoint: CGPoint(x: x + w, y: rect.maxY)))
    }

    // MARK: Tile images (once, off the frame loop)

    /// Dust tile re-tinted to slate blue (luminance mapped onto a cool ramp, 15 % of the original detail kept).
    static func cooledDust(_ src: CGImage, double: Bool) -> CGImage? {
        let w = src.width, h = src.height
        guard w > 0, h > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.draw(src, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let data = c.data else { return nil }
        let n = w * h
        let px = data.bindMemory(to: UInt8.self, capacity: n * 4)
        var sum = 0.0, sum2 = 0.0, cnt = 0.0
        for i in 0..<n {
            let o = i * 4
            let a = Double(px[o + 3])
            guard a > 0 else { continue }
            let l = (0.299 * Double(px[o]) + 0.587 * Double(px[o + 1]) + 0.114 * Double(px[o + 2])) / a
            sum += l; sum2 += l * l; cnt += 1
        }
        guard cnt > 0 else { return nil }
        let mean = sum / cnt
        let sd = max(0.02, (sum2 / cnt - mean * mean).squareRoot())
        let lo: [Double] = double ? [0.11, 0.14, 0.24] : [0.16, 0.21, 0.33]
        let hi: [Double] = double ? [0.58, 0.66, 0.80] : [0.80, 0.88, 0.98]
        let keep: [Double] = [0.85, 0.92, 1.08]
        for i in 0..<n {
            let o = i * 4
            let a = Double(px[o + 3])
            guard a > 0 else { continue }
            let r = Double(px[o]) / a, g = Double(px[o + 1]) / a, b = Double(px[o + 2]) / a
            let l = 0.299 * r + 0.587 * g + 0.114 * b
            let k = min(1, max(0, 0.5 + (l - mean) / (4 * sd)))
            let rgb = [r, g, b]
            for ch in 0..<3 {
                let v = (lo[ch] + (hi[ch] - lo[ch]) * k) * 0.85 + rgb[ch] * 0.15 * keep[ch]
                px[o + ch] = UInt8(max(0, min(255, (v * a).rounded())))
            }
        }
        return c.makeImage()
    }

    /// Mirrored (variant 1) or rotated by 180 degrees (variant 2) copy of a square tile.
    static func transformed(_ src: CGImage, variant: Int) -> CGImage? {
        let w = src.width, h = src.height
        guard variant > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        if variant == 1 {
            c.translateBy(x: CGFloat(w), y: 0)
            c.scaleBy(x: -1, y: 1)
        } else {
            c.translateBy(x: CGFloat(w), y: CGFloat(h))
            c.scaleBy(x: -1, y: -1)
        }
        c.draw(src, in: CGRect(x: 0, y: 0, width: w, height: h))
        return c.makeImage()
    }
}

// MARK: - "Cells left" icon

/// Painted grime icon: a 2x2 mosaic of grime tiles (raised, gold rim) with the restorer's brush leaning on it.
struct GrimeBadgeIcon: View {
    var size: CGFloat = 26
    private static let tiles = ["tile_moss", "tile_mold", "tile_rust", "tile_lichen"]
    private static let fallback = [0, 3, 4, 5]

    var body: some View {
        if UIKitArt.has("it_grime") {
            // Painted grime on a gilded plaque with the restorer's brush (prompt 410, 256x225): the brush overhang
            // is part of the art, so it is drawn a bit larger, like the mosaic it replaces.
            KitImage(name: "it_grime")
                .frame(width: size * 1.25, height: size * 1.25)
                .shadow(color: .black.opacity(0.35), radius: 1.5, x: 0, y: 1)
                .accessibilityHidden(true)
        } else if UIKitArt.has("ui_icon_grime") {
            // Painted grime medallion (art 2026-12): drawn slightly larger than the mosaic, which carried the
            // brush overhang, so both read at the same weight next to the count.
            KitImage(name: "ui_icon_grime")
                .frame(width: size * 1.2, height: size * 1.2)
                .shadow(color: .black.opacity(0.35), radius: 1.5, x: 0, y: 1)
                .accessibilityHidden(true)
        } else {
            mosaic
        }
    }

    /// Code fallback: 2x2 grime tiles with the restorer's brush.
    @ViewBuilder private var mosaic: some View {
        let half = size / 2
        let shape = RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
        VStack(spacing: 0) {
            HStack(spacing: 0) { quad(0, half); quad(1, half) }
            HStack(spacing: 0) { quad(2, half); quad(3, half) }
        }
        .frame(width: size, height: size)
        .overlay(LinearGradient(colors: [Color.white.opacity(0.28), Color.clear, Color.black.opacity(0.22)],
                                startPoint: .top, endPoint: .bottom))
        .clipShape(shape)
        .overlay(shape.strokeBorder(Theme.gold.opacity(0.85), lineWidth: 1.5))
        .shadow(color: .black.opacity(0.35), radius: 1.5, x: 0, y: 1)
        .overlay(alignment: .bottomTrailing) {
            if UIKitArt.has("dig_brush") {
                KitImage(name: "dig_brush")
                    .frame(width: size * 0.7, height: size * 0.7)
                    .shadow(color: .black.opacity(0.4), radius: 1, x: 0, y: 1)
                    .offset(x: size * 0.28, y: size * 0.16)
            }
        }
        .padding(.trailing, UIKitArt.has("dig_brush") ? size * 0.22 : 0)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func quad(_ i: Int, _ side: CGFloat) -> some View {
        let name = Self.tiles[i]
        if UIKitArt.has(name) {
            KitImage(name: name).frame(width: side, height: side).clipped()
        } else {
            Rectangle().fill(BoardLook.grimeColor(Self.fallback[i])).frame(width: side, height: side)
        }
    }
}

// MARK: - HUD moves box

/// Moves left in the current star tier, large ("Moves: 11"), over the 3 stars. 3 stars up to `par`, 2 up to
/// `par + 1` (`Rules.stars`); at 0 left the star that the next move costs pulses. Same thresholds as before,
/// only the presentation changed (audit 2.2: "Moves 0 / 11" read as "0 done").
struct MovesLeftBox: View {
    let moves: Int
    let par: Int
    let stars: Int

    /// Moves still allowed before the current star count drops (0 in the 1-star tier).
    private var left: Int {
        switch stars {
        case 3...: return max(0, par - moves)
        case 2: return max(0, par + 1 - moves)
        default: return 0
        }
    }

    var body: some View {
        let left = self.left
        let atRisk = left == 0 && stars > 1
        let text = LF("photo.moves", left)
        // Big in short languages ("Ходов: 11", "Züge: 11"); long labels ("Movimientos: 11") step down so the
        // header still fits a 375 pt screen (the box is fixed-size, no "..." anywhere).
        // Size and width come from a two-digit template, not from the live number: 10 -> 9 never resizes the box.
        let template = LF("photo.moves", left >= 100 ? 888 : 88)
        let fontSize: CGFloat = template.count > 13 ? 16 : (template.count > 10 ? 18 : 21)
        VStack(spacing: 1) {
            HStack(spacing: 2) {
                ForEach(0..<3, id: \.self) { i in
                    KitStar(kind: i < stars ? .gold : .empty, size: 17)
                        .opacity(i < stars ? 1 : 0.55)
                        .juicePulse(atRisk && i == stars - 1, amount: 0.12, period: 0.8)
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            ZStack {
                Text(template).hidden().accessibilityHidden(true)
                Text(text)
                    .foregroundColor(left == 0 ? Theme.accent : (left <= 2 ? Theme.goldLight : Theme.textOnDark))
                    .contentTransition(.numericText())
                    .shadow(color: .black.opacity(0.5), radius: 0, x: 0, y: 1.5)
            }
            .font(Theme.display(fontSize))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
        }
        .animation(.easeOut(duration: 0.25), value: left)
        .animation(.easeOut(duration: 0.25), value: stars)
        // VoiceOver (round 14): "Moves: 9, stars: 3" (the three star pictures alone said nothing).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(text))
        .accessibilityValue(Text(LF("a11y.stars", stars)))
    }
}

// MARK: - Win streak (display only)

/// Streak tiers as painted lights: candle / oil lamp / lantern = Net / Anthill / Ladybug (tiers 3 / 6 / 10).
enum StreakRibbonArt {
    static let lights = ["ui_streak_1", "ui_streak_2", "ui_streak_3"]
    static let gifts: [BoosterID] = [.net, .anthill, .ladybug]

    @ViewBuilder static func light(_ i: Int, height: CGFloat) -> some View {
        if UIKitArt.has(lights[i]) {
            KitImage(name: lights[i]).frame(width: height * 0.72, height: height)
        } else {
            PaintedGlyph(systemName: "flame.fill")
                .font(.system(size: height * 0.7, weight: .bold))
                .foregroundColor(Theme.accent)
                .frame(width: height * 0.72, height: height)
        }
    }

    /// One tier: the light with its gift in the corner; unlit tiers are grey and faded.
    static func slot(_ i: Int, lit: Bool, height: CGFloat) -> some View {
        light(i, height: height)
            .overlay(alignment: .bottomTrailing) {
                SymbolArt(gifts[i].symbolName, art: gifts[i].artName, size: height * 0.42, color: .white, weight: .heavy)
                    .frame(width: height * 0.56, height: height * 0.56)
                    .offset(x: height * 0.3, y: height * 0.08)
            }
            .padding(.trailing, height * 0.3)
            .saturation(lit ? 1 : 0)
            .opacity(lit ? 1 : 0.45)
    }
}

/// Compact win-streak ribbon on the game HUD: 3 tier lights (lit up to the current tier) + the streak count.
struct StreakHUDChip: View {
    let streak: Int

    var body: some View {
        let tier = Economy.streakTier(for: streak)
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { i in
                StreakRibbonArt.slot(i, lit: i < tier, height: 17)
            }
            // Fixed slot for 1-3 digits: 9 -> 10 does not widen the chip.
            Text("\(streak)")
                .font(Theme.display(14))
                .foregroundColor(tier > 0 ? Theme.goldLight : Theme.textOnDark)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: 24)
        }
        .padding(.leading, 6)
        .padding(.trailing, 8)
        .padding(.vertical, 2)
        .background(Capsule().fill(Color.black.opacity(0.42)))
        .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.75), lineWidth: 1.2))
        .environment(\.layoutDirection, .leftToRight)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(LF("win.streak", streak)))
    }
}

/// Rescue screen: "Your streak of N will burn!" with the tier lights / gifts that burn with it.
struct StreakLossLine: View {
    let streak: Int

    var body: some View {
        let tier = Economy.streakTier(for: streak)
        VStack(spacing: 4) {
            Text(LF("rescue.streak_burn", streak))
                .font(Theme.font(15, .heavy))
                .foregroundColor(Theme.accentDark)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { i in
                    StreakRibbonArt.slot(i, lit: i < tier, height: 24)
                }
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .juicePulse(true, amount: 0.04, period: 0.8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(LF("rescue.streak_burn", streak)))
    }
}
