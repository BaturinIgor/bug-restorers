//
//  MuseumScene.swift
//  UI
//
//  Drawing of one museum room (doc 09 1.2, doc 10 2.5 B / Ж): the stage (wall, floor, ceiling light),
//  procedural decor chosen per repair task (templates from `Resources/museum.json`, drawn by keyword:
//  floor / wall / light / bench / sign / desk / plant / rope / statue / fountain / window / ...), the
//  paintings in frames of their tier (wood / silver / gold with a glint every 6 s, or a legendary frame),
//  silhouettes "Levels 41-44" for paintings not restored yet, plastic film and scaffolding on rooms not
//  repaired yet, and the visitors: procedural bugs with hats walking a state machine at 30 fps (walk,
//  stand 2-4 s at a painting, a heart at gold frames, sit on a bench if there is one, a running kid
//  every 30 s, "!" after a finished task). Reduce Motion: everything static.
//

import SwiftUI

// MARK: - Decor painter

/// Draws one decor option (template + params) into the stage. Unknown templates draw a framed plaque,
/// so new content in museum.json never breaks the room.
enum DecorPainter {
    enum Kind { case floor, wall, light, seating, sign, desk, plant, rope, statue, fountain, window, ribbon, column, rug, plaque }

    static func kind(_ template: String) -> Kind {
        let t = template.lowercased()
        func has(_ keys: String...) -> Bool { keys.contains { t.contains($0) } }
        if has("rug", "carpet", "runner") { return .rug }
        if has("floor", "parquet", "tile", "marble_floor", "mosaic") { return .floor }
        if has("wall", "paint", "plaster", "wallpaper", "panel", "fresco", "ceiling") { return .wall }
        if has("chandelier", "lamp", "light", "spot", "sconce", "lantern") { return .light }
        if has("bench", "sofa", "seat", "banquette", "chair") { return .seating }
        if has("sign", "poster", "afisha", "pointer", "board") { return .sign }
        if has("desk", "cash", "ticket", "wardrobe", "cloak", "counter") { return .desk }
        if has("plant", "palm", "flower", "tree", "garden") { return .plant }
        if has("rope", "barrier", "stanchion") { return .rope }
        if has("statue", "bust", "sculpt") { return .statue }
        if has("fountain", "water") { return .fountain }
        if has("window", "glass", "stained") { return .window }
        if has("ribbon") { return .ribbon }
        if has("column", "pillar", "arch") { return .column }
        return .plaque
    }

    /// Painted decor item icon (UIArt decor_<kind>, prompts 33x) for a task template; nil = vector fallback.
    /// Lamps / sconces / lanterns get their own decor_lamp (chandeliers and spots stay decor_light).
    static func artName(template: String) -> String? {
        let t = template.lowercased()
        if ["lamp", "sconce", "lantern"].contains(where: { t.contains($0) }), UIKitArt.has("decor_lamp") { return "decor_lamp" }
        let name: String
        switch kind(template) {
        case .floor: name = "decor_floor"
        case .wall: name = "decor_wall"
        case .light: name = "decor_light"
        case .seating: name = "decor_seating"
        case .sign: name = "decor_sign"
        case .desk: name = "decor_desk"
        case .plant: name = "decor_plant"
        case .rope: name = "decor_rope"
        case .statue: name = "decor_statue"
        case .fountain: name = "decor_fountain"
        case .window: name = "decor_window"
        case .ribbon: name = "decor_ribbon"
        case .column: name = "decor_column"
        case .rug: name = "decor_rug"
        case .plaque: name = "decor_plaque"
        }
        return UIKitArt.has(name) ? name : nil
    }

    /// Painted icon for the decor choice popup, passed explicitly so the global SF map (leaf -> seed,
    /// drop -> water) does not hijack plant / fountain; nil = PaintedGlyph's usual lookup.
    static func iconArt(_ kind: Kind) -> String? {
        switch kind {
        case .floor: return "decor_icon_floor"
        case .rug: return "decor_icon_rug"
        case .plant: return "decor_plant"
        case .fountain: return "decor_fountain"
        case .wall: return "decor_wall"
        case .column: return "decor_column"
        default: return nil
        }
    }

    /// SF Symbol for a decor kind: the item icon in the decor choice popup.
    static func symbol(_ kind: Kind) -> String {
        switch kind {
        case .floor: return "square.grid.3x3.fill"
        case .wall: return "paintbrush.fill"
        case .light: return "lightbulb.fill"
        case .seating: return "sofa.fill"
        case .sign: return "signpost.right.fill"
        case .desk: return "table.furniture.fill"
        case .plant: return "leaf.fill"
        case .rope: return "line.3.horizontal"
        case .statue: return "person.bust.fill"
        case .fountain: return "drop.fill"
        case .window: return "window.casement"
        case .ribbon: return "scissors"
        case .column: return "building.columns.fill"
        case .rug: return "rectangle.fill"
        case .plaque: return "rectangle.and.pencil.and.ellipsis"
        }
    }

    static func color(_ params: [String: String], _ key: String, _ fallback: Color) -> Color {
        guard let hex = params[key], hex.hasPrefix("#") else { return fallback }
        return Color(hex: hex)
    }

    /// `slot` spreads several items of one kind across the room; `t` animates premium materials.
    static func draw(_ ctx: GraphicsContext, size: CGSize, template: String, params: [String: String],
                     slot: Int, t: Double, premium: Bool) {
        let w = size.width, h = size.height
        let floorY = h * 0.72
        let c1 = color(params, "color", Theme.goldDark)
        let c2 = color(params, "color2", Theme.creamDark)
        let glow = premium ? 0.5 + 0.5 * sin(t * 2) : 0
        switch kind(template) {
        case .floor:
            let rect = CGRect(x: 0, y: floorY, width: w, height: h - floorY)
            ctx.fill(Path(rect), with: .linearGradient(Gradient(colors: [c1, c1.opacity(0.75)]),
                                                       startPoint: CGPoint(x: 0, y: floorY), endPoint: CGPoint(x: 0, y: h)))
            let planks = 10
            for i in 0...planks {
                var p = Path()
                let x = w * CGFloat(i) / CGFloat(planks)
                p.move(to: CGPoint(x: x, y: floorY))
                p.addLine(to: CGPoint(x: w / 2 + (x - w / 2) * 1.6, y: h))
                ctx.stroke(p, with: .color(c2.opacity(0.35)), lineWidth: 1)
            }
            if premium {
                ctx.fill(Path(rect), with: .color(Theme.goldLight.opacity(0.12 * glow)))
            }
        case .wall:
            let rect = CGRect(x: 0, y: 0, width: w, height: floorY)
            ctx.fill(Path(rect), with: .linearGradient(Gradient(colors: [c1.opacity(0.95), c1.opacity(0.7)]),
                                                       startPoint: .zero, endPoint: CGPoint(x: 0, y: floorY)))
            // wainscot
            let wain = CGRect(x: 0, y: floorY - h * 0.1, width: w, height: h * 0.1)
            ctx.fill(Path(wain), with: .color(c2.opacity(0.5)))
            ctx.stroke(Path(CGRect(x: 0, y: floorY - h * 0.1, width: w, height: 0.5)), with: .color(Theme.goldDark), lineWidth: 2)
        case .light:
            let cx = w * (0.3 + 0.4 * CGFloat(slot % 2))
            var cord = Path()
            cord.move(to: CGPoint(x: cx, y: 0))
            cord.addLine(to: CGPoint(x: cx, y: h * 0.08))
            ctx.stroke(cord, with: .color(Theme.ink), lineWidth: 2)
            let body = CGRect(x: cx - 26, y: h * 0.08, width: 52, height: 16)
            ctx.fill(Path(roundedRect: body, cornerRadius: 8), with: .color(c1))
            for k in 0..<5 {
                let x = cx - 22 + CGFloat(k) * 11
                let drop = CGRect(x: x - 3, y: h * 0.08 + 16, width: 6, height: 10)
                let tw = 0.6 + 0.4 * sin(t * 3 + Double(k))
                ctx.fill(Path(ellipseIn: drop), with: .color(c2.opacity(premium ? tw : 0.85)))
            }
            // light cone
            var cone = Path()
            cone.move(to: CGPoint(x: cx - 20, y: h * 0.1 + 16))
            cone.addLine(to: CGPoint(x: cx + 20, y: h * 0.1 + 16))
            cone.addLine(to: CGPoint(x: cx + 90, y: floorY))
            cone.addLine(to: CGPoint(x: cx - 90, y: floorY))
            cone.closeSubpath()
            ctx.fill(cone, with: .linearGradient(Gradient(colors: [Theme.goldLight.opacity(0.22 + 0.1 * glow), .clear]),
                                                 startPoint: CGPoint(x: cx, y: h * 0.1), endPoint: CGPoint(x: cx, y: floorY)))
        case .seating:
            let cx = w * (0.25 + 0.5 * CGFloat(slot % 2))
            let seat = CGRect(x: cx - 34, y: floorY + h * 0.06, width: 68, height: 10)
            ctx.fill(Path(roundedRect: seat, cornerRadius: 4), with: .color(c1))
            ctx.fill(Path(roundedRect: seat.offsetBy(dx: 0, dy: -12).insetBy(dx: 2, dy: 1), cornerRadius: 4), with: .color(c2))
            for dx in [-28.0, 24.0] {
                ctx.fill(Path(CGRect(x: cx + dx, y: seat.maxY, width: 4, height: 10)), with: .color(Theme.ink))
            }
        case .sign:
            let cx = w * (0.12 + 0.76 * CGFloat(slot % 2))
            let board = CGRect(x: cx - 18, y: floorY - h * 0.3, width: 36, height: 50)
            ctx.fill(Path(roundedRect: board, cornerRadius: 3), with: .color(c2))
            ctx.stroke(Path(roundedRect: board, cornerRadius: 3), with: .color(c1), lineWidth: 2.5)
            for k in 0..<3 {
                ctx.fill(Path(CGRect(x: board.minX + 6, y: board.minY + 10 + CGFloat(k) * 11, width: 24, height: 4)),
                         with: .color(c1.opacity(0.6)))
            }
        case .desk:
            let desk = CGRect(x: w * 0.06, y: floorY - 4, width: w * 0.22, height: h * 0.09)
            ctx.fill(Path(roundedRect: desk, cornerRadius: 4), with: .color(c1))
            ctx.fill(Path(CGRect(x: desk.minX, y: desk.minY, width: desk.width, height: 5)), with: .color(c2))
        case .plant:
            let cx = w * (0.05 + 0.9 * CGFloat(slot % 2))
            let pot = CGRect(x: cx - 10, y: floorY - 4, width: 20, height: 18)
            ctx.fill(Path(roundedRect: pot, cornerRadius: 3), with: .color(c2))
            for k in 0..<5 {
                let a = -Double.pi / 2 + (Double(k) - 2) * 0.45 + (premium ? 0.05 * sin(t + Double(k)) : 0)
                var leaf = Path()
                leaf.move(to: CGPoint(x: cx, y: floorY - 2))
                leaf.addQuadCurve(to: CGPoint(x: cx + CGFloat(cos(a)) * 34, y: floorY - 2 + CGFloat(sin(a)) * 34),
                                  control: CGPoint(x: cx + CGFloat(cos(a + 0.4)) * 20, y: floorY - 2 + CGFloat(sin(a + 0.4)) * 20))
                ctx.stroke(leaf, with: .color(c1), style: StrokeStyle(lineWidth: 6, lineCap: .round))
            }
        case .rope:
            for k in 0..<3 {
                let x = w * (0.2 + 0.3 * CGFloat(k))
                ctx.fill(Path(CGRect(x: x - 2, y: floorY - 6, width: 4, height: 26)), with: .color(Theme.goldDark))
                ctx.fill(Path(ellipseIn: CGRect(x: x - 4, y: floorY - 10, width: 8, height: 8)), with: .color(Theme.goldLight))
                if k < 2 {
                    var rope = Path()
                    rope.move(to: CGPoint(x: x, y: floorY - 4))
                    rope.addQuadCurve(to: CGPoint(x: x + w * 0.3, y: floorY - 4), control: CGPoint(x: x + w * 0.15, y: floorY + 8))
                    ctx.stroke(rope, with: .color(c1), lineWidth: 3)
                }
            }
        case .statue, .column:
            let cx = w * (0.08 + 0.84 * CGFloat((slot + 1) % 2))
            let base = CGRect(x: cx - 14, y: floorY - 18, width: 28, height: 22)
            ctx.fill(Path(base), with: .color(c2))
            if kind(template) == .column {
                ctx.fill(Path(CGRect(x: cx - 8, y: h * 0.06, width: 16, height: floorY - 18 - h * 0.06)), with: .color(c2.opacity(0.9)))
            } else {
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 11, y: floorY - 62, width: 22, height: 30)), with: .color(c1))
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 7, y: floorY - 76, width: 14, height: 14)), with: .color(c1))
            }
        case .fountain:
            let cx = w * 0.5
            let bowl = CGRect(x: cx - 40, y: floorY + h * 0.04, width: 80, height: 18)
            ctx.fill(Path(ellipseIn: bowl), with: .color(c2))
            for k in 0..<5 {
                let ph = (t * 1.4 + Double(k) * 0.2).truncatingRemainder(dividingBy: 1)
                let y = bowl.minY - CGFloat(sin(ph * .pi)) * 30
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 3 + CGFloat(k - 2) * 6, y: y, width: 5, height: 5)),
                         with: .color(Theme.blue.opacity(0.8)))
            }
        case .window:
            let r = CGRect(x: w * 0.4, y: h * 0.05, width: w * 0.2, height: h * 0.22)
            ctx.fill(Path(roundedRect: r, cornerRadius: r.width / 2), with: .linearGradient(
                Gradient(colors: [c1, c2, Theme.blue.opacity(0.7)]), startPoint: CGPoint(x: r.minX, y: r.minY),
                endPoint: CGPoint(x: r.maxX, y: r.maxY)))
            ctx.stroke(Path(roundedRect: r, cornerRadius: r.width / 2), with: .color(Theme.ink), lineWidth: 3)
        case .ribbon:
            var rb = Path()
            rb.move(to: CGPoint(x: 0, y: floorY - h * 0.2))
            rb.addQuadCurve(to: CGPoint(x: w, y: floorY - h * 0.2), control: CGPoint(x: w / 2, y: floorY - h * 0.12))
            ctx.stroke(rb, with: .color(Theme.red), lineWidth: 5)
        case .rug:
            var rug = Path()
            rug.move(to: CGPoint(x: w * 0.38, y: floorY + 4))
            rug.addLine(to: CGPoint(x: w * 0.62, y: floorY + 4))
            rug.addLine(to: CGPoint(x: w * 0.72, y: h))
            rug.addLine(to: CGPoint(x: w * 0.28, y: h))
            rug.closeSubpath()
            ctx.fill(rug, with: .color(c1))
            ctx.stroke(rug, with: .color(c2), lineWidth: 2)
        case .plaque:
            let r = CGRect(x: w * (0.35 + 0.3 * CGFloat(slot % 2)) - 20, y: floorY - h * 0.14, width: 40, height: 14)
            ctx.fill(Path(roundedRect: r, cornerRadius: 3), with: .color(c1))
        }
    }
}

// MARK: - Visitors

/// Pure, time-driven visitor state machine (no per-frame storage). One "cycle" per visitor: walk to a stop,
/// stand 2-4 s (heart at gold frames), walk to the next; bench sitters sit for a while.
struct VisitorModel {
    let index: Int
    let stops: [CGFloat]      // x positions (0...1) of paintings / bench
    let goldStops: Set<Int>
    let benchStop: Int?

    struct Pose { var x: CGFloat; var facingLeft: Bool; var walking: Bool; var heart: Bool; var sitting: Bool }

    private func noise(_ k: Int) -> Double { Double(BoardRenderer.noise(index, k, 17)) }

    func pose(at t: Double) -> Pose {
        guard !stops.isEmpty else { return Pose(x: 0.5, facingLeft: false, walking: false, heart: false, sitting: false) }
        let leg = 6.0 + 3 * noise(1)                      // seconds per walk + stand
        let k = Int(floor((t + noise(2) * 40) / leg))
        let u = (t + noise(2) * 40).truncatingRemainder(dividingBy: leg) / leg
        let from = stops[abs(k * 7 + index) % stops.count]
        let toIndex = abs((k + 1) * 7 + index) % stops.count
        let to = stops[toIndex]
        let walkShare = 0.45
        if u < walkShare {
            let e = CGFloat(Juice.easeInOut(u / walkShare))
            return Pose(x: from + (to - from) * e, facingLeft: to < from, walking: true, heart: false, sitting: false)
        }
        let standing = (u - walkShare) / (1 - walkShare)
        return Pose(x: to, facingLeft: index % 2 == 0, walking: false,
                    heart: goldStops.contains(toIndex) && standing > 0.2 && standing < 0.8,
                    sitting: benchStop == toIndex)
    }

    static func art(_ i: Int) -> (CardArt, Species) {
        let palette = ["#B5523B", "#3F6FA8", "#7DB356", "#9A6CC2", "#2E9C8A", "#E8842C", "#5B9BD5", "#C8402E"]
        let species: [Species] = [.ant, .longhorn, .bee, .caterpillar, .scarab]
        let hats = ["hat", "bow", "glasses", "flower", "hat", "crown"]
        let shell = palette[i % palette.count]
        let art = CardArt(shell: shell, shell2: "#3A2A22", pattern: i % 3 == 0 ? "dots" : "none", eyes: "round",
                          accessory: hats[i % hats.count], glow: false)
        return (art, species[i % species.count])
    }
}

/// Visitors layer of a room (30 fps, eco tier >= 20 fps; static with Reduce Motion).
struct VisitorsLayer: View {
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.decorFPSScale) private var decorFPSScale
    let count: Int
    let stops: [CGFloat]
    let goldStops: Set<Int>
    let benchStop: Int?
    /// Time of the last finished task: a newcomer with "!" for 3 s.
    var exclaimAt: Date? = nil
    /// Royal set 3/5 bonus: visitors wear crowns.
    var royal = false
    var floorY: CGFloat = 0.78
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    /// Paused off screen (other tab, covered by a full-screen cover) and in the background (audit 13.2).
    @State private var onScreen = false

    var body: some View {
        // 30 fps while on screen (Igor, iPhone 16: 15 fps strolling looked choppy); the eco tier halves it
        // but walking never drops below 20 fps. Positions are pure functions of time, so every frame is exact.
        // Paused off screen / in the background / hot device: only the visible hall animates.
        TimelineView(.animation(minimumInterval: 1.0 / max(20, 30 * decorFPSScale), paused: reduceMotion || !onScreen || scenePhase != .active || decorPaused)) { tl in
            Canvas { ctx, size in
                let t = reduceMotion ? 3.0 : tl.date.timeIntervalSinceReferenceDate
                draw(ctx, size: size, t: t, now: tl.date)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
    }

    private func draw(_ ctx: GraphicsContext, size: CGSize, t: Double, now: Date) {
        let s = min(46, size.width * 0.12)
        for i in 0..<max(0, min(8, count)) {
            let model = VisitorModel(index: i, stops: stops, goldStops: goldStops, benchStop: benchStop)
            let pose = model.pose(at: reduceMotion ? Double(i) * 1.7 : t)
            let x = pose.x * size.width
            let y = size.height * floorY + CGFloat(i % 3) * 6 - (pose.sitting ? 6 : 0)
            // Legs follow the distance walked (a new walk frame every ~12% of the body length), so the feet
            // never skate: slow at the start / end of the eased walk, quick in the middle.
            let stepLen = max(1, s * 0.12)
            drawBug(ctx, i: i, at: CGPoint(x: x, y: y), size: s, pose: pose, t: t, stepPhase: Double(x / stepLen))
            if pose.heart && !reduceMotion {
                drawBubble(ctx, at: CGPoint(x: x + s * 0.3, y: y - s * 0.9), heart: true)
            }
        }
        // Running kid every 30 s.
        if !reduceMotion && count >= 2 {
            let ph = t.truncatingRemainder(dividingBy: 30)
            if ph < 3 {
                let x = size.width * CGFloat(ph / 3) * 1.2 - size.width * 0.1
                drawBug(ctx, i: 99, at: CGPoint(x: x, y: size.height * floorY + 14), size: s * 0.6,
                        pose: VisitorModel.Pose(x: 0, facingLeft: false, walking: true, heart: false, sitting: false), t: t * 2)
            }
        }
        // Newcomer with "!" after a finished task.
        if let at = exclaimAt {
            let dt = now.timeIntervalSince(at)
            if dt >= 0 && dt < 3.5 {
                let k = CGFloat(min(1, dt / 1.2))
                let x = size.width * (1.05 - 0.45 * k)
                let y = size.height * floorY + 8
                drawBug(ctx, i: 50, at: CGPoint(x: x, y: y), size: s, pose: VisitorModel.Pose(x: 0, facingLeft: true,
                        walking: k < 1, heart: false, sitting: false), t: t)
                if k >= 1 { drawBubble(ctx, at: CGPoint(x: x + s * 0.3, y: y - s * 0.95), heart: false) }
            }
        }
    }

    private func drawBug(_ ctx: GraphicsContext, i: Int, at p: CGPoint, size s: CGFloat, pose: VisitorModel.Pose, t: Double,
                         stepPhase: Double? = nil) {
        var (art, species) = VisitorModel.art(i)
        // painted sprite (side view, faces right): walk cycle while walking, idle blink otherwise.
        // Royal visitors (Golden Hall) are painted too, with a small gold crown on top: the old vector
        // top-down bug rotated sideways read as "eyes on its back" (Igor, Dec 11).
        if BugSprites.has(species.rawValue) {
            let frame = pose.walking ? (stepPhase.map { BugSprites.walkPose($0, fps: 1) } ?? BugSprites.walkPose(t + Double(i) * 0.37, fps: 10))
                                     : (pose: BugSprites.idlePose(t, seed: Double(i)), lift: CGFloat(0))
            if BugSprites.draw(ctx, id: species.rawValue, pose: frame.pose,
                               in: CGRect(x: p.x - s / 2, y: p.y - s / 2, width: s, height: s),
                               flip: pose.facingLeft, lift: Juice.reduceMotion ? 0 : frame.lift,
                               hue: BugSprites.hueShift(species: species, art: art)) {
                if royal, let crown = UIKitArt.image("it_icon_crown") {
                    let cw = s * 0.34
                    let cx = p.x + (pose.facingLeft ? -s * 0.18 : s * 0.18)
                    ctx.draw(Image(uiImage: crown),
                             in: CGRect(x: cx - cw / 2, y: p.y - s * 0.52, width: cw, height: cw))
                }
                return
            }
        }
        if royal { art.accessory = "crown" }
        var c = ctx
        c.translateBy(x: p.x, y: p.y)
        // side view feel: the bug faces left / right, bobbing while walking
        c.rotate(by: .degrees(pose.facingLeft ? -90 : 90))
        let bob: CGFloat = pose.walking ? CGFloat(sin(t * 12 + Double(i))) * 1.5 : 0
        BugPainter.draw(c, in: CGRect(x: -s / 2 + bob, y: -s / 2, width: s, height: s), species: species, art: art,
                        legPhase: pose.walking ? (stepPhase.map { $0 * 1.5 } ?? t * 14) : 0)
    }

    private func drawBubble(_ ctx: GraphicsContext, at p: CGPoint, heart: Bool) {
        let r = CGRect(x: p.x - 11, y: p.y - 11, width: 22, height: 22)
        ctx.fill(Path(ellipseIn: r), with: .color(Theme.cream))
        ctx.stroke(Path(ellipseIn: r), with: .color(Theme.goldDark), lineWidth: 1.2)
        if heart {
            var h = Path()
            let c = CGPoint(x: p.x, y: p.y + 1)
            h.move(to: CGPoint(x: c.x, y: c.y + 5))
            h.addCurve(to: CGPoint(x: c.x - 6, y: c.y - 3), control1: CGPoint(x: c.x - 4, y: c.y + 3), control2: CGPoint(x: c.x - 7, y: c.y))
            h.addArc(center: CGPoint(x: c.x - 3, y: c.y - 3), radius: 3, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            h.addArc(center: CGPoint(x: c.x + 3, y: c.y - 3), radius: 3, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            h.addCurve(to: CGPoint(x: c.x, y: c.y + 5), control1: CGPoint(x: c.x + 7, y: c.y), control2: CGPoint(x: c.x + 4, y: c.y + 3))
            ctx.fill(h, with: .color(Theme.heart))
        } else {
            ctx.fill(Path(CGRect(x: p.x - 1.5, y: p.y - 6, width: 3, height: 8)), with: .color(Theme.accentDark))
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - 1.8, y: p.y + 4, width: 3.6, height: 3.6)), with: .color(Theme.accentDark))
        }
    }
}

// MARK: - Frames

/// A painting on the museum wall in the frame of its tier; gold frames glint every 6 s; a legendary frame
/// from the showcase (Fabergé, cherubs, aurora, stained glass, vine) replaces the gold one.
struct MuseumFrame: View {
    let painting: Painting
    let tier: FrameTier
    var legendaryFrame: String? = nil
    var size: CGFloat = 70

    var body: some View {
        if let art = ShowcaseArt.frame(legendaryFrame), let px = UIKitArt.pixelSize(art.name), px.height > 0 {
            // Painted legendary frame (sc_*): the painting is cut to the frame's oval opening.
            let box = size * 1.16
            let aspect = px.width / px.height
            let w = aspect >= 1 ? box : box * aspect
            let h = aspect >= 1 ? box / aspect : box
            let o = art.opening
            ZStack {
                // Whole painting inside the oval (fitted into the ellipse's inscribed box, mat around it),
                // not cut to the oval (owner build 49: collected paintings looked cropped).
                ZStack {
                    Ellipse().fill(Theme.backgroundDeep)
                    PaintingThumb(painting: painting, revealed: Set(0..<4))
                        .aspectRatio(CGFloat(max(1, painting.width)) / CGFloat(max(1, painting.height)), contentMode: .fit)
                        .frame(width: w * o.width * 0.72, height: h * o.height * 0.72)
                }
                .frame(width: w * o.width, height: h * o.height)
                .position(x: w * o.midX, y: h * o.midY)
                KitImage(name: art.name)
            }
            .frame(width: w, height: h)
            .frame(width: box, height: box)
            .shadow(color: .black.opacity(0.45), radius: 4, x: 0, y: 3)
        } else {
            codeFrame
        }
    }

    private var codeFrame: some View {
        PaintingThumb(painting: painting, revealed: Set(0..<4))
            .frame(width: size, height: size)
            .padding(size * 0.08)
            .background(frameFill)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(LegendaryFrameOverlay(frameId: legendaryFrame).allowsHitTesting(false))
            .juiceGlint(tier == .gold, period: 6, opacity: 0.6)
            .shadow(color: .black.opacity(0.45), radius: 4, x: 0, y: 3)
    }

    @ViewBuilder private var frameFill: some View {
        switch tier {
        case .gold: Theme.goldFrameGradient
        case .silver: LinearGradient(colors: [Theme.cream, Theme.textOnDarkSoft, Theme.inkSoft], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .wood, .none: LinearGradient(colors: [Theme.accentDark, Theme.goldDark, Theme.ink], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

/// Painted showcase art (UIArt sc_*, prompts 33x) for legendary frames and pedestals; nil = code-drawn look.
/// Frame openings measured from each PNG's alpha channel (inner transparent oval), slightly enlarged so the
/// painting tucks under the moulding.
enum ShowcaseArt {
    static func frame(_ id: String?) -> (name: String, opening: CGRect)? {
        guard let id else { return nil }
        let pick: (String, CGRect)?
        if id.contains("faberge") { pick = ("sc_faberge", CGRect(x: 0.20, y: 0.17, width: 0.60, height: 0.59)) }
        else if id.contains("cherubs") { pick = ("sc_cherubs", CGRect(x: 0.26, y: 0.18, width: 0.48, height: 0.64)) }
        else if id.contains("aurora") { pick = ("sc_aurora", CGRect(x: 0.14, y: 0.10, width: 0.72, height: 0.80)) }
        else { pick = nil }
        guard let pick, UIKitArt.has(pick.0) else { return nil }
        return pick
    }

    static func pedestal(_ id: String?) -> String? {
        guard let id else { return nil }
        let name: String?
        if id.contains("malachite") { name = "sc_malachite" }
        else if id.contains("throne") { name = "sc_cushion" }
        else if id.contains("crystal") { name = "sc_dome" }
        else { name = nil }
        guard let name, UIKitArt.has(name) else { return nil }
        return name
    }
}

/// Legendary frame looks (doc 10 4.4.7), drawn over the frame border.
struct LegendaryFrameOverlay: View {
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.decorFPSScale) private var decorFPSScale
    let frameId: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false

    var body: some View {
        if let id = frameId {
            TimelineView(.animation(minimumInterval: 1.0 / (15 * decorFPSScale), paused: reduceMotion || !onScreen || scenePhase != .active || decorPaused)) { tl in
                Canvas { ctx, size in
                    let t = reduceMotion ? 0 : tl.date.timeIntervalSinceReferenceDate
                    // cosmetics carry no palette: the painter uses its own colours per frame id
                    let colors: [Color] = []
                    LegendaryFramePainter.draw(ctx, size: size, frameId: id, colors: colors, t: t)
                }
            }
            .onAppear { onScreen = true }
            .onDisappear { onScreen = false }
        }
    }
}

enum LegendaryFramePainter {
    static func draw(_ ctx: GraphicsContext, size: CGSize, frameId: String, colors: [Color], t: Double) {
        let r = CGRect(origin: .zero, size: size)
        let band = min(size.width, size.height) * 0.08
        let inner = r.insetBy(dx: band / 2, dy: band / 2)
        let c0 = colors.first ?? Theme.blue
        let c1 = colors.count > 1 ? colors[1] : Theme.gold
        if frameId.contains("faberge") {
            ctx.stroke(Path(inner), with: .color(c0), lineWidth: band)
            ctx.stroke(Path(r.insetBy(dx: 1, dy: 1)), with: .color(c1), lineWidth: 2)
            ctx.stroke(Path(r.insetBy(dx: band, dy: band)), with: .color(c1), lineWidth: 2)
            // 8 stones flash in a circle once every 6 s
            let lit = Int((t / 0.75).truncatingRemainder(dividingBy: 8))
            for k in 0..<8 {
                let pts = [CGPoint(x: r.minX + band / 2, y: r.minY + band / 2), CGPoint(x: r.midX, y: r.minY + band / 2),
                           CGPoint(x: r.maxX - band / 2, y: r.minY + band / 2), CGPoint(x: r.maxX - band / 2, y: r.midY),
                           CGPoint(x: r.maxX - band / 2, y: r.maxY - band / 2), CGPoint(x: r.midX, y: r.maxY - band / 2),
                           CGPoint(x: r.minX + band / 2, y: r.maxY - band / 2), CGPoint(x: r.minX + band / 2, y: r.midY)]
                let p = pts[k]
                let gem = [Theme.red, Theme.green, Color.white][k % 3]
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)), with: .color(gem))
                if k == lit { ctx.fill(BugPainter.drawSparkleShape(center: p, size: 6), with: .color(.white)) }
            }
        } else if frameId.contains("aurora") {
            let k = (t / 20).truncatingRemainder(dividingBy: 1)
            ctx.stroke(Path(inner), with: .linearGradient(Gradient(colors: [c0, c1, c0]),
                                                          startPoint: CGPoint(x: size.width * CGFloat(k) - size.width, y: 0),
                                                          endPoint: CGPoint(x: size.width * CGFloat(k) + size.width, y: size.height)),
                       lineWidth: band)
        } else if frameId.contains("stained") {
            let cs = colors.isEmpty ? [Theme.red, Theme.blue, Theme.coin, Theme.green] : colors
            let n = 12
            for i in 0..<n {
                let f0 = CGFloat(i) / CGFloat(n), f1 = CGFloat(i + 1) / CGFloat(n)
                var seg = Path()
                seg.move(to: CGPoint(x: inner.minX + inner.width * f0, y: inner.minY))
                seg.addLine(to: CGPoint(x: inner.minX + inner.width * f1, y: inner.minY))
                ctx.stroke(seg, with: .color(cs[i % cs.count]), lineWidth: band)
                var seg2 = Path()
                seg2.move(to: CGPoint(x: inner.minX + inner.width * f0, y: inner.maxY))
                seg2.addLine(to: CGPoint(x: inner.minX + inner.width * f1, y: inner.maxY))
                ctx.stroke(seg2, with: .color(cs[(i + 2) % cs.count]), lineWidth: band)
            }
            ctx.stroke(Path(inner), with: .color(Theme.ink.opacity(0.8)), lineWidth: 1)
        } else if frameId.contains("vine") {
            let grow = min(1, t.truncatingRemainder(dividingBy: 30) / 1.5)
            ctx.stroke(Path(inner).trimmedPath(from: 0, to: grow), with: .color(c1), lineWidth: band * 0.5)
            for k in 0..<10 {
                let a = Double(k) / 10
                guard a <= grow else { continue }
                let p = inner.pointOnPerimeter(a)
                let sway = sin(t * 2 + Double(k)) * 0.3
                var leaf = Path(ellipseIn: CGRect(x: -3, y: -6, width: 6, height: 12))
                leaf = leaf.applying(CGAffineTransform(rotationAngle: sway).concatenating(CGAffineTransform(translationX: p.x, y: p.y)))
                ctx.fill(leaf, with: .color(Theme.green))
            }
        } else {
            // cherubs and others: thick carved gold with corner ornaments
            ctx.stroke(Path(inner), with: .color(c1), lineWidth: band)
            for p in [CGPoint(x: r.minX + band, y: r.minY + band), CGPoint(x: r.maxX - band, y: r.minY + band)] {
                let flap = sin(t * 2 * .pi) * 8 * .pi / 180
                for side in [-1.0, 1.0] {
                    var wing = Path(ellipseIn: CGRect(x: 0, y: -3, width: 8, height: 6))
                    wing = wing.applying(CGAffineTransform(rotationAngle: side * (0.5 + flap)).concatenating(CGAffineTransform(translationX: p.x, y: p.y)))
                    ctx.fill(wing, with: .color(Theme.cream))
                }
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)), with: .color(Theme.goldLight))
            }
        }
    }
}

extension CGRect {
    /// Point at share `a` (0...1) of the perimeter, clockwise from the top-left corner.
    func pointOnPerimeter(_ a: Double) -> CGPoint {
        let p = 2 * (width + height)
        var d = CGFloat(a.truncatingRemainder(dividingBy: 1)) * p
        if d < width { return CGPoint(x: minX + d, y: minY) }
        d -= width
        if d < height { return CGPoint(x: maxX, y: minY + d) }
        d -= height
        if d < width { return CGPoint(x: maxX - d, y: maxY) }
        d -= width
        return CGPoint(x: minX, y: maxY - d)
    }
}

// MARK: - Scaffolding

/// Plastic film and scaffolding over a room that is not being repaired yet.
struct ScaffoldingOverlay: View {
    /// nil = scaffolding only (the intro scene), no "starts at level N" plaque.
    let startsAtLevel: Int?

    var body: some View {
        ZStack {
            Canvas { ctx, size in
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.cream.opacity(0.18)))
                let step: CGFloat = 54
                var x: CGFloat = 8
                while x < size.width {
                    ctx.fill(Path(CGRect(x: x, y: 0, width: 5, height: size.height)), with: .color(Theme.goldDark.opacity(0.8)))
                    x += step
                }
                var y: CGFloat = 30
                while y < size.height {
                    ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 4)), with: .color(Theme.goldDark.opacity(0.7)))
                    var d = Path()
                    d.move(to: CGPoint(x: 0, y: y))
                    d.addLine(to: CGPoint(x: size.width, y: y + 70))
                    ctx.stroke(d, with: .color(Theme.goldDark.opacity(0.35)), lineWidth: 2)
                    y += 70
                }
                // film folds
                for k in 0..<6 {
                    var f = Path()
                    let fx = size.width * CGFloat(k) / 6 + 20
                    f.move(to: CGPoint(x: fx, y: 0))
                    f.addQuadCurve(to: CGPoint(x: fx + 10, y: size.height), control: CGPoint(x: fx + 30, y: size.height / 2))
                    ctx.stroke(f, with: .color(Color.white.opacity(0.18)), lineWidth: 6)
                }
            }
            if let startsAtLevel {
                ScaffoldingPlaque(startsAtLevel: startsAtLevel)
            }
        }
        .allowsHitTesting(false)
    }
}

/// "Repairs start at level N" plaque: drawn on its own above the hall's frame slots.
struct ScaffoldingPlaque: View {
    let startsAtLevel: Int

    var body: some View {
        VStack(spacing: 6) {
            if UIKitArt.has("ui_scaffold_quarter") {
                // Painted restoration scaffold with a drape (prompt 411) instead of the SF hammer.
                KitImage(name: "ui_scaffold_quarter")
                    .frame(width: 48, height: 48)
                    .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
            } else {
                PaintedGlyph(systemName: "hammer.fill")
                    .font(.system(size: 28, weight: .bold))
            }
            Text(LF("museum.room_starts", startsAtLevel))
                .font(Theme.font(16, .heavy))
                .foregroundColor(Theme.textOnDark)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: 260)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.5)))
        .allowsHitTesting(false)
    }
}
