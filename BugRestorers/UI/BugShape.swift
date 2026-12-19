//
//  BugShape.swift
//  UI
//
//  Cute vector bugs drawn with Paths, one model per Species, parametrized by CardArt
//  (shell colors, pattern, eyes, accessory, glow). Big glossy eyes with a highlight,
//  6 legs with a walking phase. `BugPainter` draws into any GraphicsContext (the board
//  canvas uses it directly), `BugShape` wraps it in a Canvas view.
//  The bug faces up (head at the top of the rect).
//

import SwiftUI

enum BugPainter {

    private struct Geo {
        let cx: CGFloat
        let cy: CGFloat
        let s: CGFloat
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: cx + x * s, y: cy + y * s) }
        func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: cx + (x - w / 2) * s, y: cy + (y - h / 2) * s, width: w * s, height: h * s)
        }
        func circle(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> Path {
            Path(ellipseIn: r(x, y, radius * 2, radius * 2))
        }
    }

    /// Draws a bug facing up inside `rect`.
    /// - Parameters:
    ///   - legPhase: radians; advance it over time to make the legs walk.
    ///   - golden: species level 5 golden look.
    ///   - opacity: overall opacity (sleepers under grime, fading).
    ///   - jaw: mandibles in front of the head, 0 closed ... 1 wide open; negative = not drawn (game feel 1.6).
    ///   - blink: eyelids, 0 open ... 1 closed (idle blink, game feel 7).
    ///   - antennaSwing: radians each antenna is swung outward (idle wiggle, game feel 7).
    static func draw(_ context: GraphicsContext, in rect: CGRect, species: Species, art: CardArt,
                     legPhase: Double = 0, golden: Bool = false, opacity: Double = 1,
                     jaw: CGFloat = -1, blink: CGFloat = 0, antennaSwing: CGFloat = 0) {
        var ctx = context
        if opacity < 1 { ctx.opacity = opacity }
        let g = Geo(cx: rect.midX, cy: rect.midY, s: min(rect.width, rect.height))
        let shell = golden ? Theme.goldLight : Color(hex: art.shell)
        let shell2 = golden ? Theme.goldDark : Color(hex: art.shell2)
        let ink = Theme.ink

        // Glow
        if art.glow || golden {
            let glowColor = golden ? Theme.goldLight : Color(hex: art.shell)
            ctx.fill(Path(ellipseIn: g.r(0, 0.04, 1.05, 1.05)),
                     with: .radialGradient(Gradient(colors: [glowColor.opacity(0.65), glowColor.opacity(0)]),
                                           center: g.p(0, 0.04), startRadius: 0, endRadius: g.s * 0.52))
        }

        // Soft shadow
        ctx.fill(Path(ellipseIn: g.r(0, 0.42, 0.5, 0.08)), with: .color(Color.black.opacity(0.18)))

        // Layout per species
        let head: (x: CGFloat, y: CGFloat, r: CGFloat)
        let legRows: [CGFloat]
        let hipX: CGFloat
        let legLen: CGFloat
        switch species {
        case .ant:
            head = (0, -0.27, 0.13); legRows = [-0.12, -0.05, 0.02]; hipX = 0.07; legLen = 0.17
        case .longhorn:
            head = (0, -0.25, 0.11); legRows = [-0.08, 0.06, 0.2]; hipX = 0.12; legLen = 0.15
        case .bee:
            head = (0, -0.2, 0.13); legRows = [0.0, 0.1, 0.2]; hipX = 0.13; legLen = 0.12
        case .caterpillar:
            head = (0, -0.29, 0.14); legRows = [-0.12, 0.03, 0.18]; hipX = 0.09; legLen = 0.07
        case .scarab:
            head = (0, -0.27, 0.1); legRows = [-0.1, 0.06, 0.22]; hipX = 0.2; legLen = 0.14
        case .ladybug:
            head = (0, -0.22, 0.12); legRows = [-0.06, 0.06, 0.18]; hipX = 0.2; legLen = 0.1
        }

        // Legs (under the body)
        drawLegs(ctx, g, rows: legRows, hipX: hipX, length: legLen, phase: legPhase, color: ink)

        // Antennae (under the head)
        drawAntennae(ctx, g, species: species, head: head, color: ink, swing: antennaSwing)

        // Mandibles (under the head, so only the pincers show in front of it)
        if jaw >= 0 { drawJaws(ctx, g, head: head, opening: min(1, jaw), color: ink) }

        // Body
        let shellPath: Path
        switch species {
        case .ant:
            let abdomen = Path(ellipseIn: g.r(0, 0.19, 0.34, 0.42))
            let thorax = Path(ellipseIn: g.r(0, -0.07, 0.2, 0.2))
            fillShell(ctx, g, thorax, shell, shell2)
            fillShell(ctx, g, abdomen, shell, shell2)
            shellPath = abdomen
        case .longhorn:
            let body = Path(roundedRect: g.r(0, 0.08, 0.32, 0.56), cornerRadius: g.s * 0.16)
            let thorax = Path(ellipseIn: g.r(0, -0.15, 0.22, 0.14))
            fillShell(ctx, g, thorax, shell2, shell2)
            fillShell(ctx, g, body, shell, shell2)
            shellPath = body
        case .bee:
            let body = Path(ellipseIn: g.r(0, 0.12, 0.38, 0.46))
            fillShell(ctx, g, body, shell, shell)
            var striped = ctx
            striped.clip(to: body)
            for k in 0..<3 {
                let y = 0.03 + CGFloat(k) * 0.12
                striped.fill(Path(g.r(0, y, 0.5, 0.055)), with: .color(Color(hex: art.shell2)))
            }
            // stinger
            var sting = Path()
            sting.move(to: g.p(-0.035, 0.34))
            sting.addLine(to: g.p(0, 0.42))
            sting.addLine(to: g.p(0.035, 0.34))
            sting.closeSubpath()
            ctx.fill(sting, with: .color(ink))
            shellPath = body
        case .caterpillar:
            var segments = Path()
            let wiggle = CGFloat(sin(legPhase)) * 0.025
            for k in 0..<4 {
                let y = 0.33 - CGFloat(k) * 0.145
                let x = (k % 2 == 0 ? wiggle : -wiggle)
                let seg = g.circle(x, y, 0.115)
                fillShell(ctx, g, seg, shell, shell2)
                segments.addPath(seg)
            }
            shellPath = segments
        case .scarab:
            let body = Path(ellipseIn: g.r(0, 0.11, 0.52, 0.5))
            let thorax = Path(roundedRect: g.r(0, -0.15, 0.38, 0.16), cornerRadius: g.s * 0.07)
            fillShell(ctx, g, body, shell, shell2)
            fillShell(ctx, g, thorax, shell2, shell)
            shellPath = body
        case .ladybug:
            let dome = g.circle(0, 0.07, 0.28)
            fillShell(ctx, g, dome, shell, shell2)
            shellPath = dome
        }

        // Pattern on the shell
        drawPattern(ctx, g, shellPath: shellPath, species: species, kind: art.patternKind,
                    color: species == .ladybug ? ink : Color(hex: art.shell2))

        // Shell split line (beetles)
        if species == .scarab || species == .ladybug || species == .longhorn {
            var line = Path()
            let top: CGFloat = species == .ladybug ? -0.2 : (species == .scarab ? -0.13 : -0.19)
            let bottom: CGFloat = species == .ladybug ? 0.35 : 0.36
            line.move(to: g.p(0, top))
            line.addLine(to: g.p(0, bottom))
            ctx.stroke(line, with: .color(ink.opacity(0.75)), lineWidth: g.s * 0.018)
        }

        // Gloss highlight
        var gloss = ctx
        gloss.clip(to: shellPath)
        gloss.fill(Path(ellipseIn: g.r(-0.09, -0.02, 0.16, 0.28)),
                   with: .color(Color.white.opacity(golden ? 0.5 : 0.32)))

        // Bee wings (translucent, on top)
        if species == .bee {
            let left = Path(ellipseIn: g.r(-0.17, -0.03, 0.22, 0.32))
            let right = Path(ellipseIn: g.r(0.17, -0.03, 0.22, 0.32))
            for w in [left, right] {
                ctx.fill(w, with: .color(Theme.cream.opacity(0.55)))
                ctx.stroke(w, with: .color(Color.white.opacity(0.8)), lineWidth: g.s * 0.012)
            }
        }

        // Head
        let headPath = g.circle(head.x, head.y, head.r)
        let headColor: Color = species == .ladybug ? ink : (species == .bee ? ink : shell2)
        ctx.fill(headPath, with: .linearGradient(Gradient(colors: [headColor.opacity(0.85), headColor]),
                                                  startPoint: g.p(head.x, head.y - head.r),
                                                  endPoint: g.p(head.x, head.y + head.r)))

        // Eyes
        drawEyes(ctx, g, head: head, kind: art.eyesKind, blink: blink, lidColor: headColor)

        // Accessory
        var accessory = art.accessoryKind
        if species == .scarab && accessory == .none { accessory = .horn }
        drawAccessory(ctx, g, head: head, kind: accessory)

        // Golden sparkle
        if golden {
            for (x, y) in [(-0.3, -0.3), (0.32, 0.0), (-0.25, 0.3)] {
                drawSparkle(ctx, g, at: g.p(CGFloat(x), CGFloat(y)), size: g.s * 0.06, color: Theme.goldLight)
            }
        }
    }

    // MARK: Parts

    private static func fillShell(_ ctx: GraphicsContext, _ g: Geo, _ path: Path, _ c1: Color, _ c2: Color) {
        let b = path.boundingRect
        ctx.fill(path, with: .linearGradient(Gradient(colors: [c1, c1, c2]),
                                             startPoint: CGPoint(x: b.minX, y: b.minY),
                                             endPoint: CGPoint(x: b.maxX, y: b.maxY)))
        ctx.stroke(path, with: .color(c2.opacity(0.9)), lineWidth: g.s * 0.016)
    }

    private static func rotate(_ p: CGPoint, around o: CGPoint, by a: CGFloat) -> CGPoint {
        let dx = p.x - o.x, dy = p.y - o.y
        return CGPoint(x: o.x + dx * cos(a) - dy * sin(a), y: o.y + dx * sin(a) + dy * cos(a))
    }

    private static func drawLegs(_ ctx: GraphicsContext, _ g: Geo, rows: [CGFloat], hipX: CGFloat,
                                 length: CGFloat, phase: Double, color: Color) {
        for (i, y) in rows.enumerated() {
            for side in [-1.0, 1.0] {
                let sd = CGFloat(side)
                // Tripod gait: legs 0 and 2 of one side move with leg 1 of the other side.
                let offset = Double(i) * .pi + (side > 0 ? .pi : 0)
                let swing = CGFloat(sin(phase + offset)) * 0.35
                let hip = g.p(sd * hipX, y)
                let knee0 = g.p(sd * (hipX + length * 0.75), y - 0.03 + CGFloat(i - 1) * 0.02)
                let foot0 = g.p(sd * (hipX + length), y + 0.06 + CGFloat(i - 1) * 0.04)
                let knee = rotate(knee0, around: hip, by: sd * swing)
                let foot = rotate(foot0, around: hip, by: sd * swing)
                var leg = Path()
                leg.move(to: hip)
                leg.addLine(to: knee)
                leg.addLine(to: foot)
                ctx.stroke(leg, with: .color(color),
                           style: StrokeStyle(lineWidth: g.s * 0.028, lineCap: .round, lineJoin: .round))
            }
        }
    }

    /// Two curved pincers in front of the head; `opening` 0 = tips touch, 1 = spread wide.
    private static func drawJaws(_ ctx: GraphicsContext, _ g: Geo, head: (x: CGFloat, y: CGFloat, r: CGFloat),
                                 opening: CGFloat, color: Color) {
        for side in [-1.0, 1.0] {
            let sd = CGFloat(side)
            let base = g.p(head.x + sd * head.r * 0.45, head.y - head.r * 0.7)
            let spread = 0.02 + 0.09 * opening
            let tip = g.p(head.x + sd * spread, head.y - head.r - 0.1 - 0.02 * opening)
            var m = Path()
            m.move(to: base)
            m.addQuadCurve(to: tip, control: g.p(head.x + sd * (head.r * 0.55 + 0.06 * opening), head.y - head.r - 0.08))
            ctx.stroke(m, with: .color(color), style: StrokeStyle(lineWidth: g.s * 0.04, lineCap: .round))
        }
    }

    private static func drawAntennae(_ ctx: GraphicsContext, _ g: Geo, species: Species,
                                     head: (x: CGFloat, y: CGFloat, r: CGFloat), color: Color, swing: CGFloat = 0) {
        for side in [-1.0, 1.0] {
            let sd = CGFloat(side)
            var a = Path()
            let base = g.p(head.x + sd * head.r * 0.4, head.y - head.r * 0.6)
            var ctx = ctx
            if swing != 0 {
                ctx.translateBy(x: base.x, y: base.y)
                ctx.rotate(by: .radians(Double(sd * swing)))
                ctx.translateBy(x: -base.x, y: -base.y)
            }
            a.move(to: base)
            let tip: CGPoint
            switch species {
            case .longhorn:
                // Long segmented antennae sweeping back
                tip = g.p(sd * 0.44, -0.02)
                a.addQuadCurve(to: tip, control: g.p(sd * 0.34, -0.62))
                ctx.stroke(a, with: .color(color),
                           style: StrokeStyle(lineWidth: g.s * 0.026, lineCap: .round, dash: [g.s * 0.05, g.s * 0.018]))
                continue
            case .ant:
                tip = g.p(sd * 0.2, -0.47)
                a.addLine(to: g.p(sd * 0.07, -0.44))
                a.addLine(to: tip)
            case .bee:
                tip = g.p(sd * 0.14, -0.42)
                a.addQuadCurve(to: tip, control: g.p(sd * 0.02, -0.42))
            case .caterpillar:
                tip = g.p(sd * 0.1, -0.47)
                a.addLine(to: tip)
            case .scarab:
                tip = g.p(sd * 0.12, -0.4)
                a.addLine(to: tip)
            case .ladybug:
                tip = g.p(sd * 0.12, -0.42)
                a.addQuadCurve(to: tip, control: g.p(sd * 0.03, -0.4))
            }
            ctx.stroke(a, with: .color(color), style: StrokeStyle(lineWidth: g.s * 0.022, lineCap: .round))
            ctx.fill(Path(ellipseIn: CGRect(x: tip.x - g.s * 0.025, y: tip.y - g.s * 0.025,
                                            width: g.s * 0.05, height: g.s * 0.05)), with: .color(color))
        }
    }

    private static func drawPattern(_ ctx: GraphicsContext, _ g: Geo, shellPath: Path, species: Species,
                                    kind: CardPattern, color: Color) {
        var c = ctx
        c.clip(to: shellPath)
        let b = shellPath.boundingRect
        let shading = GraphicsContext.Shading.color(color.opacity(0.85))
        var effective = kind
        if species == .ladybug && kind == .none { effective = .spots }
        if species == .bee && kind == .stripes { effective = .none }  // bee already has stripes
        switch effective {
        case .none:
            break
        case .spots:
            let pts: [(CGFloat, CGFloat, CGFloat)] = [(0.25, 0.3, 0.16), (0.72, 0.28, 0.14), (0.3, 0.7, 0.13),
                                                      (0.7, 0.68, 0.15), (0.5, 0.88, 0.1)]
            for (x, y, r) in pts {
                let d = r * b.width
                c.fill(Path(ellipseIn: CGRect(x: b.minX + x * b.width - d / 2, y: b.minY + y * b.height - d / 2,
                                              width: d, height: d)), with: shading)
            }
        case .dots:
            let step = b.width / 4
            var y = b.minY + step / 2
            var row = 0
            while y < b.maxY {
                var x = b.minX + step / 2 + (row % 2 == 0 ? 0 : step / 2)
                while x < b.maxX {
                    let d = step * 0.32
                    c.fill(Path(ellipseIn: CGRect(x: x - d / 2, y: y - d / 2, width: d, height: d)), with: shading)
                    x += step
                }
                y += step
                row += 1
            }
        case .stripes:
            let step = b.height / 5
            var y = b.minY + step * 0.6
            while y < b.maxY {
                c.fill(Path(CGRect(x: b.minX, y: y, width: b.width, height: step * 0.35)), with: shading)
                y += step
            }
        case .zigzag:
            for k in 0..<2 {
                var z = Path()
                let y0 = b.minY + b.height * (0.35 + 0.3 * CGFloat(k))
                z.move(to: CGPoint(x: b.minX, y: y0))
                let n = 6
                for i in 1...n {
                    let x = b.minX + b.width * CGFloat(i) / CGFloat(n)
                    z.addLine(to: CGPoint(x: x, y: y0 + (i % 2 == 0 ? 0 : -b.height * 0.08)))
                }
                c.stroke(z, with: shading, style: StrokeStyle(lineWidth: g.s * 0.025, lineCap: .round, lineJoin: .round))
            }
        case .stars:
            let pts: [(CGFloat, CGFloat)] = [(0.28, 0.28), (0.7, 0.35), (0.35, 0.68), (0.68, 0.75), (0.5, 0.5)]
            for (x, y) in pts {
                drawSparkle(c, g, at: CGPoint(x: b.minX + x * b.width, y: b.minY + y * b.height),
                            size: b.width * 0.11, color: color)
            }
        }
    }

    private static func drawEyes(_ ctx: GraphicsContext, _ g: Geo, head: (x: CGFloat, y: CGFloat, r: CGFloat),
                                 kind: CardEyes, blink: CGFloat = 0, lidColor: Color = Theme.inkSoft) {
        let er: CGFloat = kind == .big ? head.r * 0.58 : head.r * 0.47
        for side in [-1.0, 1.0] {
            let sd = CGFloat(side)
            let ex = head.x + sd * head.r * 0.5
            let ey = head.y - head.r * 0.12
            let white = Path(ellipseIn: g.r(ex, ey, er * 2, er * 2.2))
            ctx.fill(white, with: .color(Color.white))
            ctx.stroke(white, with: .color(Theme.ink.opacity(0.6)), lineWidth: g.s * 0.01)
            if kind == .sleepy {
                // Half-closed lid
                var lid = ctx
                lid.clip(to: white)
                lid.fill(Path(g.r(ex, ey - er * 0.55, er * 2.2, er * 1.3)), with: .color(Theme.inkSoft))
                var lash = Path()
                lash.move(to: g.p(ex - er, ey + er * 0.1))
                lash.addQuadCurve(to: g.p(ex + er, ey + er * 0.1), control: g.p(ex, ey + er * 0.45))
                ctx.stroke(lash, with: .color(Theme.ink), lineWidth: g.s * 0.014)
                ctx.fill(g.circle(ex, ey + er * 0.45, er * 0.38), with: .color(Theme.ink))
            } else {
                let pr = er * 0.58
                ctx.fill(g.circle(ex + sd * er * 0.08, ey + er * 0.12, pr), with: .color(Theme.ink))
                ctx.fill(g.circle(ex + sd * er * 0.08 - pr * 0.35, ey + er * 0.12 - pr * 0.4, pr * 0.38),
                         with: .color(Color.white))
                ctx.fill(g.circle(ex + sd * er * 0.08 + pr * 0.35, ey + er * 0.12 + pr * 0.35, pr * 0.15),
                         with: .color(Color.white.opacity(0.8)))
            }
            if blink > 0.01 {
                // Eyelid closing from the top (idle blink)
                var lid = ctx
                lid.clip(to: white)
                let h = er * 2.3 * min(1, blink)
                lid.fill(Path(CGRect(x: g.p(ex - er * 1.2, 0).x, y: g.p(0, ey - er * 1.15).y,
                                     width: er * 2.4 * g.s, height: h * g.s)), with: .color(lidColor))
                if blink > 0.8 {
                    var lash = Path()
                    lash.move(to: g.p(ex - er, ey + er * 0.1))
                    lash.addQuadCurve(to: g.p(ex + er, ey + er * 0.1), control: g.p(ex, ey + er * 0.4))
                    ctx.stroke(lash, with: .color(Theme.ink), lineWidth: g.s * 0.014)
                }
            }
        }
    }

    private static func drawAccessory(_ ctx: GraphicsContext, _ g: Geo, head: (x: CGFloat, y: CGFloat, r: CGFloat),
                                      kind: CardAccessory) {
        let top = head.y - head.r
        switch kind {
        case .none:
            break
        case .crown:
            var c = Path()
            let w = head.r * 1.5
            c.move(to: g.p(head.x - w / 2, top + 0.02))
            c.addLine(to: g.p(head.x - w / 2, top - 0.08))
            c.addLine(to: g.p(head.x - w / 4, top - 0.03))
            c.addLine(to: g.p(head.x, top - 0.11))
            c.addLine(to: g.p(head.x + w / 4, top - 0.03))
            c.addLine(to: g.p(head.x + w / 2, top - 0.08))
            c.addLine(to: g.p(head.x + w / 2, top + 0.02))
            c.closeSubpath()
            ctx.fill(c, with: .linearGradient(Gradient(colors: [Theme.goldLight, Theme.gold, Theme.goldDark]),
                                              startPoint: g.p(0, top - 0.11), endPoint: g.p(0, top + 0.02)))
            ctx.stroke(c, with: .color(Theme.goldDark), lineWidth: g.s * 0.01)
            ctx.fill(g.circle(head.x, top - 0.035, 0.018), with: .color(Theme.red))
        case .hat:
            ctx.fill(Path(roundedRect: g.r(head.x, top + 0.005, head.r * 2.0, 0.035), cornerRadius: g.s * 0.015),
                     with: .color(Theme.ink))
            ctx.fill(Path(roundedRect: g.r(head.x, top - 0.06, head.r * 1.2, 0.12), cornerRadius: g.s * 0.02),
                     with: .color(Theme.ink))
            ctx.fill(Path(g.r(head.x, top - 0.02, head.r * 1.2, 0.025)), with: .color(Theme.red))
        case .bow:
            let bx = head.x + head.r * 0.75, by = top + 0.01
            var l = Path()
            l.move(to: g.p(bx, by))
            l.addLine(to: g.p(bx - 0.08, by - 0.05))
            l.addLine(to: g.p(bx - 0.08, by + 0.05))
            l.closeSubpath()
            var r = Path()
            r.move(to: g.p(bx, by))
            r.addLine(to: g.p(bx + 0.08, by - 0.05))
            r.addLine(to: g.p(bx + 0.08, by + 0.05))
            r.closeSubpath()
            ctx.fill(l, with: .color(Theme.heart))
            ctx.fill(r, with: .color(Theme.heart))
            ctx.fill(g.circle(bx, by, 0.022), with: .color(Theme.red))
        case .glasses:
            let er = head.r * 0.55
            for side in [-1.0, 1.0] {
                let ex = head.x + CGFloat(side) * head.r * 0.5
                ctx.stroke(g.circle(ex, head.y - head.r * 0.12, er), with: .color(Theme.ink), lineWidth: g.s * 0.018)
            }
            var bridge = Path()
            bridge.move(to: g.p(head.x - head.r * 0.1, head.y - head.r * 0.2))
            bridge.addLine(to: g.p(head.x + head.r * 0.1, head.y - head.r * 0.2))
            ctx.stroke(bridge, with: .color(Theme.ink), lineWidth: g.s * 0.018)
        case .flower:
            let fx = head.x + head.r * 0.8, fy = top
            for k in 0..<5 {
                let a = CGFloat(k) / 5 * 2 * .pi
                ctx.fill(g.circle(fx + cos(a) * 0.035, fy + sin(a) * 0.035, 0.028), with: .color(Theme.cream))
            }
            ctx.fill(g.circle(fx, fy, 0.022), with: .color(Theme.coin))
        case .horn:
            var h = Path()
            h.move(to: g.p(head.x - 0.035, head.y - head.r * 0.5))
            h.addQuadCurve(to: g.p(head.x + 0.02, top - 0.12), control: g.p(head.x - 0.04, top - 0.06))
            h.addQuadCurve(to: g.p(head.x + 0.035, head.y - head.r * 0.5), control: g.p(head.x + 0.03, top - 0.02))
            h.closeSubpath()
            ctx.fill(h, with: .linearGradient(Gradient(colors: [Theme.creamDark, Theme.inkSoft]),
                                              startPoint: g.p(0, top - 0.12), endPoint: g.p(0, head.y)))
            ctx.stroke(h, with: .color(Theme.ink.opacity(0.7)), lineWidth: g.s * 0.01)
        }
    }

    static func drawSparkleShape(center c: CGPoint, size s: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: c.y - s))
        p.addQuadCurve(to: CGPoint(x: c.x + s, y: c.y), control: CGPoint(x: c.x + s * 0.15, y: c.y - s * 0.15))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + s), control: CGPoint(x: c.x + s * 0.15, y: c.y + s * 0.15))
        p.addQuadCurve(to: CGPoint(x: c.x - s, y: c.y), control: CGPoint(x: c.x - s * 0.15, y: c.y + s * 0.15))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - s), control: CGPoint(x: c.x - s * 0.15, y: c.y - s * 0.15))
        p.closeSubpath()
        return p
    }

    private static func drawSparkle(_ ctx: GraphicsContext, _ g: Geo, at c: CGPoint, size s: CGFloat, color: Color) {
        ctx.fill(drawSparkleShape(center: c, size: s), with: .color(color))
    }
}

/// A bug as a SwiftUI view (squad bar, cards, splash). Static unless `legPhase` changes.
struct BugShape: View {
    let species: Species
    var art: CardArt? = nil
    var golden: Bool = false
    var legPhase: Double = 0
    var blink: CGFloat = 0
    var antennaSwing: CGFloat = 0

    var body: some View {
        let look = art ?? species.defaultArt
        Canvas { ctx, size in
            let rect = CGRect(origin: .zero, size: size)
            if BugSprites.has(species.rawValue),
               BugSprites.draw(ctx, id: species.rawValue, pose: "master", in: rect,   // no blink frame swap (jerked)
                               hue: BugSprites.hueShift(species: species, art: look), golden: golden, glow: look.glow) {
                return
            }
            BugPainter.draw(ctx, in: rect, species: species, art: look,
                            legPhase: legPhase, golden: golden, blink: blink, antennaSwing: antennaSwing)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel(Text(species.displayName))
    }
}

/// Bug wearing the player's equipped look for its species (observes the album).
struct SquadBugView: View {
    let species: Species
    @ObservedObject private var album = Album.shared

    init(species: Species) { self.species = species }

    var body: some View {
        BugShape(species: species, art: species.currentArt, golden: species.isGolden)
    }
}
