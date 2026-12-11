//
//  SkinFX.swift
//  UI
//
//  Skin presets (doc 09 1.5, doc 10 4.4-4.5): every skin slot (`look`, `run`, `bite`, `trail`, `sfx`, `feast`,
//  `idle`) is a preset id from `Resources/skins.json`, drawn here with SwiftUI Canvas over the base `BugPainter`
//  bug. Colours come from the skin's own `palette` (data), numbers from `fx[slot]` (count, size, life...).
//  Each legendary gets its own look, run, bite, trail and feast, so they are visibly different on the board:
//  Starry Ant (swirls, comet arc, brush dabs, swirl trail, starry vortex), Clockwork Longhorn (gears, clock
//  hands at the local time, wind-up run, ratchet gears, clock tower), Crystal Dragonfly (facets, prism band,
//  hover-dart, shards, prism rays, refraction), Phoenix (embers, flame crest, blaze, ash, feathers, rebirth),
//  Fabergé Scarab (enamel, filigree, gems, egg run, jeweller sparks, gold leaf, surprise egg) and the rest.
//  Particle budgets: trail <= 40 alive, feast <= 120. Reduce Motion: no rotation, twinkle or trail
//  particles; the feast becomes a half-bright colour flash (sound and haptics stay).
//

import SwiftUI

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

    static func star4(_ c: CGPoint, _ r: CGFloat) -> Path { BugPainter.drawSparkleShape(center: c, size: r) }

    static func gear(_ c: CGPoint, radius r: CGFloat, teeth: Int, angle: Double) -> Path {
        var p = Path()
        let n = teeth * 2
        for i in 0...n {
            let a = angle + Double(i) / Double(n) * 2 * .pi
            let rr = i % 2 == 0 ? r : r * 0.78
            let pt = CGPoint(x: c.x + rr * CGFloat(cos(a)), y: c.y + rr * CGFloat(sin(a)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        p.addEllipse(in: CGRect(x: c.x - r * 0.3, y: c.y - r * 0.3, width: r * 0.6, height: r * 0.6))
        return p
    }

    static func flame(_ base: CGPoint, height h: CGFloat, width w: CGFloat, sway: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: base.x - w, y: base.y))
        p.addQuadCurve(to: CGPoint(x: base.x + sway, y: base.y - h), control: CGPoint(x: base.x - w * 1.2, y: base.y - h * 0.6))
        p.addQuadCurve(to: CGPoint(x: base.x + w, y: base.y), control: CGPoint(x: base.x + w * 1.2, y: base.y - h * 0.5))
        p.closeSubpath()
        return p
    }

    static func diamond(_ c: CGPoint, _ r: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: c.y - r))
        p.addLine(to: CGPoint(x: c.x + r * 0.7, y: c.y))
        p.addLine(to: CGPoint(x: c.x, y: c.y + r))
        p.addLine(to: CGPoint(x: c.x - r * 0.7, y: c.y))
        p.closeSubpath()
        return p
    }

    static func noise(_ a: Int, _ b: Int) -> CGFloat { BoardRenderer.noise(a, b, 97) }
}

// MARK: - Look

/// A bug wearing a skin: the base bug in the skin's art plus the look overlay of its preset.
enum SkinPainter {
    static func draw(_ ctx: GraphicsContext, in rect: CGRect, species: Species, art: CardArt, skin: SkinDef?,
                     legPhase: Double = 0, golden: Bool = false, jaw: CGFloat = -1, blink: CGFloat = 0,
                     antennaSwing: CGFloat = 0, t: Double = 0) {
        // Crystal dragonfly: bee body stretched x1.3.
        var body = rect
        if SkinFX.has(skin?.slots.look, "crystal", "dragonfly") {
            body = rect.insetBy(dx: rect.width * 0.06, dy: -rect.height * 0.12)
        }
        if let skin, SkinFX.has(skin.slots.look, "crystal", "dragonfly") {
            drawWings(ctx, rect: rect, colors: SkinFX.colors(skin), t: t)
        }
        BugPainter.draw(ctx, in: body, species: species, art: art, legPhase: legPhase, golden: golden,
                        jaw: jaw, blink: blink, antennaSwing: antennaSwing)
        guard let skin else { return }
        drawLook(ctx, rect: body, look: skin.slots.look, colors: SkinFX.colors(skin), t: t)
    }

    private static func drawWings(_ ctx: GraphicsContext, rect: CGRect, colors: [Color], t: Double) {
        let s = min(rect.width, rect.height)
        let c = CGPoint(x: rect.midX, y: rect.midY - s * 0.05)
        let flutter = 0.6 + 0.4 * abs(sin(t * 30))
        for (dx, dy, a) in [(-1.0, -0.08, -0.35), (1.0, -0.08, 0.35), (-1.0, 0.1, -0.15), (1.0, 0.1, 0.15)] {
            var w = Path(ellipseIn: CGRect(x: 0, y: -s * 0.125 * CGFloat(flutter), width: s * 0.45, height: s * 0.25 * CGFloat(flutter)))
            let tr = CGAffineTransform(scaleX: CGFloat(dx), y: 1).rotated(by: CGFloat(a))
                .concatenating(CGAffineTransform(translationX: c.x, y: c.y + s * CGFloat(dy)))
            w = w.applying(tr)
            ctx.fill(w, with: .color(Color.white.opacity(0.25)))
            ctx.stroke(w, with: .color(SkinFX.color(colors, 0).opacity(0.9)), lineWidth: 1)
        }
    }

    /// Look overlays by preset keyword (doc 10 4.4.1-4.4.7, 4.5, 4.7).
    static func drawLook(_ ctx: GraphicsContext, rect: CGRect, look: String, colors: [Color], t: Double) {
        let s = min(rect.width, rect.height)
        let c = CGPoint(x: rect.midX, y: rect.midY + s * 0.04)
        let l = look.lowercased()
        let still = Juice.reduceMotion
        func col(_ i: Int) -> Color { SkinFX.color(colors, i) }
        var shell = ctx
        shell.clip(to: Path(ellipseIn: CGRect(x: c.x - s * 0.22, y: c.y - s * 0.2, width: s * 0.44, height: s * 0.48)))

        if l.contains("starry") {
            let rot = still ? 0 : t * 2 * .pi / 8
            for k in 0..<6 {
                var sw = Path()
                let a = rot + Double(k) * .pi / 3
                let p0 = CGPoint(x: c.x + CGFloat(cos(a)) * s * 0.05, y: c.y + CGFloat(sin(a)) * s * 0.05)
                sw.move(to: p0)
                sw.addCurve(to: CGPoint(x: c.x + CGFloat(cos(a + 1.6)) * s * 0.18, y: c.y + CGFloat(sin(a + 1.6)) * s * 0.18),
                            control1: CGPoint(x: c.x + CGFloat(cos(a + 0.5)) * s * 0.2, y: c.y + CGFloat(sin(a + 0.5)) * s * 0.2),
                            control2: CGPoint(x: c.x + CGFloat(cos(a + 1.1)) * s * 0.08, y: c.y + CGFloat(sin(a + 1.1)) * s * 0.08))
                shell.stroke(sw, with: .color(col(2 + k % 3).opacity(k % 3 == 2 ? 0.7 : 1)), lineWidth: s * 0.03)
            }
            for k in 0..<3 {
                let tw = still ? 0.8 : 0.4 + 0.6 * max(0, sin(t * 2 * .pi / 1.2 - Double(k) * 2.1))
                var cc = ctx
                cc.opacity = tw
                let p = CGPoint(x: c.x + [-0.1, 0.09, 0.0][k] * s, y: c.y + [-0.06, 0.02, 0.13][k] * s)
                cc.fill(SkinFX.star4(p, s * 0.05), with: .color(col(4)))
            }
            // crescent tips on the antennae
            for side in [-1.0, 1.0] {
                let p = CGPoint(x: rect.midX + CGFloat(side) * s * 0.16, y: rect.midY - s * 0.43)
                var moon = Path(ellipseIn: CGRect(x: p.x - s * 0.035, y: p.y - s * 0.035, width: s * 0.07, height: s * 0.07))
                moon.addEllipse(in: CGRect(x: p.x - s * 0.015, y: p.y - s * 0.045, width: s * 0.06, height: s * 0.06))
                ctx.fill(moon, with: .color(col(2)), style: FillStyle(eoFill: true))
            }
        } else if l.contains("clock") {
            let a = still ? 0 : t * 2 * .pi * 0.5
            shell.fill(SkinFX.gear(CGPoint(x: c.x - s * 0.06, y: c.y - s * 0.02), radius: s * 0.1, teeth: 12, angle: a),
                       with: .color(col(3)), style: FillStyle(eoFill: true))
            shell.fill(SkinFX.gear(CGPoint(x: c.x + s * 0.08, y: c.y + s * 0.1), radius: s * 0.07, teeth: 12, angle: -a * 0.7 / 0.5),
                       with: .color(col(3)), style: FillStyle(eoFill: true))
            for k in 0..<6 {
                let ang = Double(k) / 6 * 2 * .pi
                shell.fill(Path(ellipseIn: CGRect(x: c.x + CGFloat(cos(ang)) * s * 0.18 - 2, y: c.y + CGFloat(sin(ang)) * s * 0.2 - 2,
                                                  width: 4, height: 4)), with: .color(col(4)))
            }
            // antennae = clock hands showing the local time
            let comps = Calendar.current.dateComponents([.hour, .minute], from: Date())
            let mins = Double(comps.minute ?? 0), hours = Double((comps.hour ?? 0) % 12) + mins / 60
            let head = CGPoint(x: rect.midX, y: rect.midY - s * 0.3)
            for (len, ang, w) in [(s * 0.16, hours / 12 * 2 * .pi, s * 0.03), (s * 0.24, mins / 60 * 2 * .pi, s * 0.018)] {
                var hand = Path()
                hand.move(to: head)
                hand.addLine(to: CGPoint(x: head.x + CGFloat(sin(ang)) * len, y: head.y - CGFloat(cos(ang)) * len))
                ctx.stroke(hand, with: .color(col(5)), style: StrokeStyle(lineWidth: w, lineCap: .round))
            }
            // wind-up key on the tail
            let tail = CGPoint(x: rect.midX, y: rect.midY + s * 0.32)
            ctx.stroke(Path(ellipseIn: CGRect(x: tail.x - s * 0.06, y: tail.y, width: s * 0.05, height: s * 0.07)), with: .color(col(4)), lineWidth: 2)
            ctx.stroke(Path(ellipseIn: CGRect(x: tail.x + s * 0.01, y: tail.y, width: s * 0.05, height: s * 0.07)), with: .color(col(4)), lineWidth: 2)
        } else if l.contains("crystal") || l.contains("dragonfly") {
            for k in 0..<6 {
                var f = Path()
                let a0 = Double(k) / 6 * 2 * .pi, a1 = Double(k + 1) / 6 * 2 * .pi
                f.move(to: c)
                f.addLine(to: CGPoint(x: c.x + CGFloat(cos(a0)) * s * 0.3, y: c.y + CGFloat(sin(a0)) * s * 0.3))
                f.addLine(to: CGPoint(x: c.x + CGFloat(cos(a1)) * s * 0.3, y: c.y + CGFloat(sin(a1)) * s * 0.3))
                f.closeSubpath()
                shell.fill(f, with: .color(col(k % 3)))
                shell.stroke(f, with: .color(Color.white.opacity(0.6)), lineWidth: 0.8)
            }
            if !still {
                let k = CGFloat((t / 2.4).truncatingRemainder(dividingBy: 1))
                let x = c.x - s * 0.3 + s * 0.6 * k
                shell.fill(Path(CGRect(x: x, y: c.y - s * 0.3, width: s * 0.06, height: s * 0.6)),
                           with: .linearGradient(Gradient(colors: [Theme.red.opacity(0.5), Theme.coin.opacity(0.5), Theme.green.opacity(0.5), Theme.blue.opacity(0.5), Theme.purple.opacity(0.5)]),
                                                 startPoint: CGPoint(x: x, y: c.y), endPoint: CGPoint(x: x + s * 0.06, y: c.y)))
            }
        } else if l.contains("phoenix") || l.contains("ember") {
            shell.fill(Path(CGRect(x: c.x - s * 0.3, y: c.y - s * 0.3, width: s * 0.6, height: s * 0.6)),
                       with: .radialGradient(Gradient(colors: [col(0), col(1), col(2)]), center: c, startRadius: 0, endRadius: s * 0.28))
            let flick = still ? 1 : 0.9 + 0.2 * abs(sin(t * 12 * .pi))
            for k in 0..<3 {
                let base = CGPoint(x: rect.midX + CGFloat(k - 1) * s * 0.06, y: rect.midY - s * 0.34)
                ctx.fill(SkinFX.flame(base, height: s * 0.14 * CGFloat(flick) * (k == 1 ? 1.2 : 0.9), width: s * 0.03, sway: 0),
                         with: .color(col(k % 2)))
            }
        } else if l.contains("faberge") || l.contains("enamel") {
            shell.fill(Path(CGRect(x: c.x - s * 0.3, y: c.y - s * 0.3, width: s * 0.6, height: s * 0.6)), with: .color(col(0)))
            for k in 0..<24 {
                var g = Path()
                let a = Double(k) / 24 * 2 * .pi
                g.move(to: c)
                g.addLine(to: CGPoint(x: c.x + CGFloat(cos(a)) * s * 0.3, y: c.y + CGFloat(sin(a)) * s * 0.3))
                shell.stroke(g, with: .color(col(1).opacity(0.7)), lineWidth: 0.6)
            }
            var fil = Path()
            fil.move(to: CGPoint(x: c.x, y: c.y - s * 0.22)); fil.addLine(to: CGPoint(x: c.x, y: c.y + s * 0.26))
            fil.move(to: CGPoint(x: c.x - s * 0.22, y: c.y)); fil.addQuadCurve(to: CGPoint(x: c.x + s * 0.22, y: c.y), control: CGPoint(x: c.x, y: c.y + s * 0.08))
            shell.stroke(fil, with: .color(col(2)), lineWidth: 1.5)
            shell.fill(Path(ellipseIn: CGRect(x: c.x - s * 0.18, y: c.y - s * 0.2, width: s * 0.14, height: s * 0.08)), with: .color(Color.white.opacity(0.4)))
            let lit = Int((t / 0.4).truncatingRemainder(dividingBy: 8))
            for k in 0..<8 {
                let a = Double(k) / 8 * 2 * .pi
                let p = CGPoint(x: c.x + CGFloat(cos(a)) * s * 0.16, y: c.y + CGFloat(sin(a)) * s * 0.18)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - s * 0.025, y: p.y - s * 0.025, width: s * 0.05, height: s * 0.05)),
                         with: .color([Theme.red, Theme.green, Color.white][k % 3]))
                if k == lit && !still { ctx.fill(SkinFX.star4(p, s * 0.04), with: .color(.white)) }
            }
        } else if l.contains("stained") {
            for k in 0..<6 {
                let r = CGRect(x: c.x - s * 0.22 + CGFloat(k % 3) * s * 0.15, y: c.y - s * 0.2 + CGFloat(k / 3) * s * 0.24,
                               width: s * 0.15, height: s * 0.24)
                shell.fill(Path(r), with: .color(col(1 + k % 4)))
                shell.stroke(Path(r), with: .color(col(0)), lineWidth: 2)
            }
        } else if l.contains("porcelain") {
            shell.fill(Path(CGRect(x: c.x - s * 0.3, y: c.y - s * 0.3, width: s * 0.6, height: s * 0.6)), with: .color(col(0)))
            for k in 0..<5 {
                let p = CGPoint(x: c.x + CGFloat(SkinFX.noise(k, 1) - 0.5) * s * 0.36, y: c.y + CGFloat(SkinFX.noise(k, 2) - 0.5) * s * 0.36)
                for j in 0..<5 {
                    let a = Double(j) / 5 * 2 * .pi
                    shell.fill(Path(ellipseIn: CGRect(x: p.x + CGFloat(cos(a)) * s * 0.03 - s * 0.018, y: p.y + CGFloat(sin(a)) * s * 0.03 - s * 0.018,
                                                      width: s * 0.036, height: s * 0.036)), with: .color(col(1)))
                }
            }
        } else if l.contains("conductor") {
            shell.fill(Path(CGRect(x: c.x - s * 0.3, y: c.y - s * 0.3, width: s * 0.6, height: s * 0.6)), with: .color(col(0)))
            shell.fill(Path(CGRect(x: c.x - s * 0.05, y: c.y - s * 0.22, width: s * 0.1, height: s * 0.4)), with: .color(col(1)))
            var bow = Path()
            let b = CGPoint(x: c.x, y: c.y - s * 0.2)
            bow.move(to: b); bow.addLine(to: CGPoint(x: b.x - s * 0.07, y: b.y - s * 0.04)); bow.addLine(to: CGPoint(x: b.x - s * 0.07, y: b.y + s * 0.04)); bow.closeSubpath()
            bow.move(to: b); bow.addLine(to: CGPoint(x: b.x + s * 0.07, y: b.y - s * 0.04)); bow.addLine(to: CGPoint(x: b.x + s * 0.07, y: b.y + s * 0.04)); bow.closeSubpath()
            ctx.fill(bow, with: .color(col(0)))
            var baton = Path()
            let swing = still ? 0 : sin(t * 3) * 0.4
            baton.move(to: CGPoint(x: c.x + s * 0.18, y: c.y - s * 0.05))
            baton.addLine(to: CGPoint(x: c.x + s * 0.18 + CGFloat(cos(-0.9 + swing)) * s * 0.22, y: c.y - s * 0.05 + CGFloat(sin(-0.9 + swing)) * s * 0.22))
            ctx.stroke(baton, with: .color(.white), lineWidth: 1.5)
        } else if l.contains("astronomer") {
            shell.fill(Path(CGRect(x: c.x - s * 0.3, y: c.y - s * 0.3, width: s * 0.6, height: s * 0.6)), with: .color(col(0)))
            for k in 0..<3 {
                let r = s * (0.24 + 0.06 * CGFloat(k))
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r * 0.45, width: r * 2, height: r * 0.9)), with: .color(col(1).opacity(0.5)), lineWidth: 0.8)
                let a = (still ? 0 : t * (0.8 + Double(k) * 0.4)) + Double(k) * 2
                let p = CGPoint(x: c.x + CGFloat(cos(a)) * r, y: c.y + CGFloat(sin(a)) * r * 0.45)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - s * 0.03, y: p.y - s * 0.03, width: s * 0.06, height: s * 0.06)), with: .color(col(k + 1)))
            }
        } else if l.contains("ice") {
            for k in 0..<6 {
                var spike = Path()
                let a = Double(k) / 6 * 2 * .pi
                spike.move(to: c)
                spike.addLine(to: CGPoint(x: c.x + CGFloat(cos(a)) * s * 0.2, y: c.y + CGFloat(sin(a)) * s * 0.2))
                shell.stroke(spike, with: .color(Color.white.opacity(0.85)), lineWidth: 1.2)
            }
            shell.fill(Path(CGRect(x: c.x - s * 0.3, y: c.y - s * 0.3, width: s * 0.6, height: s * 0.6)), with: .color(col(0).opacity(0.25)))
        } else if l.contains("jade") || l.contains("dragon") {
            for k in 0..<10 {
                let p = CGPoint(x: c.x + CGFloat(k % 3 - 1) * s * 0.12, y: c.y - s * 0.2 + CGFloat(k / 3) * s * 0.1)
                shell.stroke(Path(ellipseIn: CGRect(x: p.x - s * 0.06, y: p.y - s * 0.04, width: s * 0.12, height: s * 0.08)).trimmedPath(from: 0, to: 0.5),
                             with: .color(col(1)), lineWidth: 1.2)
            }
            ctx.fill(Path(ellipseIn: CGRect(x: rect.midX - s * 0.04, y: rect.midY - s * 0.36, width: s * 0.08, height: s * 0.05)), with: .color(col(2)))
        } else if l.contains("pharaoh") {
            for k in 0..<5 {
                shell.fill(Path(CGRect(x: c.x - s * 0.3, y: c.y - s * 0.2 + CGFloat(k) * s * 0.09, width: s * 0.6, height: s * 0.04)),
                           with: .color(col(k % 2)))
            }
            let rise = still ? 1 : min(1, (t.truncatingRemainder(dividingBy: 6)) / 1.5)
            ctx.fill(Path(ellipseIn: CGRect(x: rect.midX - s * 0.07, y: rect.midY - s * 0.38 - CGFloat(rise) * s * 0.06, width: s * 0.14, height: s * 0.14)),
                     with: .color(col(1)))
        } else if l.contains("monet") {
            for k in 0..<9 {
                let p = CGPoint(x: c.x + CGFloat(SkinFX.noise(k, 3) - 0.5) * s * 0.4, y: c.y + CGFloat(SkinFX.noise(k, 4) - 0.5) * s * 0.4)
                var dab = Path(roundedRect: CGRect(x: -s * 0.05, y: -s * 0.02, width: s * 0.1, height: s * 0.04), cornerRadius: s * 0.02)
                dab = dab.applying(CGAffineTransform(rotationAngle: CGFloat(SkinFX.noise(k, 5)) * 3).concatenating(CGAffineTransform(translationX: p.x, y: p.y)))
                shell.fill(dab, with: .color(col(k % 3)))
            }
        } else if l.contains("guard") {
            ctx.fill(Path(roundedRect: CGRect(x: rect.midX - s * 0.1, y: rect.midY - s * 0.5, width: s * 0.2, height: s * 0.2), cornerRadius: s * 0.08),
                     with: .color(Theme.ink))
            for k in 0..<3 {
                shell.fill(Path(ellipseIn: CGRect(x: c.x - s * 0.02, y: c.y - s * 0.12 + CGFloat(k) * s * 0.1, width: s * 0.04, height: s * 0.04)),
                           with: .color(col(1)))
            }
        } else if l.contains("chancellor") || l.contains("ermine") {
            shell.fill(Path(CGRect(x: c.x - s * 0.3, y: c.y - s * 0.25, width: s * 0.6, height: s * 0.12)), with: .color(.white))
            for k in 0..<5 {
                shell.fill(Path(ellipseIn: CGRect(x: c.x - s * 0.2 + CGFloat(k) * s * 0.09, y: c.y - s * 0.21, width: s * 0.025, height: s * 0.035)),
                           with: .color(Theme.ink))
            }
        } else if l.contains("empress") {
            for k in 0..<4 {
                shell.fill(SkinFX.star4(CGPoint(x: c.x + CGFloat(k % 2 == 0 ? -1 : 1) * s * 0.08, y: c.y - s * 0.08 + CGFloat(k / 2) * s * 0.16), s * 0.04),
                           with: .color(col(1)))
            }
            drawCrown(ctx, at: CGPoint(x: rect.midX, y: rect.midY - s * 0.4), width: s * 0.16, color: col(1), tiara: true)
        } else if l.contains("lady") || l.contains("maid") || l.contains("ruff") {
            let ruff = CGPoint(x: rect.midX, y: rect.midY - s * 0.18)
            for k in 0..<12 {
                let a = Double(k) / 12 * 2 * .pi
                ctx.fill(Path(ellipseIn: CGRect(x: ruff.x + CGFloat(cos(a)) * s * 0.1 - s * 0.03, y: ruff.y + CGFloat(sin(a)) * s * 0.05 - s * 0.03,
                                                width: s * 0.06, height: s * 0.06)), with: .color(.white))
            }
        } else if l.contains("king") {
            for k in 0..<4 {
                shell.fill(SkinFX.star4(CGPoint(x: c.x + CGFloat(k % 2 == 0 ? -1 : 1) * s * 0.09, y: c.y - s * 0.06 + CGFloat(k / 2) * s * 0.16), s * 0.035),
                           with: .color(col(1)))
            }
            drawCrown(ctx, at: CGPoint(x: rect.midX, y: rect.midY - s * 0.42), width: s * 0.2, color: col(1), tiara: false)
        } else if l.contains("leonardo") || l.contains("parchment") {
            shell.fill(Path(CGRect(x: c.x - s * 0.3, y: c.y - s * 0.3, width: s * 0.6, height: s * 0.6)), with: .color(col(0)))
            for k in 0..<5 {
                var line = Path()
                let y = c.y - s * 0.16 + CGFloat(k) * s * 0.08
                line.move(to: CGPoint(x: c.x - s * 0.16, y: y))
                line.addQuadCurve(to: CGPoint(x: c.x + s * 0.16, y: y), control: CGPoint(x: c.x, y: y - s * 0.03))
                shell.stroke(line, with: .color(col(1).opacity(0.7)), lineWidth: 0.7)
            }
            shell.stroke(Path(ellipseIn: CGRect(x: c.x - s * 0.1, y: c.y - s * 0.1, width: s * 0.2, height: s * 0.2)), with: .color(col(1)), lineWidth: 0.8)
        } else if !colors.isEmpty, colors.count > 1 {
            shell.fill(Path(ellipseIn: CGRect(x: c.x - s * 0.08, y: c.y - s * 0.08, width: s * 0.16, height: s * 0.16)), with: .color(col(1).opacity(0.5)))
        }
    }

    static func drawCrown(_ ctx: GraphicsContext, at p: CGPoint, width w: CGFloat, color: Color, tiara: Bool) {
        var cr = Path()
        let h = w * (tiara ? 0.35 : 0.55)
        cr.move(to: CGPoint(x: p.x - w / 2, y: p.y + h / 2))
        cr.addLine(to: CGPoint(x: p.x - w / 2, y: p.y - h / 2))
        cr.addLine(to: CGPoint(x: p.x - w / 4, y: p.y))
        cr.addLine(to: CGPoint(x: p.x, y: p.y - h / 2 - (tiara ? w * 0.1 : 0)))
        cr.addLine(to: CGPoint(x: p.x + w / 4, y: p.y))
        cr.addLine(to: CGPoint(x: p.x + w / 2, y: p.y - h / 2))
        cr.addLine(to: CGPoint(x: p.x + w / 2, y: p.y + h / 2))
        cr.closeSubpath()
        ctx.fill(cr, with: .color(color))
        ctx.stroke(cr, with: .color(Theme.goldDark), lineWidth: 1)
    }
}

// MARK: - Run / bite / trail on the board

/// How the run preset changes the approach of the bug (BoardRenderer.drawBug).
struct RunStyle {
    var arc = false        // quadratic arc from the board edge (arc_comet, hover_dart, flight)
    var comet = false      // 10-dot comet tail
    var jerky = false      // wind-up: moves in 6 jerks
    var hop = false        // hops
    var spin = false       // tumble
    var teleport = false   // invisible until a flash on the first cell
    var flames = false     // blaze: fire streak behind
    var egg = false        // Fabergé: closed egg that opens on arrival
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
    /// Bite effect on one eaten cell, `dt` = seconds since the bite (0...0.4).
    static func drawBite(_ ctx: GraphicsContext, preset: String, center c: CGPoint, cell: CGFloat, dt: Double,
                         colors: [Color], pixel: Color, seed: Int) {
        let k = CGFloat(min(1, max(0, dt / 0.35)))
        var g = ctx
        g.opacity = Double(1 - k)
        let p = preset.lowercased()
        if p.contains("brush") {
            // brush dab: rounded stroke in the painting's colour under the cell, +-20 deg
            var dab = Path(roundedRect: CGRect(x: -cell * 0.45, y: -cell * 0.22, width: cell * 0.9, height: cell * 0.45), cornerRadius: cell * 0.2)
            let ang = (Double(noise(seed, 1)) - 0.5) * 0.7
            dab = dab.applying(CGAffineTransform(rotationAngle: CGFloat(ang)).concatenating(CGAffineTransform(translationX: c.x, y: c.y)))
            g.opacity = dt < 0.05 ? 1 : Double(1 - k)
            g.fill(dab, with: .color(pixel))
            g.stroke(dab, with: .color(Color.white.opacity(0.35)), lineWidth: 1)
        } else if p.contains("ratchet") || p.contains("gear") {
            let fall = 6.4 * cell * CGFloat(dt * dt) * 0.5
            g.fill(gear(CGPoint(x: c.x, y: c.y + fall), radius: cell * 0.25, teeth: 8, angle: dt * 12),
                   with: .color(color(colors, 3)), style: FillStyle(eoFill: true))
        } else if p.contains("shard") || p.contains("crystal") || p.contains("glass") {
            if dt < 0.08 {
                ctx.fill(Path(roundedRect: CGRect(x: c.x - cell / 2, y: c.y - cell / 2, width: cell, height: cell), cornerRadius: cell * 0.1),
                         with: .color(Color.white.opacity(0.6)))
            } else {
                for j in 0..<6 {
                    let a = Double(j) / 6 * 2 * .pi
                    let d = cell * 0.6 * k
                    var tri = Path()
                    let q = CGPoint(x: c.x + CGFloat(cos(a)) * d, y: c.y + CGFloat(sin(a)) * d)
                    tri.move(to: CGPoint(x: q.x, y: q.y - cell * 0.1))
                    tri.addLine(to: CGPoint(x: q.x + cell * 0.09, y: q.y + cell * 0.07))
                    tri.addLine(to: CGPoint(x: q.x - cell * 0.09, y: q.y + cell * 0.07))
                    tri.closeSubpath()
                    g.fill(tri, with: .color(color(colors, j)))
                }
                g.fill(star4(c, cell * 0.2), with: .color(.white))
            }
        } else if p.contains("ember") || p.contains("ash") {
            if dt < 0.06 {
                ctx.fill(Path(CGRect(x: c.x - cell / 2, y: c.y - cell / 2, width: cell, height: cell)), with: .color(color(colors, 1).opacity(0.7)))
            }
            for j in 0..<6 {
                let x = c.x + (noise(seed, j) - 0.5) * cell
                let y = c.y - cell * 1.2 * k - noise(seed, j + 9) * cell * 0.3
                g.fill(Path(ellipseIn: CGRect(x: x - 1.5, y: y - 1.5, width: 3, height: 3)), with: .color(j % 2 == 0 ? Theme.inkSoft : color(colors, 0)))
            }
        } else if p.contains("jewel") || p.contains("diamond") || p.contains("spark") {
            g.fill(star4(c, cell * 0.3 * (0.6 + k)), with: .color(.white))
            g.fill(star4(c, cell * 0.15), with: .color(color(colors, 1)))
        } else if p.contains("laser") || p.contains("beam") {
            g.stroke(Path { $0.move(to: CGPoint(x: c.x, y: c.y - cell)); $0.addLine(to: c) }, with: .color(color(colors, 0)), lineWidth: cell * 0.12)
        } else if p.contains("bubble") {
            g.stroke(Path(ellipseIn: CGRect(x: c.x - cell * 0.3 * k, y: c.y - cell * 0.3 * k - cell * 0.3 * k, width: cell * 0.6 * k, height: cell * 0.6 * k)),
                     with: .color(color(colors, 0)), lineWidth: 1.5)
        } else if p.contains("petal") || p.contains("fan") || p.contains("seal") {
            for j in 0..<5 {
                let a = Double(j) / 5 * 2 * .pi + Double(k)
                var leaf = Path(ellipseIn: CGRect(x: -cell * 0.08, y: -cell * 0.18, width: cell * 0.16, height: cell * 0.36))
                leaf = leaf.applying(CGAffineTransform(rotationAngle: CGFloat(a)).concatenating(
                    CGAffineTransform(translationX: c.x + CGFloat(cos(a)) * cell * 0.4 * k, y: c.y + CGFloat(sin(a)) * cell * 0.4 * k)))
                g.fill(leaf, with: .color(color(colors, j)))
            }
        } else if p.contains("hammer") || p.contains("drum") || p.contains("scepter") || p.contains("baton") {
            g.stroke(Path(ellipseIn: CGRect(x: c.x - cell * 0.5 * k, y: c.y - cell * 0.5 * k, width: cell * k, height: cell * k)),
                     with: .color(color(colors, 1)), lineWidth: 3)
        } else {
            g.fill(star4(c, cell * 0.25), with: .color(color(colors, seed)))
        }
    }

    /// Trail on one eaten cell, `dt` = seconds since the bite (0...life). <= 3 particles per cell, so a
    /// move of 13+ cells stays within the 40-particle trail budget.
    static func drawTrail(_ ctx: GraphicsContext, preset: String, center c: CGPoint, cell: CGFloat, dt: Double,
                          life: Double, colors: [Color], seed: Int) {
        guard dt >= 0, dt < life, !Juice.reduceMotion else { return }
        let k = CGFloat(dt / life)
        var g = ctx
        g.opacity = Double(1 - k)
        let p = preset.lowercased()
        for j in 0..<3 {
            let col = color(colors, seed + j)
            let jx = (noise(seed, j * 3) - 0.5) * cell * 0.8
            let jy = (noise(seed, j * 3 + 1) - 0.5) * cell * 0.8
            let q = CGPoint(x: c.x + jx, y: c.y + jy)
            if p.contains("swirl") {
                var arc = Path()
                let a0 = Double(k) * 4 + Double(j) * 2
                arc.addArc(center: q, radius: cell * 0.3, startAngle: .radians(a0), endAngle: .radians(a0 + 2.1), clockwise: false)
                g.stroke(arc, with: .color(col), style: StrokeStyle(lineWidth: cell * 0.06, lineCap: .round))
            } else if p.contains("gear") {
                g.fill(gear(CGPoint(x: q.x + cell * 0.6 * k, y: q.y), radius: cell * 0.15, teeth: 8, angle: Double(k) * 6),
                       with: .color(col), style: FillStyle(eoFill: true))
            } else if p.contains("prism") || p.contains("light") {
                var ray = Path()
                ray.move(to: CGPoint(x: q.x - cell * 0.4, y: q.y - cell * 0.4))
                ray.addLine(to: CGPoint(x: q.x + cell * 0.4, y: q.y + cell * 0.4))
                let rainbow = [Theme.red, Theme.accent, Theme.coin, Theme.green, Theme.blue, Theme.purple]
                g.stroke(ray, with: .color(rainbow[(seed + j) % rainbow.count]), lineWidth: 2)
            } else if p.contains("feather") || p.contains("ember") {
                if k < 0.3 {
                    g.fill(Path(ellipseIn: CGRect(x: q.x - 2, y: q.y - cell * k * 2 - 2, width: 4, height: 4)), with: .color(color(colors, 1)))
                } else {
                    var f = Path(ellipseIn: CGRect(x: -cell * 0.06, y: -cell * 0.16, width: cell * 0.12, height: cell * 0.32))
                    f = f.applying(CGAffineTransform(rotationAngle: CGFloat(sin(Double(k) * 8 + Double(j))) * 0.6)
                        .concatenating(CGAffineTransform(translationX: q.x, y: q.y - cell * 0.6 + cell * (k - 0.3) * 1.2)))
                    g.fill(f, with: .color(Theme.coin))
                }
            } else if p.contains("leaf") || p.contains("gold") {
                var flake = Path()
                let y = q.y + cell * k * 0.9
                flake.move(to: CGPoint(x: q.x - 3, y: y - 2)); flake.addLine(to: CGPoint(x: q.x + 3, y: y - 3))
                flake.addLine(to: CGPoint(x: q.x + 2, y: y + 3)); flake.addLine(to: CGPoint(x: q.x - 2, y: y + 2)); flake.closeSubpath()
                g.fill(flake.applying(CGAffineTransform(translationX: 0, y: 0)), with: .color(j % 2 == 0 ? Theme.gold : Theme.goldLight))
            } else if p.contains("note") {
                g.fill(Path(ellipseIn: CGRect(x: q.x - 3, y: q.y - cell * k - 2, width: 6, height: 4)), with: .color(col))
                g.fill(Path(CGRect(x: q.x + 2, y: q.y - cell * k - 10, width: 1.2, height: 9)), with: .color(col))
            } else if p.contains("snow") || p.contains("frost") {
                g.fill(star4(CGPoint(x: q.x, y: q.y + cell * k * 0.5), cell * 0.1), with: .color(.white))
            } else if p.contains("star") {
                g.fill(star4(q, cell * 0.12 * (1 - k * 0.5)), with: .color(col))
            } else if p.contains("bubble") {
                g.stroke(Path(ellipseIn: CGRect(x: q.x - 4, y: q.y - cell * k - 4, width: 8, height: 8)), with: .color(col), lineWidth: 1)
            } else if p.contains("lily") || p.contains("fleur") || p.contains("petal") || p.contains("rose") {
                g.fill(Path(ellipseIn: CGRect(x: q.x - 3, y: q.y + cell * k * 0.6 - 5, width: 6, height: 10)), with: .color(col))
            } else {
                // dust, neon, confetti, ink and others: soft dots in the palette
                g.fill(Path(ellipseIn: CGRect(x: q.x - 2.5, y: q.y - 2.5, width: 5, height: 5)), with: .color(col))
            }
        }
    }

    /// Bite + trail of all eaten cells of a skin move; booster moves (vacuum, rainbow) get their own effect.
    static func drawEatFX(_ ctx: GraphicsContext, anim: EatAnimation, t: Double, cell: CGFloat, pixels: [RGB]) {
        if let b = anim.booster {
            drawBoosterFX(ctx, booster: b, anim: anim, t: t, cell: cell)
            return
        }
        guard let skin = anim.skin else { return }
        let colors = colors(skin)
        let life = param(skin, "trail", "life", 0.9)
        for (i, p) in anim.cells.enumerated() {
            let dt = t - anim.eatTime(i)
            guard dt >= 0 else { continue }
            let c = BoardRenderer.center(p, cell: cell)
            let idx = anim.before.index(p)
            let px = idx < pixels.count ? pixels[idx].color : Theme.cream
            if let bite = skin.slots.bite, dt < 0.4 {
                drawBite(ctx, preset: bite, center: c, cell: cell, dt: dt, colors: colors, pixel: px, seed: idx)
            }
            if let trail = skin.slots.trail {
                drawTrail(ctx, preset: trail, center: c, cell: cell, dt: dt, life: life, colors: colors, seed: idx)
            }
        }
    }

    static func drawBoosterFX(_ ctx: GraphicsContext, booster: BoosterID, anim: EatAnimation, t: Double, cell: CGFloat) {
        let rainbow = [Theme.red, Theme.accent, Theme.coin, Theme.green, Theme.blue, Theme.purple]
        guard let first = anim.cells.first else { return }
        if booster == .vacuum {
            // the 3x3 frame inhales: swirl lines toward its centre
            let rs = anim.cells.map(\.r), cs = anim.cells.map(\.c)
            let minR = rs.min() ?? first.r, minC = cs.min() ?? first.c
            let rect = CGRect(x: CGFloat(minC) * cell, y: CGFloat(minR) * cell, width: cell * 3, height: cell * 3)
            let k = min(1, t / max(0.01, anim.eatDone))
            var g = ctx
            g.opacity = 1 - k * 0.5
            g.stroke(Path(roundedRect: rect.insetBy(dx: 2, dy: 2), cornerRadius: cell * 0.2), with: .color(Theme.goldLight), lineWidth: 3)
            for j in 0..<6 {
                var arc = Path()
                let a = t * 9 + Double(j)
                arc.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: cell * (1.3 - 1.1 * CGFloat(k)),
                           startAngle: .radians(a), endAngle: .radians(a + 1), clockwise: false)
                g.stroke(arc, with: .color(Color.white.opacity(0.7)), lineWidth: 2)
            }
        } else {
            for (i, p) in anim.cells.enumerated() {
                let dt = t - anim.eatTime(i)
                guard dt >= 0, dt < 0.4 else { continue }
                var g = ctx
                g.opacity = 1 - dt / 0.4
                g.fill(star4(BoardRenderer.center(p, cell: cell), cell * 0.35), with: .color(rainbow[i % rainbow.count]))
            }
        }
    }
}

// MARK: - Feast (whole board, 1.4 s)

extension SkinFX {
    /// `k` = 0...1 over the feast. Reduce Motion is handled by `SkinFeastOverlay` (flash instead).
    static func drawFeast(_ ctx: GraphicsContext, preset: String, size: CGSize, k: Double, colors: [Color]) {
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        let R = min(size.width, size.height) / 2
        let p = preset.lowercased()
        var g = ctx
        g.opacity = k > 0.8 ? (1 - k) / 0.2 : 1
        func col(_ i: Int) -> Color { color(colors, i) }
        if p.contains("vortex") || p.contains("starry") {
            let spread = 0.6 + 0.5 * k
            for ring in 0..<3 {
                for j in 0..<40 {
                    let u = Double(j) / 40
                    let a = u * 4 * .pi + k * 2 * .pi * 1.4 + Double(ring) * 2.1
                    let r = R * CGFloat(spread) * CGFloat(u) * (1 - CGFloat(ring) * 0.2)
                    g.fill(Path(ellipseIn: CGRect(x: c.x + CGFloat(cos(a)) * r - 2, y: c.y + CGFloat(sin(a)) * r - 2, width: 4, height: 4)),
                           with: .color(col(ring + 2)))
                }
            }
            if k > 0.5 {
                let f = CGFloat((k - 0.5) / 0.5)
                for j in 0..<12 {
                    let corner = CGPoint(x: j % 2 == 0 ? 0 : size.width, y: j % 4 < 2 ? 0 : size.height)
                    let q = CGPoint(x: c.x + (corner.x - c.x) * f, y: c.y + (corner.y - c.y) * f)
                    g.fill(star4(q, 8), with: .color(col(4)))
                }
            }
        } else if p.contains("clock") {
            g.stroke(Path(ellipseIn: CGRect(x: c.x - R * 0.9, y: c.y - R * 0.9, width: R * 1.8, height: R * 1.8)), with: .color(col(0).opacity(0.7)), lineWidth: 6)
            for h in 0..<12 {
                let a = Double(h) / 12 * 2 * .pi
                var tick = Path()
                tick.move(to: CGPoint(x: c.x + CGFloat(cos(a)) * R * 0.78, y: c.y + CGFloat(sin(a)) * R * 0.78))
                tick.addLine(to: CGPoint(x: c.x + CGFloat(cos(a)) * R * 0.88, y: c.y + CGFloat(sin(a)) * R * 0.88))
                g.stroke(tick, with: .color(col(1)), lineWidth: 3)
            }
            for (len, speed) in [(R * 0.5, 2.0), (R * 0.75, 24.0)] {
                let a = -Double.pi / 2 + k * 2 * .pi * speed
                var hand = Path()
                hand.move(to: c)
                hand.addLine(to: CGPoint(x: c.x + CGFloat(cos(a)) * len, y: c.y + CGFloat(sin(a)) * len))
                g.stroke(hand, with: .color(col(5)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
            }
            for j in 0..<60 {
                let a = Double(j) / 60 * 2 * .pi
                let d = R * CGFloat(k) * 1.2 * (0.5 + noise(j, 1))
                g.fill(gear(CGPoint(x: c.x + CGFloat(cos(a)) * d, y: c.y + CGFloat(sin(a)) * d + CGFloat(k * k) * R * 0.4), radius: 6, teeth: 6, angle: k * 8),
                       with: .color(col(j)), style: FillStyle(eoFill: true))
            }
        } else if p.contains("refraction") || p.contains("prism") {
            let beamK = min(1, k / 0.4)
            var beam = Path()
            beam.move(to: .zero)
            beam.addLine(to: CGPoint(x: c.x * CGFloat(beamK), y: c.y * CGFloat(beamK)))
            g.stroke(beam, with: .color(.white), lineWidth: 6)
            if k > 0.4 {
                let rainbow = [Theme.red, Theme.accent, Theme.coin, Theme.green, Theme.blue, Theme.blueDark, Theme.purple]
                let f = CGFloat((k - 0.4) / 0.6)
                for (i, col) in rainbow.enumerated() {
                    var band = Path()
                    band.move(to: c)
                    let a = 0.1 + Double(i) * 0.12
                    band.addLine(to: CGPoint(x: c.x + CGFloat(cos(a)) * R * 2 * f, y: c.y + CGFloat(sin(a)) * R * 2 * f))
                    g.stroke(band, with: .color(col.opacity(0.8)), lineWidth: 8)
                }
                for j in 0..<80 {
                    let q = CGPoint(x: noise(j, 7) * size.width, y: noise(j, 8) * size.height)
                    if noise(j, 9) < CGFloat(k) { g.fill(star4(q, 4), with: .color(.white)) }
                }
            }
        } else if p.contains("rebirth") || p.contains("phoenix") {
            let around = min(1, k / 0.45)
            g.stroke(Path(CGRect(origin: .zero, size: size).insetBy(dx: 4, dy: 4)).trimmedPath(from: 0, to: around),
                     with: .color(col(1)), lineWidth: 10)
            if k > 0.45 {
                let f = CGFloat((k - 0.45) / 0.55)
                for side in [-1.0, 1.0] {
                    for j in 0..<12 {
                        let a = -Double.pi / 2 + side * (0.3 + Double(j) * 0.1) * Double(f) * 1.4
                        var feather = Path(ellipseIn: CGRect(x: 0, y: -6, width: R * 0.6, height: 12))
                        feather = feather.applying(CGAffineTransform(rotationAngle: CGFloat(a)).concatenating(CGAffineTransform(translationX: c.x, y: c.y)))
                        g.fill(feather, with: .color(col(j % 3)))
                    }
                }
                for j in 0..<100 {
                    let a = Double(j) / 100 * 2 * .pi
                    let d = R * f * (0.6 + noise(j, 3))
                    g.fill(star4(CGPoint(x: c.x + CGFloat(cos(a)) * d, y: c.y + CGFloat(sin(a)) * d), 3), with: .color(Theme.coin))
                }
            }
        } else if p.contains("surprise") || p.contains("egg") {
            let rise = min(1, k / 0.4)
            let egg = CGRect(x: c.x - R * 0.35, y: c.y - R * 0.5 + R * 0.6 * CGFloat(1 - rise), width: R * 0.7, height: R * 0.95)
            let open = k > 0.5 ? CGFloat(min(1, (k - 0.5) / 0.2)) : 0
            var top = ctx
            top.opacity = g.opacity
            top.translateBy(x: 0, y: -open * R * 0.3)
            top.fill(Path(ellipseIn: CGRect(x: egg.minX, y: egg.minY, width: egg.width, height: egg.height * 0.5)), with: .color(col(0)))
            g.fill(Path(ellipseIn: CGRect(x: egg.minX, y: egg.midY - egg.height * 0.1, width: egg.width, height: egg.height * 0.6)), with: .color(col(0)))
            g.stroke(Path(ellipseIn: egg), with: .color(col(2)), lineWidth: 2)
            if k > 0.65 {
                BugPainter.draw(g, in: CGRect(x: c.x - R * 0.15, y: egg.midY - R * 0.35, width: R * 0.3, height: R * 0.3), species: .scarab,
                                art: CardArt(shell: "#E3B341", shell2: "#8C5A1E", pattern: "none", eyes: "big", accessory: "none", glow: true))
                for j in 0..<100 {
                    let a = Double(j) / 100 * 2 * .pi
                    let d = R * CGFloat((k - 0.65) / 0.35) * (0.5 + noise(j, 4) * 0.8)
                    g.fill(diamond(CGPoint(x: c.x + CGFloat(cos(a)) * d, y: c.y + CGFloat(sin(a)) * d), 4),
                           with: .color([Theme.red, Theme.green, Theme.blue, Color.white][j % 4]))
                }
            }
        } else if p.contains("coronation") || p.contains("crown") {
            let drop = min(1, k / 0.45)
            SkinPainter.drawCrown(g, at: CGPoint(x: c.x, y: -R * 0.3 + (c.y + R * 0.3) * CGFloat(drop)), width: R * 0.7, color: Theme.gold, tiara: false)
            if k > 0.45 {
                let f = CGFloat((k - 0.45) / 0.55)
                for j in 0..<100 {
                    let a = Double(j) / 100 * 2 * .pi
                    let d = R * f * (0.5 + noise(j, 5))
                    g.fill(Path(ellipseIn: CGRect(x: c.x + CGFloat(cos(a)) * d - 3, y: c.y + CGFloat(sin(a)) * d - 5, width: 6, height: 10)),
                           with: .color(j % 2 == 0 ? Theme.goldLight : Theme.cream))
                }
            }
        } else if p.contains("rose") || p.contains("window") {
            let r = R * 0.9 * CGFloat(min(1, k / 0.4))
            for j in 0..<12 {
                var petal = Path()
                petal.move(to: c)
                petal.addArc(center: c, radius: r, startAngle: .degrees(Double(j) * 30), endAngle: .degrees(Double(j + 1) * 30), clockwise: false)
                petal.closeSubpath()
                g.fill(petal, with: .color(col(j).opacity(0.7)))
                g.stroke(petal, with: .color(Theme.ink), lineWidth: 2)
            }
        } else {
            // generic fireworks / petal vortex / neon wave / gold rain in the palette
            for j in 0..<120 {
                let a = Double(j) / 120 * 2 * .pi + k
                let d = R * CGFloat(k) * (0.4 + noise(j, 6) * 0.9)
                let q = CGPoint(x: c.x + CGFloat(cos(a)) * d, y: c.y + CGFloat(sin(a)) * d + CGFloat(k * k) * R * 0.3)
                g.fill(star4(q, 4), with: .color(col(j)))
            }
        }
    }
}

/// Full-board feast of a skin (1.4 s). Reduce Motion: a half-bright flash of the skin's colour.
struct SkinFeastOverlay: View {
    let preset: String
    let colors: [Color]
    let start: Date
    static let duration: Double = 1.4
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // 30 fps is plenty for the feast; paused once it is over (GameView also drops the overlay then).
        let finished = Date().timeIntervalSince(start) >= SkinFeastOverlay.duration
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: finished)) { tl in
            let k = tl.date.timeIntervalSince(start) / SkinFeastOverlay.duration
            if k >= 0 && k < 1 {
                if reduceMotion {
                    SkinFX.color(colors, 0).opacity(0.25 * (1 - k))
                } else {
                    Canvas { ctx, size in
                        SkinFX.drawFeast(ctx, preset: preset, size: size, k: k, colors: colors)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Idle and live views

extension SkinFX {
    /// Idle extras around a bug (squad bar, pedestals, showcase): stargaze, tick, wing shimmer, smolder, polish.
    static func drawIdle(_ ctx: GraphicsContext, preset: String, rect: CGRect, t: Double, colors: [Color]) {
        let s = min(rect.width, rect.height)
        let p = preset.lowercased()
        if p.contains("stargaze") {
            let ph = t.truncatingRemainder(dividingBy: 6)
            if ph < 0.4 {
                let k = CGFloat(ph / 0.4)
                var streak = Path()
                let a = CGPoint(x: rect.minX + s * 0.9 * k, y: rect.minY + s * 0.1 + s * 0.2 * k)
                streak.move(to: a)
                streak.addLine(to: CGPoint(x: a.x - s * 0.3, y: a.y - s * 0.07))
                ctx.stroke(streak, with: .linearGradient(Gradient(colors: [Color.white, .clear]), startPoint: a,
                                                         endPoint: CGPoint(x: a.x - s * 0.3, y: a.y - s * 0.07)), lineWidth: 2)
            }
        } else if p.contains("smolder") {
            for j in 0..<4 {
                let ph = (t * 0.6 + Double(j) * 0.25).truncatingRemainder(dividingBy: 1)
                var cc = ctx
                cc.opacity = 0.5 * (1 - ph)
                cc.fill(Path(ellipseIn: CGRect(x: rect.midX + CGFloat(sin(ph * 6)) * 4 - 3, y: rect.midY - s * 0.2 - CGFloat(ph) * s * 0.4, width: 6, height: 6)),
                        with: .color(Theme.inkSoft))
            }
        } else if p.contains("polish") || p.contains("shimmer") {
            let ph = t.truncatingRemainder(dividingBy: p.contains("polish") ? 5 : 3)
            if ph < 0.6 {
                let x = rect.minX + s * CGFloat(ph / 0.6)
                var cc = ctx
                cc.clip(to: Path(ellipseIn: rect.insetBy(dx: s * 0.25, dy: s * 0.2)))
                cc.fill(Path(CGRect(x: x - 4, y: rect.minY, width: 8, height: s)), with: .color(Color.white.opacity(0.45)))
            }
        } else if p.contains("dance") {
            // handled by the caller's rotation
        }
    }
}

/// A live skin bug (showcase, pedestals, reveal): look animation + idle preset. 20 fps; static with Reduce Motion.
struct SkinBugView: View {
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.decorFPSScale) private var decorFPSScale
    let skin: SkinDef?
    let species: Species
    var idle = true
    /// A skin without its own painted art is drawn as the species sprite tinted to the skin's shell
    /// (showcase / shop tiles, where a vector bug looks off next to the painted ones).
    var spriteFallback = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    /// Paused off screen / hidden tab / background (audit 13.2: showcase grids kept many of these ticking).
    @State private var onScreen = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / (20 * decorFPSScale), paused: reduceMotion || !onScreen || scenePhase != .active || decorPaused)) { tl in
            Canvas { ctx, size in
                let t = reduceMotion ? 0 : tl.date.timeIntervalSinceReferenceDate
                let rect = CGRect(origin: .zero, size: size).insetBy(dx: size.width * 0.06, dy: size.height * 0.06)
                let art = skin?.art ?? species.defaultArt
                let blinkPh = t.truncatingRemainder(dividingBy: 3.7)
                let blink: CGFloat = blinkPh < 0.12 ? CGFloat(sin(blinkPh / 0.12 * .pi)) : 0
                var c = ctx
                if idle, SkinFX.has(skin?.slots.idle, "dance") {
                    c.translateBy(x: size.width / 2, y: size.height / 2)
                    c.rotate(by: .radians(sin(t * 4) * 0.12))
                    c.translateBy(x: -size.width / 2, y: -size.height / 2)
                }
                if let sid = BugSprites.id(species: species, skin: skin) {
                    // painted art: blink frame + gentle breathing
                    let breathe = reduceMotion ? 1 : 1 + 0.015 * CGFloat(sin(t * 2.4))
                    BugSprites.draw(c, id: sid, pose: blink > 0.5 ? "idle_1" : "master", in: rect,
                                    stretch: CGSize(width: 1, height: breathe),
                                    hue: skin == nil ? BugSprites.hueShift(species: species, art: art) : .zero)
                } else if spriteFallback, skin != nil, BugSprites.has(species.rawValue) {
                    let breathe = reduceMotion ? 1 : 1 + 0.015 * CGFloat(sin(t * 2.4))
                    BugSprites.draw(c, id: species.rawValue, pose: blink > 0.5 ? "idle_1" : "master", in: rect,
                                    stretch: CGSize(width: 1, height: breathe),
                                    hue: BugSprites.hueShift(species: species, art: art))
                } else {
                    SkinPainter.draw(c, in: rect, species: species, art: art, skin: skin, blink: blink,
                                     antennaSwing: CGFloat(sin(t * 2 * .pi * 0.6)) * 0.1, t: t)
                }
                if idle, let preset = skin?.slots.idle {
                    SkinFX.drawIdle(ctx, preset: preset, rect: rect, t: t, colors: SkinFX.colors(skin))
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        .accessibilityLabel(Text(skin.map { $0.name } ?? species.displayName))
    }
}

/// 5x5 live preview of a skin (hero card, "Take into squad" preview, 2 s loop): the bug runs in with its
/// `run`, bites 3 cells with its `bite`, leaves its `trail`; `feast` closes the loop for legendaries.
struct SkinPreviewField: View {
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.decorFPSScale) private var decorFPSScale
    let skin: SkinDef
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false
    private static let loop: Double = 2.6

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / (30 * decorFPSScale), paused: reduceMotion || !onScreen || scenePhase != .active || decorPaused)) { tl in
            Canvas { ctx, size in
                let t = reduceMotion ? 1.2 : tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: SkinPreviewField.loop)
                draw(ctx, size: size, t: t)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 3))
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        .accessibilityHidden(true)
    }

    private func draw(_ ctx: GraphicsContext, size: CGSize, t: Double) {
        let n = 5
        let cell = size.width / CGFloat(n)
        let colors = SkinFX.colors(skin)
        let eaten = [Pos(2, 1), Pos(2, 2), Pos(2, 3)]
        let times = [0.5, 0.62, 0.74]
        for r in 0..<n {
            for c in 0..<n {
                let rect = CGRect(x: CGFloat(c) * cell, y: CGFloat(r) * cell, width: cell, height: cell)
                let base = SkinFX.color(colors, r * n + c).opacity(0.35)
                ctx.fill(Path(rect), with: .color(Theme.cream))
                ctx.fill(Path(rect), with: .color(base))
                let k = eaten.firstIndex(of: Pos(r, c))
                if k == nil || t < times[k!] {
                    ctx.fill(Path(roundedRect: rect.insetBy(dx: 1.5, dy: 1.5), cornerRadius: cell * 0.18),
                             with: .color(Theme.grimeColors[(r + c) % 3]))
                }
            }
        }
        for (k, p) in eaten.enumerated() {
            let dt = t - times[k]
            guard dt >= 0 else { continue }
            let c = BoardRenderer.center(p, cell: cell)
            if let b = skin.slots.bite, dt < 0.4 {
                SkinFX.drawBite(ctx, preset: b, center: c, cell: cell, dt: dt, colors: colors, pixel: SkinFX.color(colors, k), seed: k)
            }
            if let tr = skin.slots.trail {
                SkinFX.drawTrail(ctx, preset: tr, center: c, cell: cell, dt: dt, life: 0.9, colors: colors, seed: k)
            }
        }
        // the bug: run in (0...0.5), bite along the row (0.5...0.86), leave (0.86...1.2)
        let style = RunStyle(skin.slots.run)
        let start = CGPoint(x: -cell, y: size.height + cell)
        let first = BoardRenderer.center(eaten[0], cell: cell)
        let last = BoardRenderer.center(eaten[2], cell: cell)
        var pos: CGPoint
        if t < 0.5 {
            var u = CGFloat(t / 0.5)
            if style.jerky { u = (floor(u * 6) + CGFloat(Juice.easeOut(Double(u * 6 - floor(u * 6))))) / 6 }
            if style.arc {
                let ctrl = CGPoint(x: start.x, y: first.y - cell * 2)
                pos = CGPoint(x: (1 - u) * (1 - u) * start.x + 2 * (1 - u) * u * ctrl.x + u * u * first.x,
                              y: (1 - u) * (1 - u) * start.y + 2 * (1 - u) * u * ctrl.y + u * u * first.y)
            } else {
                pos = CGPoint(x: start.x + (first.x - start.x) * u, y: start.y + (first.y - start.y) * u)
            }
            if style.hop { pos.y -= abs(sin(u * .pi * 3)) * cell * 0.4 }
        } else if t < 0.86 {
            let u = CGFloat((t - 0.5) / 0.36)
            pos = CGPoint(x: first.x + (last.x - first.x) * u, y: first.y)
        } else {
            let u = CGFloat(min(1, (t - 0.86) / 0.34))
            pos = CGPoint(x: last.x + cell * 2 * u, y: last.y)
        }
        if style.teleport && t < 0.45 { return }
        let s = cell * 1.3
        var c = ctx
        c.translateBy(x: pos.x, y: pos.y)
        c.rotate(by: .radians(t < 0.5 ? (style.spin ? t * 20 : 0.6) : .pi / 2))
        let species = Species(rawValue: skin.species) ?? .ant
        SkinPainter.draw(c, in: CGRect(x: -s / 2, y: -s / 2, width: s, height: s), species: species, art: skin.art, skin: skin,
                         legPhase: style.glide ? 0 : t * 26, jaw: t > 0.5 && t < 0.86 ? 0.6 : 0.2, t: t)
    }
}
