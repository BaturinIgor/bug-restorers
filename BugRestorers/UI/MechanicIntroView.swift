//
//  MechanicIntroView.swift
//  UI
//
//  "The curator shows how it works" (docs/09 §15): before the first level of a new mechanic the curator explains
//  it in one line while a looping mini-board demo plays it out (tap ring -> bug runs the ray -> cells clean ->
//  the special effect), then "Try it!". Shown once per mechanic (`PlayerState.fun.storySeen` "mech_<id>").
//  The in-level `tut.<id>` bubble stays as a reminder.
//  Cost: one Canvas at 30 fps only while the scene is on screen; static frame under Reduce Motion.
//

import SwiftUI

// MARK: - Demo script

struct DemoCell: Equatable {
    /// Grime colour index (0 ochre, 1 slate, 2 moss); nil = clean.
    var color: Int?
    /// "double", "sleeper", "crumb", "frame", "varnish", "lock", "key", "resin", "arrow_down", "bridge",
    /// "tunnel", "mold", "hard" (hardened mold).
    var special: String? = nil
    var layers: Int = 1
}

struct DemoBite {
    var tap: Int
    /// Cells the bug visits in order (eaten unless `blocked`).
    var path: [Int]
    var species: Species = .ant
    /// Cell changes after the bite (index -> new cell).
    var after: [Int: DemoCell] = [:]
    /// Floating label over the tapped cell ("+1", "+5").
    var label: String? = nil
    /// The tap does nothing (lock): the cell shakes.
    var refused = false
}

struct MechanicDemo {
    var w: Int
    var h: Int
    var cells: [DemoCell]
    var bites: [DemoBite]

    static func make(_ id: String) -> MechanicDemo? {
        let A = DemoCell(color: 0), B = DemoCell(color: 1), C = DemoCell(color: 2)
        switch id {
        case "double":
            var d = A; d.special = "double"; d.layers = 2
            return MechanicDemo(w: 4, h: 3, cells: [B, B, B, B, A, A, d, A, C, C, C, C],
                                bites: [DemoBite(tap: 4, path: [4, 5, 6, 7], after: [6: A]),
                                        DemoBite(tap: 6, path: [6])])
        case "sleeper":
            var s = A; s.special = "sleeper"
            return MechanicDemo(w: 4, h: 3, cells: [B, B, B, B, A, A, s, A, C, C, C, C],
                                bites: [DemoBite(tap: 4, path: [4, 5, 6, 7], label: "+1")])
        case "crumb":
            var c = A; c.special = "crumb"
            return MechanicDemo(w: 4, h: 3, cells: [B, B, B, B, A, c, A, c, C, C, C, C],
                                bites: [DemoBite(tap: 4, path: [4, 5, 6, 7], label: "+10")])
        case "frame":
            let f = DemoCell(color: nil, special: "frame")
            return MechanicDemo(w: 5, h: 3, cells: [B, B, B, B, B, A, A, f, A, A, C, C, C, C, C],
                                bites: [DemoBite(tap: 5, path: [5, 6]), DemoBite(tap: 9, path: [9, 8])])
        case "varnish":
            var v = A; v.special = "varnish"
            return MechanicDemo(w: 4, h: 3, cells: [B, B, B, B, A, A, v, A, C, C, C, C],
                                bites: [DemoBite(tap: 4, path: [4, 5]),
                                        DemoBite(tap: 7, path: [7, 6], species: .caterpillar)])
        case "lock":
            var l = B; l.special = "lock"
            var k = B; k.special = "key"
            return MechanicDemo(w: 4, h: 3, cells: [A, A, A, A, l, C, C, k, A, A, A, A],
                                bites: [DemoBite(tap: 4, path: [], refused: true),
                                        DemoBite(tap: 7, path: [7], after: [4: B]),
                                        DemoBite(tap: 4, path: [4])])
        case "resin":
            var r = A; r.special = "resin"
            return MechanicDemo(w: 5, h: 3, cells: [B, B, B, B, B, A, A, r, A, A, C, C, C, C, C],
                                bites: [DemoBite(tap: 5, path: [5, 6, 7]),
                                        DemoBite(tap: 9, path: [9, 8])])
        case "arrow":
            var a = A; a.special = "arrow_down"
            return MechanicDemo(w: 4, h: 3, cells: [A, A, a, B, C, C, A, C, B, B, A, B],
                                bites: [DemoBite(tap: 0, path: [0, 1, 2, 6, 10])])
        case "mold":
            var m = A; m.special = "mold"
            var hard = A; hard.special = "hard"; hard.layers = 2
            return MechanicDemo(w: 4, h: 3, cells: [B, B, B, B, m, m, m, C, m, C, C, C],
                                bites: [DemoBite(tap: 4, path: [4, 5, 6], after: [8: hard]),
                                        DemoBite(tap: 8, path: [8])])
        case "bridge":
            var b = DemoCell(color: 0); b.special = "bridge"
            return MechanicDemo(w: 5, h: 3, cells: [C, C, C, C, C, A, A, b, B, B, C, C, C, C, C],
                                bites: [DemoBite(tap: 5, path: [5, 6, 7], after: [:]),
                                        DemoBite(tap: 9, path: [9, 8])])
        case "tunnel":
            let t = DemoCell(color: nil, special: "tunnel")
            return MechanicDemo(w: 5, h: 3, cells: [A, t, B, B, B, C, C, C, C, C, B, B, t, A, A],
                                bites: [DemoBite(tap: 0, path: [0, 1, 12, 13, 14])])
        default:
            return nil
        }
    }

    static let biteTime = 1.5
    var loop: Double { Double(bites.count) * MechanicDemo.biteTime + 1.0 }

    /// Board at time t of the loop (bites before t applied), plus the running bite and its local time.
    func state(at t: Double) -> (cells: [DemoCell], bite: Int?, local: Double) {
        var c = cells
        for (i, b) in bites.enumerated() {
            let t0 = Double(i) * MechanicDemo.biteTime
            if t < t0 { return (c, nil, 0) }
            let local = t - t0
            if local < MechanicDemo.biteTime {
                // cells cleaned so far in this bite
                for (j, p) in b.path.enumerated() where local >= MechanicDemo.reach(j) && !b.refused {
                    if c[p].special == "frame" || c[p].special == "tunnel" { continue }
                    if c[p].layers > 1 && c[p].special == "double" { continue }
                    c[p] = DemoCell(color: nil)
                }
                if local >= MechanicDemo.reach(b.path.count) { for (k, v) in b.after { c[k] = v } }
                return (c, i, local)
            }
            for p in b.path where !b.refused {
                if c[p].special == "frame" || c[p].special == "tunnel" { continue }
                if c[p].layers > 1 && c[p].special == "double" { continue }
                c[p] = DemoCell(color: nil)
            }
            for (k, v) in b.after { c[k] = v }
        }
        return (c, nil, 0)
    }

    /// Local time when the bug reaches the j-th cell of the path.
    static func reach(_ j: Int) -> Double { 0.35 + 0.17 * Double(j) }
}

// MARK: - View

struct MechanicIntroView: View {
    let mechanic: String
    let onDone: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.scenePhase) private var scenePhase
    @State private var appear = false
    private let demo: MechanicDemo?
    @State private var start = Date()
    @State private var finished = false
    /// Round 14 (heat): the demo plays `demoLoops` times and then rests on its last frame.
    @State private var demoRested = false
    static let demoLoops = 3

    init(mechanic: String, onDone: @escaping () -> Void) {
        self.mechanic = mechanic
        self.onDone = onDone
        self.demo = MechanicDemo.make(mechanic)
    }

    var body: some View {
        SceneStage(onSkip: finish) {
            VStack(spacing: 16) {
                Text(L("mech.title"))
                    .font(Theme.heading(26))
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .multilineTextAlignment(.center)
                    .foregroundColor(Theme.goldLight)
                    .shadow(color: .black, radius: 2)
                HStack(alignment: .bottom, spacing: 8) {
                    if let img = BugSprites.image("curator", pose: "point") {
                        img.resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                            .frame(width: 110, height: 110)
                    }
                    Text(L("tut.\(mechanic)"))
                        .font(Theme.font(16, .bold))
                        .foregroundColor(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.cream))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.goldDark, lineWidth: 2))
                }
                if let demo {
                    // Round 14 (heat): the 30 fps demo looped for as long as the overlay was up, also in the
                    // background. It now plays three times and rests on its last frame; it is a still picture
                    // on a hot device / with "Fewer effects" (`decorPaused`) and stops while the app is inactive.
                    let still = reduceMotion || decorPaused || demoRested
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still || scenePhase != .active)) { tl in
                        Canvas { ctx, size in
                            let t = still ? demo.loop - 0.5
                                : max(0, tl.date.timeIntervalSince(start)).truncatingRemainder(dividingBy: demo.loop)
                            MechanicDemoPainter.draw(ctx, size: size, demo: demo, t: t)
                        }
                    }
                    .task(id: scenePhase == .active && !reduceMotion && !decorPaused) {
                        guard scenePhase == .active, !reduceMotion, !decorPaused, !demoRested else { return }
                        start = Date()
                        let ns = UInt64(Double(Self.demoLoops) * demo.loop * 1_000_000_000)
                        do { try await Task.sleep(nanoseconds: ns) } catch { return }
                        demoRested = true
                    }
                    .frame(width: 300, height: 300 * CGFloat(demo.h) / CGFloat(demo.w))
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.creamDark))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 4))
                }
                PrimaryButton(L("mech.try"), systemImage: "hand.tap.fill", kind: .green) { finish() }
                    .juicePulse(true, amount: 0.04, period: 1.2)
            }
            .scaleEffect(appear ? 1 : 0.85)
            .opacity(appear ? 1 : 0)
        }
        .onAppear {
            Analytics.screen("mechanic_intro_\(mechanic)")
            withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { appear = true }
        }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        MechanicIntro.markSeen(mechanic)
        onDone()
    }
}

enum MechanicDemoPainter {
    static let grime: [Color] = [Color(hex: "#9C7A3C"), Color(hex: "#5E6B7A"), Color(hex: "#5F7F45")]
    static let grimeTiles = ["tile_rust", "tile_dust", "tile_moss"]

    static func draw(_ ctx: GraphicsContext, size: CGSize, demo: MechanicDemo, t: Double) {
        let pad: CGFloat = 10
        let cell = min((size.width - pad * 2) / CGFloat(demo.w), (size.height - pad * 2) / CGFloat(demo.h))
        let ox = (size.width - cell * CGFloat(demo.w)) / 2, oy = (size.height - cell * CGFloat(demo.h)) / 2
        func rect(_ i: Int) -> CGRect {
            CGRect(x: ox + CGFloat(i % demo.w) * cell, y: oy + CGFloat(i / demo.w) * cell, width: cell, height: cell)
        }
        func center(_ i: Int) -> CGPoint { let r = rect(i); return CGPoint(x: r.midX, y: r.midY) }
        let st = demo.state(at: t)

        // painting under the grime: a soft warm gradient
        let board = CGRect(x: ox, y: oy, width: cell * CGFloat(demo.w), height: cell * CGFloat(demo.h))
        ctx.fill(Path(roundedRect: board, cornerRadius: 8),
                 with: .linearGradient(Gradient(colors: [Color(hex: "#F6D9A8"), Color(hex: "#E9A97B"), Color(hex: "#8FB7D9")]),
                                       startPoint: CGPoint(x: board.minX, y: board.minY), endPoint: CGPoint(x: board.maxX, y: board.maxY)))

        for (i, c) in st.cells.enumerated() {
            let r = rect(i).insetBy(dx: 2, dy: 2)
            var shake: CGFloat = 0
            if let b = st.bite, demo.bites[b].refused, demo.bites[b].tap == i, st.local < 0.8 {
                shake = CGFloat(sin(st.local * 60)) * 4 * CGFloat(1 - st.local / 0.8)
            }
            let rr = r.offsetBy(dx: shake, dy: 0)
            if let col = c.color {
                // The painted grime tiles of the board (the flat colours stay only as a fallback).
                let tile = grimeTiles[col % grimeTiles.count] + (c.layers > 1 ? "_double" : "")
                if let ui = UIKitArt.image(tile) ?? UIKitArt.image(grimeTiles[col % grimeTiles.count]) {
                    var g = ctx
                    g.clip(to: Path(roundedRect: rr, cornerRadius: 7))
                    g.draw(Image(uiImage: ui), in: rr)
                } else {
                    ctx.fill(Path(roundedRect: rr, cornerRadius: 7), with: .color(grime[col % grime.count]))
                    if c.layers > 1 {
                        ctx.stroke(Path(roundedRect: rr.insetBy(dx: 4, dy: 4), cornerRadius: 5), with: .color(.black.opacity(0.35)), lineWidth: 3)
                    }
                }
                if c.special == "bridge" {
                    var tri = Path()
                    tri.move(to: CGPoint(x: rr.maxX, y: rr.minY)); tri.addLine(to: CGPoint(x: rr.maxX, y: rr.maxY))
                    tri.addLine(to: CGPoint(x: rr.minX, y: rr.maxY)); tri.closeSubpath()
                    ctx.fill(tri, with: .color(grime[1]))
                }
            }
            if let s = c.special, let sym = symbol(s) {
                var g = ctx
                g.opacity = 0.95
                if let name = art(s), let ui = UIKitArt.image(name) {
                    // Painted cell-mechanic icon (art 426), a bit larger than the SF glyph it replaces.
                    let d = cell * 0.6
                    g.draw(Image(uiImage: ui), in: CGRect(x: rr.midX - d / 2, y: rr.midY - d / 2, width: d, height: d))
                } else {
                    let img = ctx.resolve(Image(systemName: sym))
                    let d = cell * 0.42
                    g.draw(img, in: CGRect(x: rr.midX - d / 2, y: rr.midY - d / 2, width: d, height: d))
                }
            }
            if c.special == "frame" {
                ctx.fill(Path(roundedRect: rr.insetBy(dx: cell * 0.32, dy: -2), cornerRadius: 3), with: .color(Theme.goldDark))
            }
        }

        // running bite: tap ring, bug, label
        guard let bi = st.bite else { return }
        let b = demo.bites[bi]
        let tl = st.local
        if tl < 0.45 {
            let u = CGFloat(tl / 0.45)
            let c = center(b.tap)
            let rad = cell * (0.25 + 0.35 * u)
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rad, y: c.y - rad, width: rad * 2, height: rad * 2)),
                       with: .color(.white.opacity(Double(1 - u))), lineWidth: 3)
        }
        if !b.path.isEmpty && !b.refused {
            let first = MechanicDemo.reach(0), lastT = MechanicDemo.reach(b.path.count - 1)
            if tl >= first - 0.15 && tl <= lastT + 0.35 {
                var k = 0
                while k + 1 < b.path.count && tl >= MechanicDemo.reach(k + 1) { k += 1 }
                let a = center(b.path[k])
                let nb = center(b.path[min(k + 1, b.path.count - 1)])
                let u = k + 1 < b.path.count ? CGFloat(min(1, max(0, (tl - MechanicDemo.reach(k)) / 0.17))) : 0
                let p = CGPoint(x: a.x + (nb.x - a.x) * u, y: a.y + (nb.y - a.y) * u)
                // tunnel hop: invisible between the two holes
                let hopping = k + 1 < b.path.count && demo.cells[b.path[k]].special == "tunnel" && demo.cells[b.path[k + 1]].special == "tunnel"
                let dx = nb.x - a.x
                let pose = BugSprites.walkPose(tl, fps: 12)
                let s = cell * 1.05
                if !hopping {
                    if !BugSprites.draw(ctx, id: b.species.rawValue, pose: pose.pose,
                                        in: CGRect(x: p.x - s / 2, y: p.y - s / 2, width: s, height: s),
                                        flip: dx < 0, lift: pose.lift) {
                        BugPainter.draw(ctx, in: CGRect(x: p.x - s / 2, y: p.y - s / 2, width: s, height: s),
                                        species: b.species, art: b.species.defaultArt, legPhase: tl * 26)
                    }
                }
            }
        }
        if let label = b.label {
            let t0 = MechanicDemo.reach(b.path.count)
            if tl >= t0 && tl < t0 + 0.8 {
                let u = (tl - t0) / 0.8
                let c = center(b.path.last ?? b.tap)
                var g = ctx
                g.opacity = 1 - u
                g.draw(Text(label).font(Theme.display(22)).foregroundColor(Theme.goldLight),
                       at: CGPoint(x: c.x, y: c.y - cell * 0.4 - CGFloat(u) * cell * 0.6))
            }
        }
    }

    /// Painted icon for a demo cell special (nil = SF symbol or no painted art yet).
    static func art(_ s: String) -> String? {
        switch s {
        case "double": return "mech_double"
        case "sleeper": return "mech_sleep"
        case "crumb": return "mech_crumbs"
        case "arrow_down": return "mech_arrow"
        case "mold": return "mech_mold"
        case "hard": return "mech_hard"
        case "varnish": return "it_sparkle"
        case "lock": return "ic_lock"
        case "key": return "it_icon_key"
        case "resin": return "tile_resin"
        default: return nil
        }
    }

    static func symbol(_ s: String) -> String? {
        switch s {
        case "double": return "square.stack.fill"
        case "sleeper": return "zzz"
        case "crumb": return "circle.hexagongrid.fill"
        case "varnish": return "sparkles"
        case "lock": return "lock.fill"
        case "key": return "key.fill"
        case "resin": return "drop.fill"
        case "arrow_down": return "arrow.down"
        case "mold": return "allergens"
        case "hard": return "square.stack.3d.up.fill"
        case "tunnel": return "circle.dashed.inset.filled"
        default: return nil
        }
    }
}

@MainActor
enum MechanicIntro {
    static let mechanics: Set<String> = ["double", "sleeper", "crumb", "frame", "varnish", "lock", "resin", "arrow",
                                         "mold", "bridge", "tunnel"]

    static func id(_ m: String) -> String { "mech_\(m)" }

    /// The mechanic to introduce before campaign level `n` (first time only).
    static func mechanic(forLevel n: Int) -> String? {
        guard RemoteConfigService.shared.bool(.storyEnabled) else { return nil }
        guard let m = LevelStore.shared.level(n).newMechanic, mechanics.contains(m),
              !SaveStore.shared.state.fun.storySeen.contains(id(m)) else { return nil }
        return m
    }

    static func markSeen(_ m: String) {
        guard !SaveStore.shared.state.fun.storySeen.contains(id(m)) else { return }
        SaveStore.shared.update { $0.fun.storySeen.append(id(m)) }
        Analytics.log(name: "mechanic_intro", params: ["mechanic": m])
    }
}
