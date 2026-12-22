//
//  SkinFX.swift
//  UI
//
//  Skin presets (doc 09 1.5, doc 10 4.4-4.5): every skin slot (`look`, `run`, `bite`, `trail`, `sfx`, `feast`,
//  `idle`) is a preset id from `Resources/skins.json`. Colours come from the skin's own `palette`, numbers from
//  `fx[slot]`.
//
//  Dec 19 (Igor: "the paid bug animation is garbage"): no art is drawn in code any more. The old Canvas overlays
//  (gears, flames, diamonds, swirls, clock hands, enamel, crowns, drawn stars) are gone. A skin now lives through
//  its painted art only:
//  - showcase / pedestals / reveal / preview: the painted sprite breathes, sways, gets a shine sweep and a soft
//    halo in the skin's palette; legendaries do a happy hop now and then (SwiftUI transforms, no per-frame redraw);
//  - board (bite / trail / feast): particles are painted PNGs (the kit sparkle tinted to the palette, or the
//    skin's own signature bit `fx_<skin id>_bit` once Igor's art is in, Gemini 427+) and soft glows. Every
//    legendary differs by palette, particle motion (orbit, tumble, rise, fall, twinkle) and feast pattern.
//  - optional painted aura `fx_<skin id>_aura` (black-background glow art) behind the bug when present.
//  Particle budgets: trail <= 40 alive, feast <= 120. Reduce Motion: no trail particles, static bugs; the
//  feast becomes a half-bright colour flash (sound and haptics stay).
//

import SwiftUI
import UIKit

// MARK: - Helpers

enum SkinFX {
    static func colors(_ skin: SkinDef?) -> [Color] {
        let list = (skin?.palette ?? []).map { Color(hex: $0) }
        return list.isEmpty ? [Theme.goldLight, Theme.accent, Theme.cream] : list
    }

    static func color(_ c: [Color], _ i: Int) -> Color { c.isEmpty ? Theme.goldLight : c[abs(i) % c.count] }

    /// Palette colour `i` of a skin, or `fallback` for no skin / empty palette.
    static func color(_ skin: SkinDef?, _ i: Int, _ fallback: Color) -> Color {
        guard let pal = skin?.palette, !pal.isEmpty else { return fallback }
        return Color(hex: pal[abs(i) % pal.count])
    }

    static func param(_ skin: SkinDef?, _ slot: String, _ key: String, _ fallback: Double) -> Double {
        skin?.fx[slot]?[key] ?? fallback
    }

    static func has(_ preset: String?, _ keys: String...) -> Bool {
        guard let p = preset?.lowercased() else { return false }
        return keys.contains { p.contains($0) }
    }

    static func noise(_ a: Int, _ b: Int) -> CGFloat { BoardRenderer.noise(a, b, 97) }

    static let rainbowHex = ["#E74C3C", "#F39C12", "#F7DC6F", "#58D68D", "#5DADE2", "#AF7AC5"]

    // MARK: Glow colour

    /// The skin's halo colour: the most vivid palette colour (saturated and bright), gold for no skin.
    static func glowHex(_ skin: SkinDef?) -> String {
        guard let pal = skin?.palette, !pal.isEmpty else { return "#F6D88A" }
        var best = pal[0], score = -1.0
        for hex in pal {
            guard let v = hsb(hex) else { continue }
            let sc = Double(v.s) * 0.65 + Double(v.b) * 0.55
            if sc > score { score = sc; best = hex }
        }
        return best
    }

    static func glowColor(_ skin: SkinDef?) -> Color { Color(hex: glowHex(skin)) }

    private static func hsb(_ hex: String) -> (s: CGFloat, b: CGFloat)? {
        var str = hex.trimmingCharacters(in: .whitespaces)
        if str.hasPrefix("#") { str.removeFirst() }
        guard str.count == 6, let v = UInt32(str, radix: 16) else { return nil }
        let c = UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                        blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return (s, b)
    }

    // MARK: Painted FX art (Gemini 427+, optional)

    /// `fx_<skin id>_<part>` when that PNG is in the bundle (dated ids share the base id's art), else nil.
    /// Parts: "bit" (a painted particle on magenta, drawn as is) and "aura" (a glow on black, drawn with .screen).
    static func fxArt(_ skin: SkinDef?, _ part: String) -> String? {
        guard let skin else { return nil }
        for id in BugSprites.datedIds(skin.id) {
            let name = "fx_\(id)_\(part)"
            if UIKitArt.has(name) { return name }
        }
        return nil
    }

    /// The kit sparkle (painted four-point twinkle) used as the default particle.
    static var sparkleArt: String? {
        if UIKitArt.has("ui_badge_sparkle") { return "ui_badge_sparkle" }
        if UIKitArt.has("it_sparkle") { return "it_sparkle" }
        return nil
    }

    private static let tintCache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 64
        return c
    }()

    /// Painted art recoloured to `hex`: hue and saturation of the colour, light and shading of the art
    /// (so a gold sparkle becomes a sapphire or ruby one, still painted). Small (<= 96 px), cached.
    static func tinted(_ name: String, hex: String?) -> UIImage? {
        let key = "\(name)#\(hex ?? "-")" as NSString
        if let img = tintCache.object(forKey: key) { return img }
        guard let src = UIKitArt.image(name) else { return nil }
        let side: CGFloat = 96
        let k = side / max(src.size.width, src.size.height, 1)
        let size = CGSize(width: max(1, src.size.width * min(1, k)), height: max(1, src.size.height * min(1, k)))
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = 1
        let out = UIGraphicsImageRenderer(size: size, format: fmt).image { r in
            let rect = CGRect(origin: .zero, size: size)
            src.draw(in: rect)
            if let hex {
                UIColor(Color(hex: hex)).setFill()
                r.fill(rect, blendMode: .color)
                src.draw(in: rect, blendMode: .destinationIn, alpha: 1)
            }
        }
        tintCache.setObject(out, forKey: key)
        return out
    }
}

// MARK: - Style of one skin's effects

/// Colours and particle art of a skin, resolved once per move / feast.
struct SkinFXStyle {
    var palette: [String]
    var colors: [Color]
    /// The skin's own painted particle (`fx_<id>_bit`), when present.
    var bit: String?

    init(skin: SkinDef?) {
        let raw = skin?.palette ?? []
        let pal = raw.isEmpty ? ["#F6D88A", "#F2A33A", "#FFF3B0"] : raw
        palette = pal
        colors = pal.map { Color(hex: $0) }
        bit = SkinFX.fxArt(skin, "bit")
    }

    init(colors: [Color]) {
        palette = []
        self.colors = colors.isEmpty ? [Theme.goldLight] : colors
        bit = nil
    }

    func hex(_ i: Int) -> String? { palette.isEmpty ? nil : palette[abs(i) % palette.count] }
    func color(_ i: Int) -> Color { colors[abs(i) % colors.count] }
}

/// What a particle is made of.
enum FXBit {
    /// The skin's own painted bit (Gemini art), untinted.
    case signature
    /// The kit's painted sparkle, tinted to a palette colour.
    case sparkle
    /// A soft round glow in a palette colour.
    case glow
}

/// How particles move after a bite (by preset keyword).
enum FXMotion {
    case rise, fall, orbit, twinkle, drift

    init(_ preset: String) {
        let p = preset.lowercased()
        func any(_ keys: [String]) -> Bool { keys.contains { p.contains($0) } }
        if any(["swirl", "vortex", "cloud", "thread", "silk", "wind", "orbit"]) {
            self = .orbit
        } else if any(["ember", "feather", "fire", "note", "bubble", "smoke", "lantern", "glow", "firefly", "rocket", "steam"]) {
            self = .rise
        } else if any(["leaf", "gold", "snow", "frost", "petal", "dust", "sand", "rain", "confetti", "sugar", "ratchet",
                       "gear", "shard", "chip", "crumb", "sprinkle", "tinsel", "garland", "marble", "clay", "wheat"]) {
            self = .fall
        } else if any(["spark", "jewel", "diamond", "star", "prism", "nova", "light", "beam", "comic", "facet", "deco"]) {
            self = .twinkle
        } else {
            self = .drift
        }
    }
}

/// Draws particles inside one Canvas frame; resolves each painted image once per frame.
final class FXInk {
    let style: SkinFXStyle
    let rainbow: Bool
    private var resolved: [String: GraphicsContext.ResolvedImage] = [:]
    private var absent: Set<String> = []

    init(_ style: SkinFXStyle, preset: String = "") {
        self.style = style
        rainbow = SkinFX.has(preset, "prism", "rainbow", "refraction", "aurora")
    }

    /// Particle kind by preset: sparkly presets mostly sparkles, the rest mostly glows; a signature bit when
    /// the skin's own art is in (a glow among them keeps it soft).
    func kind(_ preset: String, _ j: Int) -> FXBit {
        if style.bit != nil { return j % 3 == 2 ? .glow : .signature }
        let sparkly = SkinFX.has(preset, "star", "spark", "jewel", "diamond", "prism", "gold", "tinsel", "crystal",
                                 "shard", "glass", "snow", "frost", "firework", "nova", "deco", "ratchet", "gear",
                                 "gloss", "comic", "sun", "pollen", "cameo", "pearl", "facet", "ice")
        if sparkly { return j % 3 == 2 ? .glow : .sparkle }
        return j % 4 == 3 ? .sparkle : .glow
    }

    private func tintHex(_ i: Int) -> String? {
        rainbow ? SkinFX.rainbowHex[abs(i) % SkinFX.rainbowHex.count] : style.hex(i)
    }

    private func tintColor(_ i: Int) -> Color {
        rainbow ? Color(hex: SkinFX.rainbowHex[abs(i) % SkinFX.rainbowHex.count]) : style.color(i)
    }

    private func image(_ ctx: GraphicsContext, _ name: String, hex: String?) -> GraphicsContext.ResolvedImage? {
        let key = "\(name)#\(hex ?? "-")"
        if let r = resolved[key] { return r }
        if absent.contains(key) { return nil }
        guard let ui = SkinFX.tinted(name, hex: hex) else { absent.insert(key); return nil }
        let r = ctx.resolve(Image(uiImage: ui))
        resolved[key] = r
        return r
    }

    /// One particle centred at `p`, `size` = its diameter, `tint` = palette index.
    func draw(_ ctx: GraphicsContext, _ kind: FXBit, at p: CGPoint, size: CGFloat, tint: Int,
                       angle: Double = 0, opacity: Double = 1) {
        guard opacity > 0.01, size > 0.5 else { return }
        var c = ctx
        c.opacity = opacity
        var art: GraphicsContext.ResolvedImage?
        switch kind {
        case .signature:
            if let b = style.bit { art = image(ctx, b, hex: nil) }
            if art == nil, let s = SkinFX.sparkleArt { art = image(ctx, s, hex: tintHex(tint)) }
        case .sparkle:
            if let s = SkinFX.sparkleArt { art = image(ctx, s, hex: tintHex(tint)) }
        case .glow:
            break
        }
        if let art {
            c.translateBy(x: p.x, y: p.y)
            if angle != 0 { c.rotate(by: .radians(angle)) }
            let sz = art.size
            let k = size / max(sz.width, sz.height, 1)
            c.draw(art, in: CGRect(x: -sz.width * k / 2, y: -sz.height * k / 2, width: sz.width * k, height: sz.height * k))
        } else {
            let col = tintColor(tint)
            let r = size * 0.6
            c.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                   with: .radialGradient(Gradient(colors: [Color.white.opacity(0.9), col.opacity(0.85), col.opacity(0)]),
                                         center: p, startRadius: 0, endRadius: r))
        }
    }

    /// A big soft glow (bite flash, feast bloom).
    func bloom(_ ctx: GraphicsContext, at p: CGPoint, radius r: CGFloat, color: Color, opacity: Double) {
        guard opacity > 0.01, r > 0.5 else { return }
        var c = ctx
        c.opacity = opacity
        c.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
               with: .radialGradient(Gradient(colors: [color.opacity(0.75), color.opacity(0.3), color.opacity(0)]),
                                     center: p, startRadius: 0, endRadius: r))
    }
}

// MARK: - Bug sprite in a Canvas (board, preview field)

/// A skin bug drawn in a Canvas: its painted sprite (own art, else the species sprite tinted to the skin's shell).
/// The vector bug only when there is no sprite at all. No code-drawn decorations.
enum SkinPainter {
    /// Sprite id + hue turn for a bug wearing `skin` (nil skin: the species with its card colour).
    static func sprite(species: Species, art: CardArt, skin: SkinDef?) -> (id: String, hue: Angle)? {
        // A skin's own art only on its own species (BugSprites.id returns nil for another species' skin), so a
        // skin worn by another species falls through to the species sprite tinted to the skin's shell.
        if let sid = BugSprites.id(species: species, skin: skin) {
            return (sid, sid == species.rawValue ? BugSprites.hueShift(species: species, art: art) : .zero)
        }
        guard BugSprites.has(species.rawValue) else { return nil }
        return (species.rawValue, BugSprites.hueShift(species: species, art: skin?.art ?? art))
    }

    static func draw(_ ctx: GraphicsContext, in rect: CGRect, species: Species, art: CardArt, skin: SkinDef?,
                     legPhase: Double = 0, golden: Bool = false, jaw: CGFloat = -1, blink: CGFloat = 0,
                     antennaSwing: CGFloat = 0, t: Double = 0, flip: Bool = false, tilt: Angle = .zero,
                     stretch: CGSize = CGSize(width: 1, height: 1), lift: CGFloat = 0, pose: String = "master") {
        if let sp = sprite(species: species, art: art, skin: skin),
           BugSprites.draw(ctx, id: sp.id, pose: pose, in: rect, flip: flip, tilt: tilt, stretch: stretch, lift: lift,
                           hue: sp.hue, golden: golden, glow: art.glow) {
            return
        }
        BugPainter.draw(ctx, in: rect, species: species, art: art, legPhase: legPhase, golden: golden, jaw: jaw)
    }
}

// MARK: - Run / bite / trail on the board

/// How the run preset changes the approach of the bug (BoardRenderer.drawBug).
struct RunStyle {
    var arc = false        // quadratic arc from the board edge (arc_comet, hover_dart, flight)
    var comet = false      // soft glow tail
    var jerky = false      // wind-up: moves in 6 jerks
    var hop = false        // hops
    var spin = false       // tumble
    var teleport = false   // invisible until a flash on the first cell
    var flames = false     // blaze: warm glow streak behind
    var egg = false        // Fabergé: pops in with a bounce on arrival (no drawn egg)
    var glide = false      // no leg movement

    init(_ preset: String?) {
        let p = (preset ?? "").lowercased()
        arc = p.contains("arc") || p.contains("comet") || p.contains("hover") || p.contains("flight") || p.contains("fly") || p.contains("parade")
        comet = p.contains("comet")
        jerky = p.contains("windup") || p.contains("march") || p.contains("jerk")
        hop = p.contains("hop") || p.contains("jump") || p.contains("reverence")
        spin = p.contains("tumble") || p.contains("roll")
        teleport = p.contains("teleport") || p.contains("flash") || p.contains("sunrise")
        flames = p.contains("blaze") || p.contains("fire")
        egg = p.contains("egg")
        glide = p.contains("slide") || p.contains("glide") || p.contains("skate") || p.contains("ice")
    }
}

extension SkinFX {
    /// Bite effect on one eaten cell, `dt` = seconds since the bite (0...0.4): a soft flash in the palette
    /// (brush presets: the painting's own colour) and 4 painted bits popping out with the preset's motion.
    static func drawBite(_ ctx: GraphicsContext, preset: String, center c: CGPoint, cell: CGFloat, dt: Double,
                         style: SkinFXStyle, pixel: Color, seed: Int) {
        guard dt >= 0, dt < 0.4 else { return }
        let k = CGFloat(min(1, dt / 0.35))
        let ink = FXInk(style, preset: preset)
        let brush = has(preset, "brush", "dab", "paint", "ink")
        ink.bloom(ctx, at: c, radius: cell * (0.35 + 0.4 * k), color: brush ? pixel : style.color(seed),
                  opacity: Double(1 - k) * 0.8)
        guard !Juice.reduceMotion else { return }
        let motion = FXMotion(preset)
        for j in 0..<4 {
            let a = Double(j) / 4 * 2 * .pi + Double(noise(seed, j)) * 1.2
            var q = c
            var spin = Double(k) * 1.5
            switch motion {
            case .fall:
                q.x += CGFloat(cos(a)) * cell * 0.45 * k
                q.y += -cell * 0.45 * k + cell * 1.6 * k * k
                spin = Double(k) * 5 * (j % 2 == 0 ? 1 : -1)
            case .rise:
                q.x += CGFloat(cos(a)) * cell * 0.25 * k + CGFloat(sin(Double(k) * 7 + Double(j))) * cell * 0.06
                q.y -= cell * 0.8 * k
            case .orbit:
                let r = cell * (0.15 + 0.35 * k)
                q.x += CGFloat(cos(a + Double(k) * 3.5)) * r
                q.y += CGFloat(sin(a + Double(k) * 3.5)) * r
                spin = Double(k) * 3
            case .twinkle, .drift:
                q.x += CGFloat(cos(a)) * cell * 0.55 * k
                q.y += CGFloat(sin(a)) * cell * 0.55 * k
            }
            let pop = motion == .twinkle ? CGFloat(sin(Double(k) * .pi)) : (1 - 0.5 * k)
            ink.draw(ctx, ink.kind(preset, j), at: q, size: cell * 0.38 * pop, tint: seed + j, angle: spin,
                     opacity: Double(1 - k * k))
        }
    }

    /// Trail on one eaten cell, `dt` = seconds since the bite (0...life). <= 3 particles per cell, so a
    /// move of 13+ cells stays within the 40-particle trail budget.
    static func drawTrail(_ ctx: GraphicsContext, preset: String, center c: CGPoint, cell: CGFloat, dt: Double,
                          life: Double, style: SkinFXStyle, seed: Int) {
        guard dt >= 0, dt < life, !Juice.reduceMotion else { return }
        let k = CGFloat(dt / life)
        let ink = FXInk(style, preset: preset)
        let motion = FXMotion(preset)
        let fade = Double(k < 0.15 ? k / 0.15 : (1 - k) / 0.85)
        for j in 0..<3 {
            let jx = (noise(seed, j * 3) - 0.5) * cell * 0.8
            let jy = (noise(seed, j * 3 + 1) - 0.5) * cell * 0.8
            var q = CGPoint(x: c.x + jx, y: c.y + jy)
            var angle = 0.0
            var size = cell * (0.22 + 0.1 * noise(seed, j * 3 + 2))
            switch motion {
            case .rise:
                q.y -= cell * 1.1 * k
                q.x += CGFloat(sin(Double(k) * 6 + Double(j) * 2)) * cell * 0.12
                size *= 1 - 0.4 * k
            case .fall:
                q.y += cell * 0.9 * k
                q.x += CGFloat(sin(Double(k) * 5 + Double(j))) * cell * 0.15
                angle = Double(k) * 4 * (j % 2 == 0 ? 1 : -1)
            case .orbit:
                let a = Double(k) * 4.5 + Double(j) * 2.1
                q.x += CGFloat(cos(a)) * cell * 0.3
                q.y += CGFloat(sin(a)) * cell * 0.3
                angle = a
            case .twinkle:
                size *= 0.6 + 0.6 * CGFloat(abs(sin(Double(k) * .pi * 2 + Double(j))))
                angle = Double(k) * 1.2
            case .drift:
                q.x += cell * 0.25 * k * (j % 2 == 0 ? 1 : -1)
                q.y -= cell * 0.2 * k
            }
            ink.draw(ctx, ink.kind(preset, j), at: q, size: size, tint: seed + j, angle: angle, opacity: fade)
        }
    }

    /// Bite + trail of all eaten cells of a skin move; booster moves (vacuum, rainbow) get their own effect.
    static func drawEatFX(_ ctx: GraphicsContext, anim: EatAnimation, t: Double, cell: CGFloat, pixels: [RGB]) {
        if let b = anim.booster {
            drawBoosterFX(ctx, booster: b, anim: anim, t: t, cell: cell)
            return
        }
        guard let skin = anim.skin else { return }
        let style = SkinFXStyle(skin: skin)
        let life = param(skin, "trail", "life", param(skin, "trail", "life_ms", 900) / 1000)
        for (i, p) in anim.cells.enumerated() {
            let dt = t - anim.eatTime(i)
            guard dt >= 0 else { continue }
            let c = BoardRenderer.center(p, cell: cell)
            let idx = anim.before.index(p)
            let px = idx < pixels.count ? pixels[idx].color : Theme.cream
            if let bite = skin.slots.bite, dt < 0.4 {
                drawBite(ctx, preset: bite, center: c, cell: cell, dt: dt, style: style, pixel: px, seed: idx)
            }
            if let trail = skin.slots.trail {
                drawTrail(ctx, preset: trail, center: c, cell: cell, dt: dt, life: life, style: style, seed: idx)
            }
        }
    }

    static func drawBoosterFX(_ ctx: GraphicsContext, booster: BoosterID, anim: EatAnimation, t: Double, cell: CGFloat) {
        guard let first = anim.cells.first else { return }
        if booster == .vacuum {
            // the 3x3 area inhales: painted sparkles spiral into its centre (review round 13: was code-drawn arcs
            // and a stroked frame)
            let rs = anim.cells.map(\.r), cs = anim.cells.map(\.c)
            let minR = rs.min() ?? first.r, minC = cs.min() ?? first.c
            let rect = CGRect(x: CGFloat(minC) * cell, y: CGFloat(minR) * cell, width: cell * 3, height: cell * 3)
            let k = min(1, t / max(0.01, anim.eatDone))
            let ink = FXInk(SkinFXStyle(skin: nil), preset: "vacuum")
            let centre = CGPoint(x: rect.midX, y: rect.midY)
            for j in 0..<6 {
                let a = t * 6 + Double(j) * .pi / 3
                let r = cell * (1.3 - 1.1 * CGFloat(k))
                let at = CGPoint(x: centre.x + r * CGFloat(cos(a)), y: centre.y + r * CGFloat(sin(a)))
                ink.draw(ctx, .sparkle, at: at, size: cell * 0.45 * CGFloat(1 - k * 0.4), tint: j, angle: a / (2 * .pi),
                         opacity: 0.9 * (1 - k * 0.6))
            }
        } else {
            // rainbow: a painted sparkle per cell in the rainbow colours
            let ink = FXInk(SkinFXStyle(skin: nil), preset: "rainbow")
            for (i, p) in anim.cells.enumerated() {
                let dt = t - anim.eatTime(i)
                guard dt >= 0, dt < 0.4 else { continue }
                let k = dt / 0.4
                ink.draw(ctx, .sparkle, at: BoardRenderer.center(p, cell: cell), size: cell * 0.7 * CGFloat(0.6 + 0.6 * sin(k * .pi)),
                         tint: i, angle: k, opacity: 1 - k)
            }
        }
    }
}

// MARK: - Feast (whole board, 1.4 s)

extension SkinFX {
    /// `k` = 0...1 over the feast. Reduce Motion is handled by `SkinFeastOverlay` (flash instead).
    /// Painted sparkles + soft glows only; each legendary has its own pattern (spiral, dial ring, prism sweep,
    /// rising embers + wings, jewel burst, gold rain, rose bloom, fireworks). <= 120 particles.
    static func drawFeast(_ ctx: GraphicsContext, preset: String, size: CGSize, k: Double, style: SkinFXStyle) {
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        let R = min(size.width, size.height) / 2
        let p = preset.lowercased()
        let fadeOut = k > 0.8 ? (1 - k) / 0.2 : 1
        let ink = FXInk(style, preset: p)
        // opening bloom in the skin's glow colour
        ink.bloom(ctx, at: c, radius: R * CGFloat(0.4 + 0.9 * min(1, k / 0.35)), color: style.color(0),
                  opacity: 0.55 * (k < 0.35 ? k / 0.35 : max(0, 1 - (k - 0.35) / 0.4)))
        func bit(_ j: Int) -> FXBit { ink.kind(p, j) }

        if p.contains("vortex") || p.contains("starry") {
            // three spiral arms turning and opening, then twinkles fly to the corners
            let spread = 0.6 + 0.5 * k
            for ring in 0..<3 {
                for j in 0..<24 {
                    let u = Double(j) / 24
                    let a = u * 4 * .pi + k * 2 * .pi * 1.4 + Double(ring) * 2.1
                    let r = R * CGFloat(spread) * CGFloat(u) * (1 - CGFloat(ring) * 0.2)
                    let q = CGPoint(x: c.x + CGFloat(cos(a)) * r, y: c.y + CGFloat(sin(a)) * r)
                    ink.draw(ctx, bit(j + ring), at: q, size: 6 + 10 * CGFloat(u), tint: ring + 2, angle: a, opacity: fadeOut)
                }
            }
            if k > 0.5 {
                let f = CGFloat((k - 0.5) / 0.5)
                for j in 0..<12 {
                    let corner = CGPoint(x: j % 2 == 0 ? 0 : size.width, y: j % 4 < 2 ? 0 : size.height)
                    let q = CGPoint(x: c.x + (corner.x - c.x) * f * CGFloat(0.6 + 0.4 * noise(j, 1)),
                                    y: c.y + (corner.y - c.y) * f * CGFloat(0.6 + 0.4 * noise(j, 2)))
                    ink.draw(ctx, .sparkle, at: q, size: 18, tint: 4, angle: Double(f) * 3, opacity: fadeOut)
                }
            }
        } else if p.contains("clock") {
            // a dial of twelve sparkles turning twice, then the chime: everything tumbles out and falls
            let turn = min(1, k / 0.55)
            for h in 0..<12 {
                let a = Double(h) / 12 * 2 * .pi - .pi / 2 + Juice.easeOut(turn) * 2 * .pi * 2 / 12
                if k < 0.55 {
                    let r = R * 0.75 * CGFloat(Juice.backOut(min(1, k / 0.25)))
                    let q = CGPoint(x: c.x + CGFloat(cos(a)) * r, y: c.y + CGFloat(sin(a)) * r)
                    ink.draw(ctx, h % 3 == 0 ? .sparkle : bit(h), at: q, size: h % 3 == 0 ? 30 : 18, tint: h, angle: a, opacity: 1)
                }
            }
            if k >= 0.55 {
                let f = CGFloat((k - 0.55) / 0.45)
                for j in 0..<60 {
                    let a = Double(j) / 60 * 2 * .pi
                    let d = R * (0.75 + f * 0.6 * (0.4 + noise(j, 1)))
                    let q = CGPoint(x: c.x + CGFloat(cos(a)) * d, y: c.y + CGFloat(sin(a)) * d + f * f * R * 0.8)
                    ink.draw(ctx, bit(j), at: q, size: 10 + 8 * noise(j, 2), tint: j, angle: Double(f) * 6, opacity: fadeOut)
                }
            }
        } else if p.contains("refraction") || p.contains("prism") {
            // a rainbow band sweeps across the board, then sparkles light up behind it
            let sweep = CGFloat(min(1, k / 0.6))
            for j in 0..<42 {
                let band = j % 7
                let along = CGFloat(j / 7) / 6
                let x = -R * 0.3 + (size.width + R * 0.6) * sweep - CGFloat(band) * 9
                let y = size.height * along
                ink.draw(ctx, .glow, at: CGPoint(x: x - y * 0.4, y: y), size: 26, tint: band, opacity: fadeOut * 0.9)
            }
            for j in 0..<60 {
                let q = CGPoint(x: noise(j, 7) * size.width, y: noise(j, 8) * size.height)
                let lit = Double(sweep) - Double(q.x / max(1, size.width))
                guard lit > 0 else { continue }
                let tw = sin(min(1, lit * 2) * .pi)
                ink.draw(ctx, .sparkle, at: q, size: 8 + 14 * CGFloat(tw), tint: j, angle: lit * 3, opacity: fadeOut)
            }
        } else if p.contains("rebirth") || p.contains("phoenix") {
            // embers rise from the bottom edge, then two wings of light open from the centre
            for j in 0..<40 {
                let x = noise(j, 3) * size.width
                let start = Double(noise(j, 4)) * 0.4
                let u = CGFloat(max(0, min(1, (k - start) / 0.6)))
                guard u > 0, u < 1 else { continue }
                let q = CGPoint(x: x + CGFloat(sin(Double(u) * 6 + Double(j))) * 10, y: size.height * (1 - u * 0.9))
                ink.draw(ctx, j % 3 == 0 ? bit(j) : .glow, at: q, size: 14 * (1 - u * 0.5), tint: j, opacity: Double(1 - u) * fadeOut)
            }
            if k > 0.4 {
                let f = CGFloat(min(1, (k - 0.4) / 0.4))
                for side in [-1.0, 1.0] {
                    for j in 0..<30 {
                        let row = j / 10, col = j % 10
                        let a = -Double.pi / 2 + side * (0.35 + Double(row) * 0.32) * Double(f) * 1.5
                        let d = R * f * (0.2 + 0.08 * CGFloat(col))
                        let q = CGPoint(x: c.x + CGFloat(cos(a)) * d, y: c.y + CGFloat(sin(a)) * d * 0.8)
                        ink.draw(ctx, bit(j), at: q, size: 10 + 10 * CGFloat(col) / 10, tint: row, angle: a, opacity: fadeOut)
                    }
                }
            }
        } else if p.contains("surprise") || p.contains("egg") {
            // a jewel-coloured glow swells in the middle, then pops into a burst of gems
            let swell = min(1, k / 0.5)
            ink.bloom(ctx, at: c, radius: R * CGFloat(0.15 + 0.25 * swell), color: Color.white,
                      opacity: k < 0.5 ? 0.9 : max(0, 1 - (k - 0.5) / 0.2))
            if k > 0.5 {
                let f = CGFloat((k - 0.5) / 0.5)
                for j in 0..<100 {
                    let a = Double(j) / 100 * 2 * .pi + Double(noise(j, 6)) * 0.3
                    let d = R * CGFloat(Juice.easeOut(Double(f))) * (0.4 + noise(j, 4) * 0.9)
                    let q = CGPoint(x: c.x + CGFloat(cos(a)) * d, y: c.y + CGFloat(sin(a)) * d + f * f * R * 0.25)
                    ink.draw(ctx, bit(j), at: q, size: 9 + 9 * noise(j, 5), tint: j, angle: a + Double(f) * 4, opacity: fadeOut)
                }
            }
        } else if p.contains("coronation") || p.contains("crown") || p.contains("gold") || p.contains("cookie") || p.contains("blizzard") {
            // a gentle rain over the whole board (gold, cookie crumbs, snow) in the palette
            for j in 0..<100 {
                let start = Double(noise(j, 2)) * 0.5
                let u = CGFloat(max(0, min(1, (k - start) / 0.5)))
                guard u > 0, u < 1 else { continue }
                let q = CGPoint(x: noise(j, 1) * size.width + CGFloat(sin(Double(u) * 5 + Double(j))) * 12,
                                y: -10 + (size.height + 20) * u)
                ink.draw(ctx, bit(j), at: q, size: 10 + 8 * noise(j, 3), tint: j, angle: Double(u) * 5, opacity: fadeOut)
            }
        } else if p.contains("rose") || p.contains("window") || p.contains("lily") || p.contains("armillary") || p.contains("barque") {
            // two rings bloom out and turn in opposite directions
            let open = CGFloat(Juice.backOut(min(1, k / 0.45)))
            for ring in 0..<2 {
                for j in 0..<24 {
                    let dir: Double = ring == 0 ? 1 : -1
                    let a = Double(j) / 24 * 2 * .pi + dir * k * 2
                    let r = R * open * (ring == 0 ? 0.45 : 0.85)
                    let q = CGPoint(x: c.x + CGFloat(cos(a)) * r, y: c.y + CGFloat(sin(a)) * r)
                    ink.draw(ctx, bit(j + ring), at: q, size: ring == 0 ? 14 : 20, tint: j, angle: a, opacity: fadeOut)
                }
            }
        } else {
            // fireworks in the palette
            for j in 0..<120 {
                let a = Double(j) / 120 * 2 * .pi + k
                let d = R * CGFloat(Juice.easeOut(k)) * (0.4 + noise(j, 6) * 0.9)
                let q = CGPoint(x: c.x + CGFloat(cos(a)) * d, y: c.y + CGFloat(sin(a)) * d + CGFloat(k * k) * R * 0.3)
                ink.draw(ctx, bit(j), at: q, size: 8 + 8 * noise(j, 7), tint: j, angle: a, opacity: fadeOut)
            }
        }
    }
}

/// Full-board feast of a skin (1.4 s). Reduce Motion / hot device: a half-bright flash of the skin's colour.
struct SkinFeastOverlay: View {
    let preset: String
    let colors: [Color]
    let start: Date
    /// The skin itself (palette hex for tinted sparkles, its own painted bit when present).
    var skin: SkinDef? = nil
    static let duration: Double = 1.4
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.decorFPSScale) private var decorFPSScale
    @Environment(\.decorPaused) private var decorPaused

    var body: some View {
        // 30 fps (15 in the eco tier) is plenty; paused once it is over (GameView also drops the overlay then).
        let finished = Date().timeIntervalSince(start) >= SkinFeastOverlay.duration
        let style = skin.map { SkinFXStyle(skin: $0) } ?? SkinFXStyle(colors: colors)
        TimelineView(.animation(minimumInterval: 1.0 / (30 * decorFPSScale), paused: finished)) { tl in
            let k = tl.date.timeIntervalSince(start) / SkinFeastOverlay.duration
            if k >= 0 && k < 1 {
                if reduceMotion || decorPaused {
                    SkinFX.color(colors, 0).opacity(0.25 * (1 - k))
                } else {
                    Canvas { ctx, size in
                        SkinFX.drawFeast(ctx, preset: preset, size: size, k: k, style: style)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Live skin bug (showcase, pedestals, reveal, onboarding)

/// Squash & stretch of a happy hop (legendary skins), all relative to the bug's size.
private struct HopPose: Equatable {
    var sx: CGFloat = 1, sy: CGFloat = 1, lift: CGFloat = 0
    static let rest = HopPose()
    static let crouch = HopPose(sx: 1.07, sy: 0.9, lift: 0)
    static let air = HopPose(sx: 0.95, sy: 1.07, lift: 0.09)
    static let land = HopPose(sx: 1.08, sy: 0.91, lift: 0)
}

/// A live skin bug: the painted sprite (own art, or the species sprite tinted to the skin's shell) moved as a
/// whole by GPU transforms. No pose swapping (the blink frame jerked) and no code-drawn decorations.
/// - every skin: breathing (Y +2 %, X -1 %) and a slow sway/bob, each with its own tempo per skin;
/// - epic+: a shine sweep over the shell (GlintModifier, masked to the sprite) and a palette halo;
/// - legendary / mythic: a stronger breathing halo and a happy hop with squash every 5-8 s;
/// - optional painted aura `fx_<id>_aura` behind it (Gemini art), else the soft glow.
/// Loops run only on screen, app active, not hot (`decorPaused`), not in the eco tier (`decorFPSScale` < 1),
/// Reduce Motion off. `idle: false` = a still bug (grid tiles: only the hero bug lives).
struct SkinBugView: View {
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.decorFPSScale) private var decorFPSScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    let skin: SkinDef?
    let species: Species
    var idle = true
    /// Kept for callers: every skin is drawn as painted art now (own sprite, else the tinted species sprite).
    var spriteFallback = false
    @State private var visible = false
    @State private var running = false
    @State private var breath = false
    @State private var sway = false
    @State private var hop = HopPose.rest

    private var rarity: SkinRarity { skin?.rarity ?? .common }
    private var legendary: Bool { rarity >= .legendary }

    /// 0..<1 per skin, so a grid of bugs never moves in sync.
    private var phase: Double {
        let key = skin?.id ?? species.rawValue
        let sum = key.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return Double(sum % 89) / 89
    }

    private var live: Bool {
        idle && visible && !reduceMotion && !decorPaused && decorFPSScale >= 1 && scenePhase == .active
            && !SnapshotMode.isActive
    }
    private var full: Bool { live }

    private var swayDegrees: Double {
        if SkinFX.has(skin?.slots.idle, "dance") { return 3.5 }
        if SkinFX.has(skin?.slots.idle, "nod") { return 2.2 }
        return legendary ? 2 : 1.4
    }

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                if skin != nil { halo(s) }
                shadow(s)
                bug(s)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .onAppear { visible = true; sync() }
        .onDisappear { visible = false; sync() }
        .onChange(of: live) { _ in sync() }
        .task(id: full && legendary) { await hopLoop() }
        .accessibilityLabel(Text(skin.map { $0.name } ?? species.displayName))
    }

    // MARK: Layers

    @ViewBuilder private func halo(_ s: CGFloat) -> some View {
        let glow = SkinFX.glowColor(skin)
        let base: Double = legendary ? 0.55 : (rarity >= .epic ? 0.42 : 0.3)
        ZStack {
            SoftGlow(color: glow)
                .frame(width: s * 0.92, height: s * 0.92)
            if let aura = SkinFX.fxArt(skin, "aura") {
                // Review round 13: a soft radial alpha mask (opaque to half the radius, zero by 85 %), so the
                // flat-cut edges of the aura art never show while it turns.
                KitImage(name: aura)
                    .frame(width: s * 1.04, height: s * 1.04)
                    .rotationEffect(.degrees(sway ? 6 : -6))
                    .mask(
                        RadialGradient(gradient: Gradient(stops: [
                            .init(color: .white, location: 0),
                            .init(color: .white, location: 0.5),
                            .init(color: .white.opacity(0), location: 0.85),
                        ]), center: .center, startRadius: 0, endRadius: s * 0.52)
                    )
                    .blendMode(.screen)
            }
        }
        .opacity(running && breath ? min(1, base + 0.22) : base)
        .scaleEffect(running && breath ? 1.04 : 0.98)
        .offset(y: -s * 0.02)
        .allowsHitTesting(false)
    }

    private func shadow(_ s: CGFloat) -> some View {
        Ellipse()
            .fill(Color.black.opacity(0.16))
            .frame(width: s * 0.52 * (1 - hop.lift * 1.5), height: s * 0.07)
            .offset(y: s * 0.37)
            .blur(radius: 1.5)
    }

    @ViewBuilder private func bug(_ s: CGFloat) -> some View {
        let art = skin?.art ?? species.defaultArt
        if let sp = SkinPainter.sprite(species: species, art: art, skin: skin),
           let img = BugSprites.image(sp.id, pose: "master") {
            let d = swayDegrees
            img.resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .hueRotation(sp.hue)
                .frame(width: s * 0.88, height: s * 0.88)
                .juiceGlint(full && rarity >= .epic, period: 3.2 + phase * 1.7, opacity: legendary ? 0.6 : 0.45)
                // breathing: Y up, X a touch in (volume kept), from the feet
                .scaleEffect(x: running && breath ? 0.99 : 1, y: running && breath ? 1.02 : 1, anchor: .bottom)
                // sway + bob on a slower, different tempo
                .rotationEffect(.degrees(running ? (sway ? d : -d) : 0), anchor: .bottom)
                .offset(y: running && sway ? -s * 0.012 : 0)
                // happy hop (legendaries)
                .scaleEffect(x: hop.sx, y: hop.sy, anchor: .bottom)
                .offset(y: -hop.lift * s)
        } else {
            Canvas { ctx, size in
                BugPainter.draw(ctx, in: CGRect(origin: .zero, size: size).insetBy(dx: size.width * 0.06, dy: size.height * 0.06),
                                species: species, art: art)
            }
            .frame(width: s, height: s)
        }
    }

    // MARK: Loops

    private func sync() {
        let want = live
        guard want != running else { return }
        if want {
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { running = true; breath = false; sway = false }
            let breathe = (legendary ? 1.45 : 1.7) + phase * 0.5
            withAnimation(.easeInOut(duration: breathe).repeatForever(autoreverses: true)) { breath = true }
            withAnimation(.easeInOut(duration: 2.3 + phase * 0.9).repeatForever(autoreverses: true)) { sway = true }
        } else {
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { running = false; breath = false; sway = false; hop = .rest }
        }
    }

    @MainActor private func hopLoop() async {
        guard full, legendary else { hop = .rest; return }
        func pause(_ s: Double) async -> Bool {
            do { try await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) } catch { return false }
            return !Task.isCancelled
        }
        guard await pause(1.2 + phase * 3) else { hop = .rest; return }
        while !Task.isCancelled {
            withAnimation(.easeOut(duration: 0.12)) { hop = .crouch }
            guard await pause(0.12) else { break }
            withAnimation(.easeOut(duration: 0.2)) { hop = .air }
            guard await pause(0.2) else { break }
            withAnimation(.easeIn(duration: 0.15)) { hop = .land }
            guard await pause(0.15) else { break }
            withAnimation(.spring(response: 0.38, dampingFraction: 0.42)) { hop = .rest }
            guard await pause(5 + phase * 3) else { break }
        }
        hop = .rest
    }
}

// MARK: - Preview field

/// The move the skin preview plays: a 5x5 piece of a real board (grime colours 0-5, a 3x3 block of one colour
/// in the middle) and what the skin's own species eats when it is tapped in the centre, by the game's own `Rules`.
/// Pure data, so it is testable.
struct SkinPreviewScene {
    static let side = 5
    static let tap = Pos(2, 2)
    /// Row-major grime colours. The block of colour 0 gives every species a good bite from the centre:
    /// the ant eats the row (3), the longhorn the column (3), the bee both diagonals (5), the scarab the
    /// cross (5), the caterpillar the whole block (9).
    static let grime: [Int] = [4, 4, 1, 1, 1,
                               4, 0, 0, 0, 5,
                               3, 0, 0, 0, 5,
                               3, 0, 0, 0, 5,
                               3, 2, 2, 2, 2]
    /// The middle of the picture: the part of the painting the 5x5 piece shows.
    static let artRegion = CGRect(x: 0.3, y: 0.3, width: 0.4, height: 0.4)

    let species: Species
    let before: Board
    let after: Board
    let outcome: MoveOutcome

    init(species: Species) {
        self.species = species
        let start = Board(width: Self.side, height: Self.side, cells: Self.grime.map { Cell(grime: $0, layers: 1) })
        var cells = Rules.cellsToEat(board: start, species: species, at: Self.tap)
        if cells.isEmpty { cells = [Self.tap] }
        var board = start
        outcome = Rules.apply(board: &board, cells: cells)
        before = start
        after = board
    }

    /// Painting pixels under the 25 cells (the flat colours the board shows where it has no picture).
    static func pixels(of painting: Painting?) -> [RGB] {
        guard let painting, painting.width > 0, painting.height > 0 else { return [] }
        var out: [RGB] = []
        out.reserveCapacity(side * side)
        for r in 0..<side {
            for c in 0..<side {
                let fx = artRegion.minX + (CGFloat(c) + 0.5) / CGFloat(side) * artRegion.width
                let fy = artRegion.minY + (CGFloat(r) + 0.5) / CGFloat(side) * artRegion.height
                out.append(painting.color(x: min(painting.width - 1, Int(fx * CGFloat(painting.width))),
                                          y: min(painting.height - 1, Int(fy * CGFloat(painting.height)))))
            }
        }
        return out
    }
}

/// Preview of a skin on a real piece of the board (hero card, "Take into squad" preview). Round 14 (item 13):
/// the field is drawn by the game's own `BoardRenderer` (painted grime tiles over a painting, the real eat
/// animation with the skin's run, bite and trail), not by a code-drawn sketch. The move plays three times when
/// the preview appears and then rests on a still frame (the bug in mid-bite): no endless loop.
struct SkinPreviewField: View {
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.decorFPSScale) private var decorFPSScale
    let skin: SkinDef
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false
    @State private var started: Date?
    @State private var finished = false
    @State private var art: CGImage?
    static let plays = 3
    /// Pause on the cleaned piece between two plays.
    static let gap: Double = 0.45

    var body: some View {
        let species = Species(rawValue: skin.species) ?? .ant
        let scene = SkinPreviewScene(species: species)
        let painting = PaintingStore.shared.paintings.first
        let anim = EatAnimation(species: species, art: skin.art, golden: false, outcome: scene.outcome,
                                before: scene.before, skin: skin)
        let snap = BoardSnapshot(board: scene.after, pixels: SkinPreviewScene.pixels(of: painting), colorBlind: false,
                                 preview: [], art: art, artRegion: CGRect(x: 0, y: 0, width: 1, height: 1))
        let still = reduceMotion || decorPaused || SnapshotMode.isActive || finished || started == nil
        // The still frame: the bug on its second cell, the first one already clean.
        let restT = anim.eatTime(min(1, max(0, anim.cells.count - 1))) + 0.03
        let cycle = anim.total + Self.gap
        TimelineView(.animation(minimumInterval: 1.0 / (30 * decorFPSScale),
                                paused: still || !onScreen || scenePhase != .active)) { tl in
            Canvas { ctx, size in
                var t = restT
                if !still, let started {
                    let elapsed = tl.date.timeIntervalSince(started)
                    if elapsed >= 0, elapsed < cycle * Double(Self.plays) {
                        t = elapsed.truncatingRemainder(dividingBy: cycle)
                    }
                }
                BoardRenderer.draw(ctx, size: size, snap: snap, anim: t < anim.total ? anim : nil, t: t)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 3))
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        // Plays on every appearance (and for a new skin), then stops the timeline for good.
        .task(id: skin.id) {
            finished = false
            started = Date()
            if art == nil, let id = painting?.id {
                let region = SkinPreviewScene.artRegion
                let piece = await Task.detached(priority: .utility) {
                    ArtImages.painting(id).flatMap { ArtImages.boardPiece($0, region: region, maxSide: 256)?.image }
                }.value
                if !Task.isCancelled { art = piece }
            }
            try? await Task.sleep(nanoseconds: UInt64((cycle * Double(Self.plays) + 0.1) * 1_000_000_000))
            if !Task.isCancelled { finished = true }
        }
        .accessibilityHidden(true)
    }
}
