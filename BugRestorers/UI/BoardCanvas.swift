//
//  BoardCanvas.swift
//  UI
//
//  The playing field, drawn with Canvas: the painting pixel under every cell, grime tiles
//  painted (Resources/UIArt/tile_<type>.png, world-space texture, raised rim + contact shadow; see
//  BoardCanvasTiles.swift) with the per-colour pattern on top only in colour-blind mode. Without the PNGs
//  the old flat colour + pattern (35% always, stronger in colour-blind mode) is drawn. 2-layer grime uses the
//  darker `_double` tile with double-layer cracks, varnish shine, frame cells, sleeper peeking eyes, crumb glints.
//  While a move animates, a TimelineView(.animation) drives the bug walking over the eaten
//  cells (70 ms per cell), crumble particles, freed sleepers jumping out and crumb coins.
//  Everything in the animation is a pure function of the elapsed time.
//  Game feel (docs/08-game-feel.md 1, 4, 7): the bug stretches on its run-in, squashes on landing and
//  snaps its jaws on every bite; cleared pixels pop with a flash and a sparkle; a removed second layer
//  throws 4 crack shards; the final cell of a level plays in slow motion and the fragment is revealed with
//  a white flash, a diagonal shimmer and glints in the 4 corners. At rest (15 fps, off with Reduce Motion)
//  the grime breathes, sleepers open their eyes now and then and blow snore bubbles, the press preview pulses.
//  Readability (10x10): a thick two-tone outline runs around every remaining grime area, and once
//  <= 15% of the level's grime is left, isolated small groups (<= 2 cells) pulse softly.
//

import SwiftUI
import Combine

// MARK: - Animation model

struct EatAnimation: Identifiable {
    let id = UUID()
    let species: Species
    let art: CardArt
    let golden: Bool
    let cells: [Pos]
    let before: Board
    let start: Date
    let sleepers: [(pos: Pos, species: Species)]
    let crumbs: [Pos]
    let feedback: EatFeedback
    /// board index -> order in `cells`
    let order: [Int: Int]
    /// The move clears the board: the last bite plays in slow motion, then the reveal (game feel 4).
    let isFinal: Bool
    /// Levels 201+: mould cells that got a 2nd layer (flash + cracks after the bites), flat indices.
    let hardened: Set<Int>
    /// Levels 201+: lock cells opened by this move (the padlock opens when its key is cleared), flat indices.
    let unlocked: Set<Int>
    /// v2: the skin the bug wears (look / run / bite / trail presets of skins.json); nil = plain card art.
    let skin: SkinDef?
    /// v2: booster move (vacuum / rainbow): no bug runs, the booster effect eats the cells.
    let booster: BoosterID?
    /// Seconds between bites (booster moves with many cells are compressed to about 0.7 s).
    let stepLen: Double

    static let approach: Double = 0.28
    static let step: Double = 0.07
    static let exit: Double = 0.3
    static let tail: Double = 0.8
    /// Extra time of the last bite of the level (260 ms instead of 70).
    static let slowMo: Double = 0.19
    /// Reveal after the last bite: flash 0-0.35 s, shimmer 0.1-0.8 s, glints 0.2-1.0 s.
    static let revealTail: Double = 1.5

    init(species: Species, art: CardArt, golden: Bool, outcome: MoveOutcome, before: Board, start: Date = Date(),
         isFinal: Bool = false, skin: SkinDef? = nil, booster: BoosterID? = nil) {
        self.isFinal = isFinal
        self.skin = skin
        self.booster = booster
        self.stepLen = booster == nil ? EatAnimation.step
            : min(EatAnimation.step, 0.7 / Double(max(1, outcome.eaten.count)))
        self.species = species
        self.art = art
        self.golden = golden
        self.cells = outcome.eaten
        self.before = before
        self.start = start
        self.feedback = outcome.feedback
        var o: [Int: Int] = [:]
        for (i, p) in outcome.eaten.enumerated() { o[before.index(p)] = i }
        self.order = o
        var sl: [(pos: Pos, species: Species)] = []
        var cr: [Pos] = []
        for p in outcome.cleared where before.inBounds(p) {
            let c = before[p]
            if c.special == .sleeper { sl.append((p, c.sleeperSpecies ?? .ant)) }
            if c.special == .crumb { cr.append(p) }
        }
        self.sleepers = sl
        self.crumbs = cr
        self.hardened = Set(outcome.hardened.filter { before.inBounds($0) }.map { before.index($0) })
        self.unlocked = Set(outcome.unlocked.filter { before.inBounds($0) }.map { before.index($0) })
    }

    func eatTime(_ i: Int) -> Double {
        let slow = isFinal && i > 0 && i == cells.count - 1 ? EatAnimation.slowMo : 0
        let lead = booster == nil ? EatAnimation.approach : 0.12
        return lead + Double(i) * stepLen + slow
    }
    var lastEatTime: Double { eatTime(max(0, cells.count - 1)) }
    var eatDone: Double { lastEatTime + (isFinal ? stepLen + 0.12 : stepLen) }
    var bugDone: Double { lastEatTime + EatAnimation.exit + (isFinal ? 0.12 : 0) }
    var total: Double { eatDone + (isFinal ? EatAnimation.revealTail : EatAnimation.tail) }
}

/// Static inputs of one board frame.
struct BoardSnapshot {
    let board: Board
    let pixels: [RGB]
    let colorBlind: Bool
    let preview: Set<Int>
    /// Pressed cell (drawn a little larger with a white outline).
    var pressed: Int? = nil
    /// Idle life (breathing grime, peeking sleepers); off with Reduce Motion.
    var idleLife: Bool = false
    /// Round 3 "dusty glass": cleared pixels show at 30% saturation under a 20% veil until the fragment is
    /// complete; the reveal flashes the full colour (RC `dusty_glass_enabled`).
    var dusty: Bool = false
    /// Round 3: long press highlights the whole same-colour piece under the finger (flat indices).
    var group: Set<Int> = []
    /// Real picture (painting or own photo) shown on clean cells instead of the flat pixel colour.
    var art: CGImage? = nil
    /// Normalized part of `art` that this board covers.
    var artRegion: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)
    /// `art` already has the dusty-glass desaturation baked in (no per-frame saturation filter).
    var artPreDusted: Bool = false
}

// MARK: - Renderer

enum BoardRenderer {

    static func cellRect(_ p: Pos, cell: CGFloat) -> CGRect {
        CGRect(x: CGFloat(p.c) * cell, y: CGFloat(p.r) * cell, width: cell, height: cell)
    }

    /// Deterministic 0..<1 noise.
    static func noise(_ a: Int, _ b: Int, _ c: Int) -> CGFloat {
        var h = UInt64(bitPattern: Int64(a &* 73_856_093 ^ b &* 19_349_663 ^ c &* 83_492_791))
        h = (h ^ (h >> 33)) &* 0xff51afd7ed558ccd
        h = (h ^ (h >> 33)) &* 0xc4ceb3f2b9b8e3c5
        h ^= h >> 33
        return CGFloat(h % 10_000) / 10_000
    }

    /// - Parameters:
    ///   - t: seconds since the move animation started (ignored without `anim`).
    ///   - idle: wall-clock seconds for the idle life and the preview pulse.
    static func draw(_ context: GraphicsContext, size: CGSize, snap: BoardSnapshot, anim: EatAnimation?, t: Double,
                     idle: Double = 0) {
        let b = snap.board
        guard b.width > 0, b.height > 0 else { return }
        let cell = min(size.width / CGFloat(b.width), size.height / CGFloat(b.height))
        let ctx = context
        // Painted grime tiles, resampled once per board size (BoardCanvasTiles.swift); empty -> flat look.
        let tiles = GrimeTiles.resolve(cell: cell, scale: context.environment.displayScale)

        // 1. Painting pixels and frame pieces
        for i in 0..<(b.width * b.height) {
            let p = b.pos(i)
            let rect = cellRect(p, cell: cell)
            let shown = displayCell(i, p: p, board: b, anim: anim, t: t)
            if shown.special == .frame {
                drawFrameCell(ctx, rect: rect, p: p, board: b)
            } else {
                let px = i < snap.pixels.count
                    ? (snap.dusty ? dustyColor(snap.pixels[i]) : snap.pixels[i].color) : Theme.creamDark
                if let pop = pixelPop(i, board: b, anim: anim, t: t) {
                    // Freshly cleared pixel: dark hole, the pixel pops 0 -> 1.25 -> 1 (game feel 1.9)
                    ctx.fill(Path(rect.insetBy(dx: -0.3, dy: -0.3)), with: .color(Theme.ink.opacity(0.85)))
                    let s = CGFloat(pop)
                    let r = rect.insetBy(dx: rect.width * (1 - s) / 2, dy: rect.height * (1 - s) / 2)
                    ctx.fill(Path(roundedRect: r, cornerRadius: rect.width * 0.12 * (1.25 - min(1.25, s))),
                             with: .color(px))
                } else {
                    ctx.fill(Path(rect.insetBy(dx: -0.3, dy: -0.3)), with: .color(px))
                }
            }
        }

        // 1b. Real picture on clean cells (the flat pixel stays under it as a fallback). Audit Dec 11: also under the
        // grime, which is drawn slightly translucent on top (BoardLookFix), so the painting shows through the gaps.
        if let art = snap.art, snap.artRegion.width > 0, snap.artRegion.height > 0 {
            var clip = Path()
            for i in 0..<(b.width * b.height) {
                let p = b.pos(i)
                let shown = displayCell(i, p: p, board: b, anim: anim, t: t)
                guard shown.special != .frame,
                      pixelPop(i, board: b, anim: anim, t: t) == nil else { continue }
                clip.addRect(cellRect(p, cell: cell).insetBy(dx: -0.3, dy: -0.3))
            }
            if !clip.isEmpty {
                let bw = cell * CGFloat(b.width), bh = cell * CGFloat(b.height)
                let r = snap.artRegion
                let full = CGRect(x: -r.minX / r.width * bw, y: -r.minY / r.height * bh,
                                  width: bw / r.width, height: bh / r.height)
                if snap.dusty && !snap.artPreDusted {
                    // Only the live saturation filter needs an off-screen layer.
                    ctx.drawLayer { l in
                        l.clip(to: clip)
                        l.addFilter(.saturation(0.3))
                        l.opacity = 0.85
                        l.draw(Image(decorative: art, scale: 1), in: full)
                    }
                } else {
                    // One clipped image draw on a copy of the context: no off-screen layer on every frame of a
                    // move (round 15 perf: this layer was the board's 24-27 fps in the simulator).
                    var c = ctx
                    c.clip(to: clip)
                    if snap.dusty { c.opacity = 0.85 }
                    c.draw(Image(decorative: art, scale: 1), in: full)
                }
            }
        }

        // 2. Grime
        for i in 0..<(b.width * b.height) {
            let p = b.pos(i)
            let shown = displayCell(i, p: p, board: b, anim: anim, t: t)
            let rect = cellRect(p, cell: cell)
            if let g = shown.grime, shown.special != .frame {
                var tileRect = rect
                if snap.idleLife && anim == nil {
                    // breathing: 1 +- 1.5 %, 3.2 s, phase per cell
                    let k = CGFloat(sin(idle * 2 * .pi / 3.2 + Double(noise(p.r, p.c, 41)) * 6.28)) * 0.015
                    tileRect = rect.insetBy(dx: -rect.width * k / 2, dy: -rect.height * k / 2)
                }
                drawGrime(ctx, rect: tileRect, p: p, color: g, layers: shown.layers, special: shown.special,
                          sleeper: shown.sleeperSpecies, colorBlind: snap.colorBlind,
                          idle: snap.idleLife && anim == nil ? idle : -1, tiles: tiles)
            }
            // Crumbling overlay of the layer being eaten right now
            if let anim, let k = anim.order[i] {
                let dt = t - anim.eatTime(k)
                if dt >= 0 && dt < 0.14, let g = anim.before.cells[i].grime {
                    let s = CGFloat(1 - dt / 0.14)
                    let r = rect.insetBy(dx: rect.width * (1 - s) / 2, dy: rect.height * (1 - s) / 2)
                    var c = ctx
                    c.opacity = Double(s)
                    c.fill(Path(roundedRect: r.insetBy(dx: 1, dy: 1), cornerRadius: cell * 0.18),
                           with: tiles.shading(g, layers: anim.before.cells[i].layers, variant: BoardLook.variant(p))
                               ?? GraphicsContext.Shading.color(BoardLook.grimeColor(g)))
                }
            }
        }

        // 2b. Contrast outline around the remaining grime (edges toward clean cells, frame or the board edge)
        drawGrimeOutline(ctx, board: b, anim: anim, t: t, cell: cell)

        // 2c. Special cells of levels 201+ (no-op when board.mech is nil); see the MARK at the end of the file
        drawSpecialCells201(ctx, board: b, anim: anim, t: t, cell: cell, colorBlind: snap.colorBlind, tiles: tiles)

        // 3a. Long press: the whole piece (same-colour group) under the finger, thin dashed outline
        if !snap.group.isEmpty {
            for i in snap.group {
                let rect = cellRect(b.pos(i), cell: cell).insetBy(dx: 1.5, dy: 1.5)
                ctx.fill(Path(roundedRect: rect, cornerRadius: cell * 0.2), with: .color(Color.white.opacity(0.16)))
                ctx.stroke(Path(roundedRect: rect, cornerRadius: cell * 0.2), with: .color(Color.white.opacity(0.9)),
                           style: StrokeStyle(lineWidth: max(1.2, cell * 0.05), dash: [cell * 0.14, cell * 0.1]))
            }
        }

        // 3. Press preview
        if !snap.preview.isEmpty {
            // pulse 0.28 <-> 0.42 every 420 ms (game feel 1.1)
            let glow = snap.idleLife ? 0.35 + 0.07 * sin(idle * 2 * .pi / 0.42) : 0.35
            for i in snap.preview {
                var rect = cellRect(b.pos(i), cell: cell).insetBy(dx: 2, dy: 2)
                if i == snap.pressed { rect = rect.insetBy(dx: -cell * 0.03, dy: -cell * 0.03) }
                ctx.fill(Path(roundedRect: rect, cornerRadius: cell * 0.2), with: .color(Theme.goldLight.opacity(glow)))
                ctx.stroke(Path(roundedRect: rect, cornerRadius: cell * 0.2),
                           with: .color(i == snap.pressed ? Color.white : Theme.goldLight),
                           lineWidth: max(1.5, cell * (i == snap.pressed ? 0.08 : 0.06)))
            }
        }

        // 4. Animation layers
        if let anim {
            drawPops(ctx, board: b, anim: anim, t: t, cell: cell)
            drawParticles(ctx, board: b, anim: anim, t: t, cell: cell)
            SkinFX.drawEatFX(ctx, anim: anim, t: t, cell: cell, pixels: snap.pixels)
            drawBug(ctx, anim: anim, t: t, cell: cell, size: CGSize(width: cell * CGFloat(b.width),
                                                                  height: cell * CGFloat(b.height)))
            drawEscapes(ctx, anim: anim, t: t, cell: cell)
            if anim.isFinal {
                drawReveal(ctx, size: CGSize(width: cell * CGFloat(b.width), height: cell * CGFloat(b.height)),
                           t: t - anim.eatDone, cell: cell)
            }
        }
    }

    /// Scale of a freshly cleared pixel (0 -> 1.25 -> 1 over 240 ms), nil when not popping.
    static func pixelPop(_ i: Int, board b: Board, anim: EatAnimation?, t: Double) -> Double? {
        guard let anim, let k = anim.order[i], i < anim.before.cells.count,
              anim.before.cells[i].grime != nil, b.cells[i].grime == nil else { return nil }
        let dt = t - anim.eatTime(k)
        guard dt >= 0, dt < 0.24 else { return nil }
        if dt < 0.12 { return 1.25 * Juice.backOut(dt / 0.12) }
        return 1.25 - 0.25 * Juice.easeOut((dt - 0.12) / 0.12)
    }

    /// White flash over a freshly cleared pixel (180 ms) and a 4-ray sparkle growing and turning 45 deg (320 ms).
    static func drawPops(_ ctx: GraphicsContext, board b: Board, anim: EatAnimation, t: Double, cell: CGFloat) {
        for (k, p) in anim.cells.enumerated() {
            let i = b.index(p)
            guard i < anim.before.cells.count, anim.before.cells[i].grime != nil, b.cells[i].grime == nil else { continue }
            let dt = t - anim.eatTime(k)
            guard dt >= 0, dt < 0.32 else { continue }
            let rect = cellRect(p, cell: cell)
            if dt < 0.18 {
                var c = ctx
                c.opacity = 0.7 * (1 - dt / 0.18)
                c.fill(Path(rect), with: .color(Color.white))
            }
            // Audit Dec 11: the cleaned cell gets a fresh coat of varnish (warm glaze + shine sweep, 0.3 s).
            BoardLook.drawVarnishFlash(ctx, rect: rect, dt: dt)
            let u = dt / 0.32
            let sz = cell * 0.32 * CGFloat(sin(u * .pi))
            var c = ctx
            c.translateBy(x: rect.minX + cell * 0.7, y: rect.minY + cell * 0.3)
            c.rotate(by: .degrees(45 * u))
            c.fill(BugPainter.drawSparkleShape(center: .zero, size: sz), with: .color(Color.white.opacity(0.95)))
        }
    }

    /// Fragment reveal (game feel 4): white flash, a diagonal shimmer band, glints in the 4 corners.
    static func drawReveal(_ ctx: GraphicsContext, size: CGSize, t: Double, cell: CGFloat) {
        guard t >= 0 else { return }
        let full = Path(CGRect(origin: .zero, size: size))
        if t < 0.35 {
            var c = ctx
            c.opacity = 0.5 * (1 - t / 0.35)
            c.fill(full, with: .color(Color.white))
        }
        if t >= 0.1 && t < 0.8 {
            let k = CGFloat(Juice.easeInOut((t - 0.1) / 0.7))
            let w = size.width * 0.35
            let x = -w - size.height + (size.width + size.height + 2 * w) * k
            var band = Path()
            band.move(to: CGPoint(x: x, y: size.height))
            band.addLine(to: CGPoint(x: x + w, y: size.height))
            band.addLine(to: CGPoint(x: x + w + size.height, y: 0))
            band.addLine(to: CGPoint(x: x + size.height, y: 0))
            band.closeSubpath()
            var c = ctx
            c.clip(to: full)
            c.fill(band, with: .linearGradient(Gradient(colors: [Color.white.opacity(0), Color.white.opacity(0.6), Color.white.opacity(0)]),
                                               startPoint: CGPoint(x: x, y: size.height),
                                               endPoint: CGPoint(x: x + w, y: size.height)))
        }
        let corners = [CGPoint(x: cell * 0.3, y: cell * 0.3), CGPoint(x: size.width - cell * 0.3, y: cell * 0.3),
                       CGPoint(x: size.width - cell * 0.3, y: size.height - cell * 0.3),
                       CGPoint(x: cell * 0.3, y: size.height - cell * 0.3)]
        for (j, pt) in corners.enumerated() {
            let dt = t - (0.2 + 0.15 * Double(j))
            guard dt >= 0, dt < 0.4 else { continue }
            let u = dt / 0.4
            var c = ctx
            c.translateBy(x: pt.x, y: pt.y)
            c.rotate(by: .degrees(90 * u))
            c.fill(BugPainter.drawSparkleShape(center: .zero, size: cell * 0.6 * CGFloat(sin(u * .pi))),
                   with: .color(Theme.goldLight))
        }
    }

    /// The cell as it should look at time t (before its turn in the animation: the old state).
    /// Hardened mould cells keep their old look until the bites are done.
    static func displayCell(_ i: Int, p: Pos, board: Board, anim: EatAnimation?, t: Double) -> Cell {
        guard let anim, i < anim.before.cells.count else { return board.cells[i] }
        if let k = anim.order[i] { return t < anim.eatTime(k) ? anim.before.cells[i] : board.cells[i] }
        if anim.hardened.contains(i) { return t < anim.eatDone ? anim.before.cells[i] : board.cells[i] }
        return board.cells[i]
    }

    // MARK: Cells

    /// Thick dark outline with a thin light core along every edge between grime and a non-grime cell
    /// (clean, frame or outside the board), so the last scattered cells stand out on any painting.
    static func drawGrimeOutline(_ ctx: GraphicsContext, board b: Board, anim: EatAnimation?, t: Double, cell: CGFloat) {
        let n = b.width * b.height
        var has = [Bool](repeating: false, count: n)
        for i in 0..<n {
            let shown = displayCell(i, p: b.pos(i), board: b, anim: anim, t: t)
            has[i] = shown.grime != nil && shown.special != .frame
        }
        func filled(_ r: Int, _ c: Int) -> Bool {
            r >= 0 && c >= 0 && r < b.height && c < b.width && has[r * b.width + c]
        }
        var edges = Path()
        for i in 0..<n where has[i] {
            let p = b.pos(i)
            let x0 = CGFloat(p.c) * cell, y0 = CGFloat(p.r) * cell
            let x1 = x0 + cell, y1 = y0 + cell
            if !filled(p.r - 1, p.c) { edges.move(to: CGPoint(x: x0, y: y0)); edges.addLine(to: CGPoint(x: x1, y: y0)) }
            if !filled(p.r + 1, p.c) { edges.move(to: CGPoint(x: x0, y: y1)); edges.addLine(to: CGPoint(x: x1, y: y1)) }
            if !filled(p.r, p.c - 1) { edges.move(to: CGPoint(x: x0, y: y0)); edges.addLine(to: CGPoint(x: x0, y: y1)) }
            if !filled(p.r, p.c + 1) { edges.move(to: CGPoint(x: x1, y: y0)); edges.addLine(to: CGPoint(x: x1, y: y1)) }
        }
        guard !edges.isEmpty else { return }
        let lw = max(2, cell * 0.09)
        ctx.stroke(edges, with: .color(Theme.ink.opacity(0.9)), style: StrokeStyle(lineWidth: lw, lineCap: .square))
        ctx.stroke(edges, with: .color(Theme.cream.opacity(0.6)), style: StrokeStyle(lineWidth: max(0.8, lw * 0.3), lineCap: .square))
    }

    /// Cells of same-colour 8-connected groups of at most 2 cells, but only once at most 15% of the level's
    /// grime cells are left (`initial` = grime cells at the start); otherwise empty.
    static func isolatedSmallCells(_ b: Board, initial: Int) -> [Pos] {
        let left = b.grimeLeft
        guard left > 0, initial > 0, left * 100 <= initial * 15 else { return [] }
        var seen = Set<Int>()
        var out: [Pos] = []
        for i in 0..<(b.width * b.height) {
            guard !seen.contains(i), let col = b.cells[i].grime, b.cells[i].special != .frame else { continue }
            var group = [i]
            seen.insert(i)
            var k = 0
            while k < group.count {
                let p = b.pos(group[k])
                k += 1
                for dr in -1...1 {
                    for dc in -1...1 {
                        let q = Pos(p.r + dr, p.c + dc)
                        guard b.inBounds(q) else { continue }
                        let j = b.index(q)
                        if !seen.contains(j) && b.cells[j].grime == col {
                            seen.insert(j)
                            group.append(j)
                        }
                    }
                }
            }
            if group.count <= 2 { out += group.map { b.pos($0) } }
        }
        return out
    }

    /// 30% saturation + 20% warm veil (round 3 "dusty glass" before the fragment is complete).
    static func dustyColor(_ c: RGB) -> Color {
        let gray = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
        func mix(_ x: Double, _ veil: Double) -> Double { (gray + 0.3 * (x - gray)) * 0.8 + veil * 0.2 }
        return Color(red: mix(c.r, 0.93), green: mix(c.g, 0.90), blue: mix(c.b, 0.84))
    }

    /// Inner frame bars: dark carved wood (round 3: gold tiles were confused with the lichen grime `#C7B01E`
    /// on 38 pt cells). Gold stays on the outer frame only.
    static let frameWood: [Color] = [Color(red: 0.36, green: 0.24, blue: 0.15), Color(red: 0.25, green: 0.16, blue: 0.09),
                                     Color(red: 0.17, green: 0.10, blue: 0.06)]

    static func drawFrameCell(_ ctx: GraphicsContext, rect: CGRect, p: Pos, board: Board) {
        ctx.fill(Path(rect.insetBy(dx: -0.3, dy: -0.3)),
                 with: .linearGradient(Gradient(colors: frameWood),
                                       startPoint: CGPoint(x: rect.minX, y: rect.minY),
                                       endPoint: CGPoint(x: rect.maxX, y: rect.maxY)))
        // Wood grain: three thin wavy lines, phase per cell
        var c = ctx
        c.clip(to: Path(rect))
        for k in 0..<3 {
            let y0 = rect.minY + rect.height * (0.22 + 0.28 * CGFloat(k)) + rect.height * 0.08 * (noise(p.r, p.c, k) - 0.5)
            var grain = Path()
            grain.move(to: CGPoint(x: rect.minX, y: y0))
            grain.addCurve(to: CGPoint(x: rect.maxX, y: y0 + rect.height * 0.04),
                           control1: CGPoint(x: rect.minX + rect.width * 0.35, y: y0 - rect.height * 0.08),
                           control2: CGPoint(x: rect.minX + rect.width * 0.65, y: y0 + rect.height * 0.1))
            c.stroke(grain, with: .color(Color.black.opacity(0.28)), lineWidth: max(0.6, rect.width * 0.025))
        }
        // Bevel: light top-left edge, dark bottom-right edge
        ctx.stroke(Path(rect.insetBy(dx: 0.6, dy: 0.6)), with: .color(Color.white.opacity(0.08)), lineWidth: 1)
    }

    static func drawGrime(_ ctx: GraphicsContext, rect: CGRect, p: Pos, color: Int, layers: Int,
                          special: SpecialCell, sleeper: Species?, colorBlind: Bool, idle: Double = -1,
                          tiles: GrimeTiles.TileSet = .empty) {
        let tile = rect.insetBy(dx: 0.8, dy: 0.8)
        let radius = rect.width * 0.18
        let path = Path(roundedRect: tile, cornerRadius: radius)
        let base = BoardLook.grimeColor(color)
        let light = Theme.grimeIsLight[wrapping: color]
        let painted = tiles.shading(color, layers: layers, variant: BoardLook.variant(p))
        var c = ctx
        if let painted {
            // Painted tile in world space (texture continues across neighbours), raised over the painting.
            // The `_double` tile is already darker; the pattern only shows in colour-blind mode.
            GrimeTiles.drawContactShadow(ctx, tile: tile, radius: radius)
            // Audit Dec 11: a raised, slightly translucent growth (the painting shows through a little).
            var growth = ctx
            growth.opacity = BoardLook.grimeOpacity(layers: layers)
            growth.fill(path, with: painted)
            if special == .varnish, let glaze = tiles.varnish {
                var g = ctx
                g.opacity = 0.4
                g.fill(path, with: glaze)
            }
            GrimeTiles.drawRelief(ctx, path: path, tile: tile, color: color)
            BoardLook.drawGrowthGloss(ctx, path: path, tile: tile, p: p, layers: layers)
            c.clip(to: path)
            if colorBlind { drawPattern(c, rect: tile, index: color, opacity: 0.62, ink: light) }
        } else {
            ctx.fill(path, with: .color(base))
            // bevel: light top, dark bottom
            ctx.fill(path, with: .linearGradient(Gradient(colors: [Color.white.opacity(0.18), Color.clear, Color.black.opacity(0.22)]),
                                                 startPoint: CGPoint(x: tile.midX, y: tile.minY),
                                                 endPoint: CGPoint(x: tile.midX, y: tile.maxY)))
            if layers >= 2 {
                ctx.fill(path, with: .color(Color.black.opacity(0.3)))
            }
            c.clip(to: path)
            drawPattern(c, rect: tile, index: color, opacity: colorBlind ? 0.62 : 0.35, ink: light)
        }

        if layers >= 2 { drawCracks(c, rect: tile, p: p) }

        switch special {
        case .varnish:
            var shine = Path()
            shine.move(to: CGPoint(x: tile.minX + tile.width * 0.15, y: tile.maxY))
            shine.addLine(to: CGPoint(x: tile.minX + tile.width * 0.45, y: tile.maxY))
            shine.addLine(to: CGPoint(x: tile.maxX, y: tile.minY + tile.height * 0.25))
            shine.addLine(to: CGPoint(x: tile.maxX, y: tile.minY - tile.height * 0.05))
            shine.closeSubpath()
            c.fill(shine, with: .linearGradient(Gradient(colors: [Color.white.opacity(0.05), Color.white.opacity(0.55), Color.white.opacity(0.05)]),
                                                startPoint: CGPoint(x: tile.minX, y: tile.maxY),
                                                endPoint: CGPoint(x: tile.maxX, y: tile.minY)))
            c.stroke(path, with: .color(Theme.goldLight.opacity(0.75)), lineWidth: max(1, rect.width * 0.06))
            c.fill(BugPainter.drawSparkleShape(center: CGPoint(x: tile.minX + tile.width * 0.25, y: tile.minY + tile.height * 0.25),
                                               size: tile.width * 0.11), with: .color(Color.white.opacity(0.9)))
        case .sleeper:
            // every 4-7 s the sleeper opens its eyes for 600 ms, then blows a snore bubble for 1.6 s
            var awake: CGFloat = 0
            var bubble: Double = -1
            if idle >= 0 {
                let period = 4 + 3 * Double(noise(p.r, p.c, 51))
                let ph = (idle + Double(noise(p.r, p.c, 53)) * 9).truncatingRemainder(dividingBy: period)
                if ph < 0.6 { awake = CGFloat(sin(ph / 0.6 * .pi)) }
                if ph >= 1.2 && ph < 2.8 { bubble = (ph - 1.2) / 1.6 }
            }
            drawPeekingEyes(c, rect: tile, base: base, awake: awake)
            if bubble >= 0 {
                let r = tile.width * 0.35 * CGFloat(Juice.easeOut(bubble))
                let center = CGPoint(x: tile.maxX - tile.width * 0.12, y: tile.minY + tile.height * 0.12)
                let o = CGRect(x: center.x - r / 2, y: center.y - r, width: r, height: r)
                var bc = ctx
                bc.opacity = bubble > 0.92 ? 0 : 0.85
                bc.fill(Path(ellipseIn: o), with: .color(Theme.cream.opacity(0.35)))
                bc.stroke(Path(ellipseIn: o), with: .color(Color.white.opacity(0.9)), lineWidth: max(1, tile.width * 0.03))
                bc.fill(Path(ellipseIn: CGRect(x: o.minX + r * 0.2, y: o.minY + r * 0.18, width: r * 0.22, height: r * 0.22)),
                        with: .color(Color.white.opacity(0.9)))
            }
        case .crumb:
            let d = tile.width * 0.26
            let coin = CGRect(x: tile.maxX - d * 1.05, y: tile.maxY - d * 1.05, width: d, height: d)
            CanvasArt.drawCoin(c, in: coin)   // painted it_coin (review round 13: was a code-drawn disc + sparkle)
        case .none, .frame:
            break
        }
    }

    /// Colour-blind patterns: 0 dots, 1 diagonal hatch, 2 grid, 3 rings, 4 waves, 5 crosses.
    static func drawPattern(_ ctx: GraphicsContext, rect r: CGRect, index: Int, opacity: Double, ink: Bool = false) {
        let shading = GraphicsContext.Shading.color((ink ? Theme.ink : Theme.cream).opacity(opacity))
        let w = r.width
        let lw = max(1, w * 0.06)
        switch index % 6 {
        case 0:
            for i in 0..<3 { for j in 0..<3 {
                let d = w * 0.12
                let x = r.minX + w * (0.2 + 0.3 * CGFloat(i)) - d / 2
                let y = r.minY + w * (0.2 + 0.3 * CGFloat(j)) - d / 2
                ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d)), with: shading)
            } }
        case 1:
            var p = Path()
            for k in -2...3 {
                let o = CGFloat(k) * w * 0.3
                p.move(to: CGPoint(x: r.minX + o, y: r.maxY))
                p.addLine(to: CGPoint(x: r.minX + o + w, y: r.minY))
            }
            ctx.stroke(p, with: shading, lineWidth: lw)
        case 2:
            var p = Path()
            for k in 1...2 {
                let o = CGFloat(k) * w / 3
                p.move(to: CGPoint(x: r.minX + o, y: r.minY))
                p.addLine(to: CGPoint(x: r.minX + o, y: r.maxY))
                p.move(to: CGPoint(x: r.minX, y: r.minY + o))
                p.addLine(to: CGPoint(x: r.maxX, y: r.minY + o))
            }
            ctx.stroke(p, with: shading, lineWidth: lw)
        case 3:
            for (x, y) in [(0.3, 0.32), (0.7, 0.68)] {
                let d = w * 0.3
                ctx.stroke(Path(ellipseIn: CGRect(x: r.minX + w * CGFloat(x) - d / 2, y: r.minY + w * CGFloat(y) - d / 2,
                                                  width: d, height: d)), with: shading, lineWidth: lw)
            }
        case 4:
            var p = Path()
            for k in 0..<2 {
                let y = r.minY + w * (0.35 + 0.35 * CGFloat(k))
                p.move(to: CGPoint(x: r.minX, y: y))
                p.addQuadCurve(to: CGPoint(x: r.minX + w * 0.5, y: y), control: CGPoint(x: r.minX + w * 0.25, y: y - w * 0.16))
                p.addQuadCurve(to: CGPoint(x: r.maxX, y: y), control: CGPoint(x: r.minX + w * 0.75, y: y + w * 0.16))
            }
            ctx.stroke(p, with: shading, lineWidth: lw)
        default:
            var p = Path()
            for (x, y) in [(0.3, 0.3), (0.7, 0.3), (0.3, 0.7), (0.7, 0.7)] {
                let cx = r.minX + w * CGFloat(x), cy = r.minY + w * CGFloat(y), s = w * 0.09
                p.move(to: CGPoint(x: cx - s, y: cy - s)); p.addLine(to: CGPoint(x: cx + s, y: cy + s))
                p.move(to: CGPoint(x: cx + s, y: cy - s)); p.addLine(to: CGPoint(x: cx - s, y: cy + s))
            }
            ctx.stroke(p, with: shading, lineWidth: lw)
        }
    }

    /// Two-layer crack: dark groove plus a light edge offset by a pixel.
    static func drawCracks(_ ctx: GraphicsContext, rect r: CGRect, p: Pos) {
        var crack = Path()
        let n0 = noise(p.r, p.c, 1), n1 = noise(p.r, p.c, 2), n2 = noise(p.r, p.c, 3)
        let start = CGPoint(x: r.minX + r.width * (0.2 + 0.5 * n0), y: r.minY)
        crack.move(to: start)
        let a = CGPoint(x: r.minX + r.width * (0.3 + 0.4 * n1), y: r.minY + r.height * 0.35)
        let b = CGPoint(x: r.minX + r.width * (0.25 + 0.5 * n2), y: r.minY + r.height * 0.62)
        crack.addLine(to: a)
        crack.addLine(to: b)
        crack.addLine(to: CGPoint(x: r.minX + r.width * (0.4 + 0.4 * n0), y: r.maxY))
        crack.move(to: a)
        crack.addLine(to: CGPoint(x: r.maxX, y: r.minY + r.height * (0.3 + 0.3 * n2)))
        crack.move(to: b)
        crack.addLine(to: CGPoint(x: r.minX, y: r.minY + r.height * (0.6 + 0.3 * n1)))
        let lw = max(1, r.width * 0.07)
        var light = ctx
        light.translateBy(x: lw * 0.6, y: lw * 0.6)
        light.stroke(crack, with: .color(Color.white.opacity(0.3)), style: StrokeStyle(lineWidth: lw * 0.7, lineCap: .round, lineJoin: .round))
        ctx.stroke(crack, with: .color(Color.black.opacity(0.6)), style: StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round))
    }

    /// `awake` 0 = sleepy half-lid, 1 = wide awake (idle peek).
    static func drawPeekingEyes(_ ctx: GraphicsContext, rect r: CGRect, base: Color, awake: CGFloat = 0) {
        let ew = r.width * 0.24, eh = r.height * 0.22
        for sx in [0.33, 0.67] {
            let e = CGRect(x: r.minX + r.width * CGFloat(sx) - ew / 2, y: r.midY - eh / 2, width: ew, height: eh)
            ctx.fill(Path(ellipseIn: e), with: .color(Color.white))
            ctx.fill(Path(ellipseIn: e.insetBy(dx: ew * 0.25, dy: eh * 0.18).offsetBy(dx: 0, dy: eh * 0.12)),
                     with: .color(Theme.ink))
            // sleepy lid
            var lid = ctx
            lid.clip(to: Path(ellipseIn: e))
            let lidH = e.height * 0.5 * (1 - min(1, awake) * 0.85)
            lid.fill(Path(CGRect(x: e.minX, y: e.minY, width: e.width, height: lidH)), with: .color(base))
            var lash = Path()
            lash.move(to: CGPoint(x: e.minX, y: e.minY + lidH))
            lash.addLine(to: CGPoint(x: e.maxX, y: e.minY + lidH))
            ctx.stroke(lash, with: .color(Theme.ink.opacity(0.8)), lineWidth: max(1, r.width * 0.035))
        }
    }

    // MARK: Animation layers

    static func center(_ p: Pos, cell: CGFloat) -> CGPoint {
        CGPoint(x: (CGFloat(p.c) + 0.5) * cell, y: (CGFloat(p.r) + 0.5) * cell)
    }

    /// Crumbs (8 per cell, gravity 6.4 cells/s^2, spinning) and, where only the top layer came off,
    /// 4 crack shards flying diagonally (game feel 1.8, 1.10).
    static func drawParticles(_ ctx: GraphicsContext, board b: Board, anim: EatAnimation, t: Double, cell: CGFloat) {
        let life = 0.5
        for (i, p) in anim.cells.enumerated() {
            let idx = anim.before.index(p)
            let dt = t - anim.eatTime(i)
            guard dt >= 0, dt < 0.3, idx < b.cells.count, let g = b.cells[idx].grime else { continue }
            let c0 = center(p, cell: cell)
            let u = CGFloat(Juice.easeOut(dt / 0.3))
            let color = BoardLook.grimeColor(g)
            for (sx, sy) in [(-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)] {
                var c = ctx
                c.opacity = 1 - dt / 0.3
                c.translateBy(x: c0.x + CGFloat(sx) * cell * (0.2 + 0.55 * u), y: c0.y + CGFloat(sy) * cell * (0.2 + 0.55 * u))
                c.rotate(by: .radians(Double(u) * 3 * sx))
                var shard = Path()
                let s = cell * 0.2
                shard.move(to: CGPoint(x: -s, y: -s * 0.6))
                shard.addLine(to: CGPoint(x: s, y: -s * 0.2))
                shard.addLine(to: CGPoint(x: -s * 0.2, y: s * 0.8))
                shard.closeSubpath()
                c.fill(shard, with: .color(color))
                c.stroke(shard, with: .color(Color.black.opacity(0.5)), lineWidth: 1)
            }
        }
        for (i, p) in anim.cells.enumerated() {
            let dt = t - anim.eatTime(i)
            guard dt >= 0, dt < life else { continue }
            let idx = anim.before.index(p)
            guard idx < anim.before.cells.count, let g = anim.before.cells[idx].grime else { continue }
            let color = BoardLook.grimeColor(g)
            let c0 = center(p, cell: cell)
            let k = CGFloat(dt / life)
            for j in 0..<8 {
                let ang = noise(p.r, p.c, j * 7 + 11) * 2 * .pi
                let speed = (0.9 + noise(p.r, p.c, j * 7 + 13) * 1.4) * cell
                let travel: CGFloat = speed * CGFloat(dt)
                let fall: CGFloat = 3.2 * cell * CGFloat(dt * dt)
                let x: CGFloat = c0.x + cos(ang) * travel
                let y: CGFloat = c0.y + sin(ang) * travel + fall
                let s = cell * (0.1 + 0.08 * noise(p.r, p.c, j)) * (1 - k * 0.6)
                var c = ctx
                c.opacity = Double(1 - k)
                c.translateBy(x: x, y: y)
                c.rotate(by: .radians(Double(noise(p.r, p.c, j + 90) - 0.5) * 16 * dt))
                let r = CGRect(x: -s / 2, y: -s / 2, width: s, height: s)
                c.fill(Path(roundedRect: r, cornerRadius: s * 0.25), with: .color(color))
                if j % 3 == 0 { c.fill(Path(roundedRect: r, cornerRadius: s * 0.25), with: .color(Color.black.opacity(0.25))) }
                if j % 3 == 1 { c.fill(Path(roundedRect: r, cornerRadius: s * 0.25), with: .color(Color.white.opacity(0.2))) }
            }
        }
    }

    /// Bug position: enters from below the first cell, visits every eaten cell, leaves to the side.
    static func drawBug(_ ctx: GraphicsContext, anim: EatAnimation, t: Double, cell: CGFloat, size: CGSize) {
        guard anim.booster == nil, !anim.cells.isEmpty, t < anim.bugDone else { return }
        let run = RunStyle(anim.skin?.slots.run)
        // Teleport: invisible until a flash on the first cell.
        if run.teleport && t < EatAnimation.approach * 0.7 { return }
        var pts: [CGPoint] = []
        var times: [Double] = []
        // Bug size along the path: 0 inside a tunnel (levels 201+: dives into one hole, comes out of the other).
        var scales: [CGFloat] = []
        let first = center(anim.cells[0], cell: cell)
        pts.append(CGPoint(x: first.x, y: size.height + cell * 0.8))
        times.append(0)
        scales.append(1)
        for (i, p) in anim.cells.enumerated() {
            if i > 0, let hop = tunnelHop(anim.cells[i - 1], p, board: anim.before) {
                let t0 = anim.eatTime(i - 1), t1 = anim.eatTime(i)
                pts.append(center(hop.entry, cell: cell)); times.append(t0 + (t1 - t0) * 0.4); scales.append(0)
                pts.append(center(hop.exit, cell: cell)); times.append(t0 + (t1 - t0) * 0.6); scales.append(0)
            }
            pts.append(center(p, cell: cell))
            times.append(anim.eatTime(i))
            scales.append(1)
        }
        let last = pts[pts.count - 1]
        pts.append(CGPoint(x: last.x < size.width / 2 ? -cell * 0.8 : size.width + cell * 0.8, y: last.y))
        times.append(anim.bugDone)
        scales.append(1)

        var k = 0
        while k < times.count - 2 && t > times[k + 1] { k += 1 }
        let t0 = times[k], t1 = times[k + 1]
        let u = t1 > t0 ? CGFloat(min(1, max(0, (t - t0) / (t1 - t0)))) : 1
        let a = pts[k], b = pts[k + 1]
        var pos = CGPoint(x: a.x + (b.x - a.x) * u, y: a.y + (b.y - a.y) * u)
        if k == 0 && !Juice.reduceMotion {
            // jerky first: "march" also contains "arc" (RunStyle matches substrings)
            if run.jerky {
                let steps: CGFloat = 6
                let q = (u * steps).rounded(.down) / steps
                pos = CGPoint(x: a.x + (b.x - a.x) * q, y: a.y + (b.y - a.y) * q)
            } else if run.arc {
                // quadratic arc into the first cell
                pos.x += CGFloat(sin(Double(u) * .pi)) * cell * 1.6
            } else if run.hop {
                pos.y -= abs(CGFloat(sin(Double(u) * .pi * 3))) * cell * 0.5
            } else if run.teleport {
                pos = b
            }
        }
        if run.comet && t < anim.eatDone && !Juice.reduceMotion {
            for j in 1...10 {
                let back = CGFloat(j) * 0.035
                let uu = max(0, u - back)
                let q = CGPoint(x: a.x + (b.x - a.x) * uu, y: a.y + (b.y - a.y) * uu)
                var g = ctx
                g.opacity = Double(1 - CGFloat(j) / 11) * 0.7
                let d = cell * 0.2 * (1 - CGFloat(j) / 12)
                g.fill(Path(ellipseIn: CGRect(x: q.x - d / 2, y: q.y - d / 2, width: d, height: d)),
                       with: .color(SkinFX.color(anim.skin, 0, Theme.goldLight)))
            }
        }
        if run.flames && t < anim.bugDone && !Juice.reduceMotion {
            for j in 1...6 {
                let uu = max(0, u - CGFloat(j) * 0.05)
                let q = CGPoint(x: a.x + (b.x - a.x) * uu, y: a.y + (b.y - a.y) * uu)
                var g = ctx
                g.opacity = 0.6 * Double(1 - CGFloat(j) / 7)
                let d = cell * 0.35 * (1 - CGFloat(j) / 8)
                g.fill(Path(ellipseIn: CGRect(x: q.x - d / 2, y: q.y - d / 2, width: d, height: d)),
                       with: .color(j % 2 == 0 ? SkinFX.color(anim.skin, 1, Theme.accent) : SkinFX.color(anim.skin, 0, Theme.coin)))
            }
        }
        let dive = scales[k] + (scales[k + 1] - scales[k]) * u
        guard dive > 0.02 else { return }

        // Heading: the current segment, or the nearest non-zero one.
        var dx = b.x - a.x, dy = b.y - a.y
        if abs(dx) + abs(dy) < 0.5 {
            for j in stride(from: k, through: 0, by: -1) where abs(pts[j + 1].x - pts[j].x) + abs(pts[j + 1].y - pts[j].y) >= 0.5 {
                dx = pts[j + 1].x - pts[j].x
                dy = pts[j + 1].y - pts[j].y
                break
            }
        }
        let angle = atan2(Double(dy), Double(dx)) + .pi / 2
        let s = cell * 1.3
        var c = ctx
        c.translateBy(x: pos.x, y: pos.y)
        c.rotate(by: .radians(angle))
        // Squash and stretch along the heading, jaws on every bite (game feel 1.4-1.6, 1.11)
        var sx: CGFloat = 1, sy: CGFloat = 1, jaw: CGFloat = 0.3
        let approach = EatAnimation.approach
        if t < approach {
            let u = t / approach
            let e = CGFloat(u < 0.8 ? 1 : 1 - (u - 0.8) / 0.2)
            sx = 1 - 0.14 * e
            sy = 1 + 0.18 * e
            jaw = 0.6
        } else if t < anim.eatDone {
            let land = t - approach
            if land < 0.09 {
                let q = CGFloat(1 - Juice.backOut(land / 0.09))
                sx += 0.16 * q
                sy -= 0.16 * q
            }
            // phase inside the current bite: 0 = snap shut
            var k = 0
            while k + 1 < anim.cells.count && t >= anim.eatTime(k + 1) { k += 1 }
            let len = (k + 1 < anim.cells.count ? anim.eatTime(k + 1) : anim.eatDone) - anim.eatTime(k)
            let u = max(0, min(1, (t - anim.eatTime(k)) / max(0.01, len)))
            jaw = CGFloat(0.5 - 0.5 * cos(u * 2 * .pi))
            let pulse = 1 - 0.08 * CGFloat(sin(u * .pi))
            sx *= pulse
            sy *= pulse
        } else {
            let u = CGFloat(min(1, (t - anim.eatDone) / max(0.01, anim.bugDone - anim.eatDone)))
            sx = 1 - 0.1 * u
            sy = 1 + 0.12 * u
            jaw = 0.2
        }
        // Painted sprite (side view): no full rotation, the bug faces left/right by its heading,
        // leans a little up/down, walks with run frames and bites with bite frames.
        // A skin without its own painted art wears the species sprite tinted to its shell (no vector bug + drawn
        // overlay next to the painted ones, Igor Dec 19).
        if let sp = SkinPainter.sprite(species: anim.species, art: anim.art, skin: anim.skin) {
            let sid = sp.id
            let flip = dx < -0.5 || (abs(dx) <= 0.5 && pos.x > size.width / 2)
            let lean = max(-0.32, min(0.32, atan2(Double(dy), Double(max(abs(dx), 1))) * 0.45))
            var pose: String
            var lift: CGFloat = 0
            if t >= approach && t < anim.eatDone {
                pose = BugSprites.bitePose(jaw: jaw)
            } else if run.glide {
                pose = "master"
            } else {
                let w = BugSprites.walkPose(t, fps: 12)
                pose = w.pose
                lift = Juice.reduceMotion ? 0 : w.lift
            }
            if t >= anim.eatDone && (anim.feedback != .none || anim.isFinal) { pose = "happy" }
            var g = ctx
            g.translateBy(x: pos.x, y: pos.y)
            if run.spin && t < EatAnimation.approach && !Juice.reduceMotion {
                g.rotate(by: .radians(t / EatAnimation.approach * 2 * .pi))
            }
            // Fabergé "egg" run: the bug pops in with a bounce (the code-drawn egg is gone)
            var pop: CGFloat = 1
            if run.egg && t < EatAnimation.approach && !Juice.reduceMotion {
                pop = CGFloat(Juice.backOut(t / EatAnimation.approach))
            }
            let r = CGRect(x: -s / 2 * dive * pop, y: -s / 2 * dive * pop, width: s * dive * pop, height: s * dive * pop)
            // vector squash is along the heading (y); the sprite's heading is x
            if BugSprites.draw(g, id: sid, pose: pose, in: r, flip: flip, tilt: .radians(lean),
                               stretch: CGSize(width: sy, height: sx), lift: lift,
                               hue: sp.hue, golden: anim.golden, glow: anim.art.glow) {
                return
            }
        }
        if run.spin && t < EatAnimation.approach && !Juice.reduceMotion {
            c.rotate(by: .radians(t / EatAnimation.approach * 2 * .pi))
        }
        c.scaleBy(x: sx * dive, y: sy * dive)
        if anim.skin != nil {
            SkinPainter.draw(c, in: CGRect(x: -s / 2, y: -s / 2, width: s, height: s), species: anim.species,
                             art: anim.art, skin: anim.skin, legPhase: run.glide ? 0 : t * 26, golden: anim.golden,
                             jaw: jaw, t: t)
        } else {
            BugPainter.draw(c, in: CGRect(x: -s / 2, y: -s / 2, width: s, height: s), species: anim.species, art: anim.art,
                            legPhase: t * 26, golden: anim.golden, jaw: jaw)
        }
    }

    /// Freed sleepers jump up out of the board; crumbs fly up as coins.
    static func drawEscapes(_ ctx: GraphicsContext, anim: EatAnimation, t: Double, cell: CGFloat) {
        let life = 0.8
        for sl in anim.sleepers {
            guard let k = anim.order[anim.before.index(sl.pos)] else { continue }
            let dt = t - anim.eatTime(k)
            guard dt >= 0, dt < life else { continue }
            let c0 = center(sl.pos, cell: cell)
            let u = CGFloat(dt / life)
            let arc = CGFloat(sin(Double(u) * .pi))
            let rise: CGFloat = 2.6 * u - 1.6 * u * u + 0.6 * arc
            let y: CGFloat = c0.y - cell * rise
            let s: CGFloat = cell * (0.9 + 0.3 * arc)
            // Woken sleepers fly off as their painted sprite (the vector bug read as "code art", Igor build 103).
            let r = CGRect(x: c0.x - s / 2, y: y - s / 2, width: s, height: s)
            let w = BugSprites.walkPose(dt, fps: 12)
            if let sid = BugSprites.id(species: sl.species, skin: nil),
               BugSprites.draw(ctx, id: sid, pose: w.pose, in: r, flip: c0.x > cell * 3, lift: w.lift,
                               opacity: Double(1 - u * u)) {
                continue
            }
            BugPainter.draw(ctx, in: r, species: sl.species, art: sl.species.defaultArt, legPhase: dt * 30,
                            golden: false, opacity: Double(1 - u * u))
        }
        for p in anim.crumbs {
            guard let k = anim.order[anim.before.index(p)] else { continue }
            let dt = t - anim.eatTime(k)
            guard dt >= 0, dt < life else { continue }
            let c0 = center(p, cell: cell)
            let u = CGFloat(dt / life)
            let d = cell * 0.5
            let rect = CGRect(x: c0.x - d / 2, y: c0.y - cell * 1.8 * u - d / 2, width: d, height: d)
            var c = ctx
            c.opacity = Double(1 - u)
            CanvasArt.drawCoin(c, in: rect)
        }
    }
}

// MARK: - Board view

/// Board in a gilded frame. Touch down on a cell previews the cells the selected bug would eat; releasing
/// plays the move on that cell; moving the finger off the cell cancels (nothing is eaten). For bee and
/// scarab a dashed outline marks a neighbour where the bug would eat more; the tap is never moved there.
/// Input is ignored while a move animates.
struct BoardView: View {
    @ObservedObject var controller: GameController
    @ObservedObject var session: GameSession
    @ObservedObject private var store = SaveStore.shared
    @State private var pressed: Pos?
    @State private var cancelled = false
    @State private var preview: Set<Int> = []
    @State private var better: Pos?
    @State private var hintPulse = false
    @State private var group: Set<Int> = []
    @State private var holdTask: Task<Void, Never>?
    /// Update 1.1: after 7 s without a touch, a soft glow on a good move (`GameSession.idleHint`); any touch hides it.
    @State private var idleHint: HintMove?
    @State private var touchTick = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    /// RC `idle_hint_delay_s` (10 s; at least 3).
    static var idleHintDelay: Double { max(3, Double(RemoteConfigService.shared.int(.idleHintDelaySec))) }

    /// Review round 13: RC switch + level gate (<= idle_hint_max_level, not hard / boss / daily), once per attempt.
    private var idleHintAllowed: Bool {
        let rc = RemoteConfigService.shared
        let n = session.level.id
        // Round 14: RC `juice_v11` false switches the whole "living game" off, the nudge included.
        return Hint.idleAllowed(enabled: rc.bool(.idleHintEnabled) && LiveJuice.idleHintOn, levelNumber: n,
                                maxLevel: rc.int(.idleHintMaxLevel),
                                hard: session.level.difficulty >= 1 || Economy.shared.isHardLevel(n, difficulty: session.level.difficulty),
                                boss: Economy.shared.isBossLevel(n), shownThisAttempt: session.idleHintShown)
    }

    /// A popup (buy prompt, more boosters, review ask), the rule tip or the undo pulse is up: no idle nudge
    /// (one pulsing element per screen), and its 7 s timer restarts once they are gone.
    private var idleHintBlocked: Bool {
        controller.buyPrompt != nil || controller.showMoreBoosters || controller.showReview
            || controller.ruleTip != nil || controller.undoPulse
    }
    /// Hold time before the whole piece under the finger is outlined (round 3, 10x10 readability).
    private static let groupHoldSeconds = 0.45

    var body: some View {
        GeometryReader { geo in
            let b = session.board
            // 10x10: minimal gilded frame so the cells get the full width.
            let wide = b.width >= 10
            let pad: CGFloat = wide ? 3 : 8
            let cell = floor(min((geo.size.width - 2 * pad) / CGFloat(max(1, b.width)),
                                 (geo.size.height - 2 * pad) / CGFloat(max(1, b.height))))
            let boardSize = CGSize(width: cell * CGFloat(b.width), height: cell * CGFloat(b.height))
            let anim = controller.anim
            let idleLife = !reduceMotion && session.phase == .playing
            // Pre-cropped, pre-decoded piece of the picture (GameController.prepareArt); dusty variant baked in.
            let piece = controller.artPiece
            // Audit Dec 11: the painting under the board at full saturation (no dusty-glass veil on the board).
            let dusty = controller.showDustyGlass && !BoardLook.fullSaturationUnderlay
            let snap = BoardSnapshot(board: b, pixels: controller.launch.pixels,
                                     colorBlind: store.state.settings.colorBlindMode, preview: preview,
                                     pressed: pressed.map { b.index($0) }, idleLife: idleLife,
                                     dusty: dusty, group: group,
                                     art: dusty ? (piece?.dusty ?? piece?.image) : piece?.image,
                                     artRegion: CGRect(x: 0, y: 0, width: 1, height: 1),
                                     artPreDusted: dusty && piece?.dusty != nil)
            let small = BoardRenderer.isolatedSmallCells(b, initial: session.level.grime.filter { $0 >= 0 }.count)

            ZStack(alignment: .topLeading) {
                // 60 fps while a move animates (capped: ProMotion ran it at 120), 15 fps while a press preview pulses.
                // Review 9: paused at rest (the 15 fps idle life redrew the whole board forever); the resting board is
                // one still frame, the breathing / sleeper life only plays while something on the board moves.
                let ghosts = controller.ghosts
                TimelineView(.animation(minimumInterval: anim == nil && ghosts.isEmpty ? 1.0 / 15 : 1.0 / 60,
                                        paused: anim == nil && ghosts.isEmpty && preview.isEmpty)) { timeline in
                    Canvas { ctx, size in
                        let t = anim.map { timeline.date.timeIntervalSince($0.start) } ?? 0
                        BoardRenderer.draw(ctx, size: size, snap: snap, anim: anim, t: t,
                                           idle: timeline.date.timeIntervalSinceReferenceDate)
                        // earlier bugs still running out (their cells are already eaten)
                        if !ghosts.isEmpty, b.width > 0, b.height > 0 {
                            let cell = min(size.width / CGFloat(b.width), size.height / CGFloat(b.height))
                            let area = CGSize(width: cell * CGFloat(b.width), height: cell * CGFloat(b.height))
                            for g in ghosts {
                                BoardRenderer.drawBug(ctx, anim: g, t: timeline.date.timeIntervalSince(g.start),
                                                      cell: cell, size: area)
                            }
                        }
                    }
                }
                .frame(width: boardSize.width, height: boardSize.height)

                // Tier flash (Glutton gold, Feast warm white)
                Rectangle()
                    .fill(controller.flashColor)
                    .opacity(controller.flashOpacity)
                    .frame(width: boardSize.width, height: boardSize.height)
                    .allowsHitTesting(false)

                if !small.isEmpty && anim == nil && idleHint == nil {
                    SmallGroupPulse(cells: small, cell: cell)
                        .frame(width: boardSize.width, height: boardSize.height)
                        .allowsHitTesting(false)
                }

                if let hint = controller.hintMove {
                    RoundedRectangle(cornerRadius: cell * 0.2, style: .continuous)
                        .strokeBorder(Theme.goldLight, lineWidth: 4)
                        .background(RoundedRectangle(cornerRadius: cell * 0.2).fill(Theme.goldLight.opacity(hintPulse ? 0.45 : 0.1)))
                        .frame(width: cell, height: cell)
                        .scaleEffect(hintPulse ? 1.12 : 0.95)
                        .position(x: (CGFloat(hint.pos.c) + 0.5) * cell, y: (CGFloat(hint.pos.r) + 0.5) * cell)
                        .allowsHitTesting(false)
                        // the hint frame may stay up for a long idle time: pulse only while visible and cool
                        .decorLoop(start: {
                            hintPulse = false
                            withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { hintPulse = true }
                        }, stop: { hintPulse = true })
                }

                // One pulse per screen: the idle nudge only when no paid hint / tutorial hand / popup / rule tip
                // / undo pulse is up. Its fade animation lives on this layer only (not on the whole board).
                ZStack {
                    if let h = idleHint, controller.hintMove == nil, controller.tutorialMove == nil, anim == nil,
                       controller.boosterMode == nil, !idleHintBlocked {
                        IdleHintGlow(cell: cell)
                            .position(x: (CGFloat(h.pos.c) + 0.5) * cell, y: (CGFloat(h.pos.r) + 0.5) * cell)
                            .transition(.opacity)
                    }
                }
                .frame(width: boardSize.width, height: boardSize.height)
                .allowsHitTesting(false)
                .animation(.easeInOut(duration: 0.35), value: idleHint)

                if let x = controller.xray, x.moves.count > 1 {
                    XRaySecondMark(cell: cell)
                        .position(x: (CGFloat(x.moves[1].pos.c) + 0.5) * cell, y: (CGFloat(x.moves[1].pos.r) + 0.5) * cell)
                        .allowsHitTesting(false)
                }

                if let mode = controller.boosterMode {
                    BoosterModeHighlight(mode: mode, cells: controller.modeCells, cell: cell, board: b)
                        .frame(width: boardSize.width, height: boardSize.height)
                        .allowsHitTesting(false)
                }

                if let bp = better, pressed != nil, !cancelled {
                    RoundedRectangle(cornerRadius: cell * 0.2, style: .continuous)
                        .strokeBorder(Theme.goldLight, style: StrokeStyle(lineWidth: max(2, cell * 0.08), dash: [cell * 0.16, cell * 0.12]))
                        .frame(width: cell, height: cell)
                        .position(x: (CGFloat(bp.c) + 0.5) * cell, y: (CGFloat(bp.r) + 0.5) * cell)
                        .allowsHitTesting(false)
                }

                if let move = controller.tutorialMove, anim == nil, session.phase == .playing {
                    TutorialHand()
                        .position(x: (CGFloat(move.pos.c) + 0.75) * cell, y: (CGFloat(move.pos.r) + 0.95) * cell)
                        .allowsHitTesting(false)
                }

                // Confetti of the Feast and of the reveal (may fly outside the board)
                ParticleLayer(field: controller.particles)
                    .frame(width: boardSize.width, height: boardSize.height)
            }
            .frame(width: boardSize.width, height: boardSize.height)
            .onReceive(NotificationCenter.default.publisher(for: TouchTracker.touchDown)) { _ in
                touchTick &+= 1
                if idleHint != nil { idleHint = nil }
            }
            .onChange(of: idleHintBlocked) { blocked in
                if blocked, idleHint != nil { idleHint = nil }
            }
            // The touch recognizer (idle hint reset, flight start) also from the board: the key window may not
            // exist yet when RewardFlightHost appears. `install` is idempotent.
            .onAppear { TouchTracker.install() }
            .onChange(of: scenePhase) { phase in
                if phase == .active { TouchTracker.install() }
            }
            // Round 14 (QA S2): `active` is part of the key. Going to the background cancels the sleeping task and
            // the return starts the full delay again; before, the timer kept counting in the background and the
            // nudge popped up the moment the player came back.
            .task(id: IdleKey(touch: touchTick, moves: session.moves, animating: anim != nil,
                              playing: session.phase == .playing, hint: controller.hintMove != nil,
                              blocked: idleHintBlocked, active: scenePhase == .active)) {
                guard scenePhase == .active else { return }
                guard session.phase == .playing, anim == nil, controller.hintMove == nil,
                      controller.tutorialMove == nil, !idleHintBlocked, !SnapshotMode.isActive,
                      idleHintAllowed else { return }
                do { try await Task.sleep(nanoseconds: UInt64(BoardView.idleHintDelay * 1_000_000_000)) } catch { return }
                guard !Task.isCancelled, session.phase == .playing, controller.anim == nil, controller.hintMove == nil,
                      controller.boosterMode == nil, !controller.showPause, !controller.showWin, !controller.showFail,
                      !idleHintBlocked
                else { return }
                idleHint = session.idleHint()
            }
            .onChange(of: controller.burst?.id) { _ in
                guard let burst = controller.burst else { return }
                spawn(burst, cell: cell, board: b)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { v in
                        guard cell > 0 else { return }
                        if controller.boosterMode != nil {
                            // Vacuum frame follows the finger; rainbow picks the colour under it.
                            let p = Pos(Int(floor(v.location.y / cell)), Int(floor(v.location.x / cell)))
                            controller.boosterTap(p)
                            return
                        }
                        if pressed == nil {
                            // Touch down: fix the cell and show what the bug would eat there.
                            guard !cancelled, session.phase == .playing else { return }
                            // floor, not Int(): Int() truncates -0.4 to 0 and would map a touch left of / above
                            // the board to the first column / row.
                            let p = Pos(Int(floor(v.startLocation.y / cell)), Int(floor(v.startLocation.x / cell)))
                            guard b.inBounds(p) else {
                                cancelled = true
                                return
                            }
                            pressed = p
                            preview = Set(session.preview(at: p).map { b.index($0) })
                            better = session.betterTap(at: p)
                            startHold(at: p, board: b)
                            return
                        }
                        // Dragging off the pressed cell (a quarter-cell margin) cancels the move.
                        if let p = pressed, !cancelled {
                            let zone = BoardRenderer.cellRect(p, cell: cell).insetBy(dx: -cell * 0.25, dy: -cell * 0.25)
                            if !zone.contains(v.location) {
                                cancelled = true
                                preview = []
                                better = nil
                                stopHold()
                                Haptics.shared.selection()
                            }
                        }
                    }
                    .onEnded { _ in
                        let p = pressed
                        let wasCancelled = cancelled
                        pressed = nil
                        cancelled = false
                        preview = []
                        better = nil
                        stopHold()
                        guard let p, !wasCancelled else { return }
                        controller.tap(p)
                    }
            )
            .padding(pad)
            .background(
                RoundedRectangle(cornerRadius: wide ? 6 : 10, style: .continuous)
                    .fill(Theme.goldFrameGradient)
                    .shadow(color: .black.opacity(0.5), radius: wide ? 6 : 10, x: 0, y: wide ? 3 : 6)
            )
            .overlay(
                RoundedRectangle(cornerRadius: wide ? 6 : 10, style: .continuous)
                    .strokeBorder(Theme.goldDark, lineWidth: wide ? 1.5 : 2)
            )
            .modifier(ShakeEffect(animatableData: controller.shake))
            .modifier(KickEffect(progress: controller.kick, shake: controller.kickShake, shakes: controller.kickShakes,
                                 zoom: controller.kickZoom))
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    /// Long press: after `groupHoldSeconds` the whole same-colour piece under the finger gets a dashed outline
    /// (so a big 10x10 piece can be read before choosing the bug). Released / cancelled: gone.
    private func startHold(at p: Pos, board b: Board) {
        holdTask?.cancel()
        guard b[p].grime != nil else { return }
        holdTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(BoardView.groupHoldSeconds * 1_000_000_000))
            guard !Task.isCancelled, pressed == p, !cancelled else { return }
            group = Set(Rules.group(board: b, containing: p).map { b.index($0) })
            Haptics.shared.selection()
        }
    }

    private func stopHold() {
        holdTask?.cancel()
        holdTask = nil
        if !group.isEmpty { group = [] }
    }

    /// Feast: 40 confetti from the bug's cell. Reveal: 120 squares in the colours of the fragment.
    private func spawn(_ burst: BoardBurst, cell: CGFloat, board b: Board) {
        let field = controller.particles
        switch burst.kind {
        case .feast:
            let c = BoardRenderer.center(burst.pos, cell: cell)
            field.confetti(at: c, count: 40, colors: [Theme.goldLight, Theme.accent, Theme.cream, Theme.coin, Theme.red],
                           speed: max(260, cell * 9), up: false, life: 1.1, size: max(5, cell * 0.2))
        case .reveal:
            let pixels = controller.launch.pixels
            let n = b.width * b.height
            guard n > 0 else { return }
            for k in 0..<120 {
                let i = Int(BoardRenderer.noise(k, 7, 13) * CGFloat(n)) % n
                let color = i < pixels.count ? pixels[i].color : Theme.goldLight
                field.confetti(at: BoardRenderer.center(b.pos(i), cell: cell), count: 1, colors: [color],
                               speed: max(300, cell * 11), up: true, life: 1.6, size: max(5, cell * 0.28),
                               delay: Double(k % 10) * 0.012)
            }
        }
    }
}

/// What restarts the idle timer of the board (RC `idle_hint_delay_s`). `active` = the scene is in the foreground:
/// the time spent in the background / under a system sheet never counts towards the nudge.
struct IdleKey: Equatable {
    let touch: Int
    let moves: Int
    let animating: Bool
    let playing: Bool
    let hint: Bool
    let blocked: Bool
    let active: Bool
}

/// Update 1.1 idle nudge: a soft golden glow breathing on one cell (no frame: the paid Magnifier hint keeps its
/// gold frame). One repeatForever opacity / scale loop gated by `decorLoop`; a still glow with Reduce Motion.
struct IdleHintGlow: View {
    let cell: CGFloat
    @State private var on = false

    var body: some View {
        RoundedRectangle(cornerRadius: cell * 0.22, style: .continuous)
            .fill(RadialGradient(colors: [Theme.goldLight.opacity(0.75), Theme.goldLight.opacity(0.15)],
                                 center: .center, startRadius: 0, endRadius: cell * 0.7))
            .frame(width: cell, height: cell)
            .opacity(on ? 0.85 : 0.3)
            .scaleEffect(on ? 1.06 : 0.96)
            .blendMode(.screen)
            .decorLoop(start: {
                on = false
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { on = true }
            }, stop: { on = true })
            .accessibilityHidden(true)
    }
}

/// Highlight on the last isolated small groups (<= 2 cells) once <= 15% of the grime is left, so they are not
/// missed on a big board. Round 14 (heat): it was a 30 fps TimelineView that rebuilt every cell view for as long as
/// the player was thinking in the endgame. Now a still highlight that pulses three times when it appears (the
/// view is rebuilt after every move, so each move wakes it once) and then rests. No pulse with Reduce Motion,
/// on a hot device / "Fewer effects" (`decorPaused`), in the background or in snapshot mode.
struct SmallGroupPulse: View {
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let cells: [Pos]
    let cell: CGFloat
    /// Rest state = lit. Starts dim only when the three pulses will play.
    @State private var lit = true

    /// Number of half-beats of the wake-up series: odd, so it ends on the lit rest state.
    static let halfBeats = 5

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(cells, id: \.self) { p in
                RoundedRectangle(cornerRadius: cell * 0.2, style: .continuous)
                    .strokeBorder(Theme.goldLight.opacity(0.95), lineWidth: max(2, cell * 0.08))
                    .background(RoundedRectangle(cornerRadius: cell * 0.2, style: .continuous)
                        .fill(Theme.goldLight.opacity(0.14)))
                    .frame(width: cell, height: cell)
                    .position(x: (CGFloat(p.c) + 0.5) * cell, y: (CGFloat(p.r) + 0.5) * cell)
            }
        }
        .opacity(lit ? 0.8 : 0.4)
        .onAppear {
            guard !reduceMotion, !decorPaused, scenePhase == .active, !SnapshotMode.isActive else { return }
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { lit = false }
            // Next run loop: the dim state is committed first, then one finite series back to the rest state.
            DispatchQueue.main.async {
                withAnimation(.easeInOut(duration: 0.6).repeatCount(Self.halfBeats, autoreverses: true)) { lit = true }
            }
        }
    }
}

// MARK: - Special cells 201+
// Level 201+ mechanics (docs/02-bugs-requirements.md 4.1 "Отрисовка"). Data comes only from Board.mech and the
// Board helpers; every state is shown as of time t of the move animation (displayCell), so the juice effects
// (pops, shards, slow-mo final bite) run underneath unchanged.
//   lock   dark padlock (60% of the cell) while its key has grime; opens in 250 ms when the key is cleared
//   key    gold key in the top-left corner (40%) while it has grime
//   resin  amber drop with a highlight in the lower half
//   arrow  white arrow head (50%) with a dark outline, 0 up / 1 right / 2 down / 3 left
//   mould  pale fuzzy fringe (6 dots, 45% opacity); hardening: white flash + layer-2 cracks after the bites
//   two-tone  tile split on the diagonal: top-left primary, bottom-right second colour, each half with its pattern
//   tunnel dark burrow (70%) with a teal / pink ring and the pair number, painting visible around it;
//          the bug dives into one hole and comes out of the other (BoardRenderer.drawBug)

extension BoardRenderer {

    static let tunnelRings: [Color] = [Color(red: 0.25, green: 0.78, blue: 0.75), Color(red: 0.93, green: 0.45, blue: 0.62)]
    static let resinAmber = Color(red: 0.85, green: 0.55, blue: 0.12)
    static let keyGold = Color(red: 0.92, green: 0.74, blue: 0.2)
    /// Padlock opening time after its key is cleared.
    static let unlockDuration: Double = 0.25

    /// Tunnel cell -> pair number (0, 1, ...), in flat-index order of the first cell of each pair.
    static func tunnelPairs(_ m: Mechanics) -> [Int: Int] {
        var out = [Int: Int]()
        var k = 0
        for i in 0..<m.tunnel.count where m.tunnel[i] > i {
            out[i] = k
            out[m.tunnel[i]] = k
            k += 1
        }
        return out
    }

    /// Locks, keys, resin, arrows, mould, two-tone cells and tunnels. Does nothing on levels 1-200 (mech == nil).
    static func drawSpecialCells201(_ ctx: GraphicsContext, board b: Board, anim: EatAnimation?, t: Double,
                                    cell: CGFloat, colorBlind: Bool = false, tiles: GrimeTiles.TileSet = .empty) {
        guard let m = b.mech else { return }
        let n = min(b.width * b.height, b.cells.count)
        let ink = Theme.ink
        let pairs = tunnelPairs(m)
        let lw = max(1, cell * 0.04)

        for i in 0..<n {
            let p = b.pos(i)
            let r = cellRect(p, cell: cell)
            let shown = displayCell(i, p: p, board: b, anim: anim, t: t)

            // Tunnel: burrow on a clean cell (the painting stays visible around it)
            if let k = pairs[i] {
                let d = r.insetBy(dx: r.width * 0.15, dy: r.height * 0.15)
                ctx.fill(Path(ellipseIn: d), with: .radialGradient(Gradient(colors: [Color.black, ink.opacity(0.8)]),
                                                                    center: CGPoint(x: d.midX, y: d.midY + d.height * 0.1),
                                                                    startRadius: 0, endRadius: d.width * 0.55))
                ctx.stroke(Path(ellipseIn: d), with: .color(tunnelRings[k % tunnelRings.count]),
                           lineWidth: max(1.5, cell * 0.08))
                ctx.draw(Text("\(k + 1)").font(.system(size: cell * 0.3, weight: .heavy)).foregroundColor(.white),
                         at: CGPoint(x: r.midX, y: r.midY))
                continue
            }
            guard shown.grime != nil, shown.special != .frame else { continue }
            let tile = r.insetBy(dx: 0.8, dy: 0.8)
            let tilePath = Path(roundedRect: tile, cornerRadius: r.width * 0.18)

            // Two-tone: bottom-right half in the second colour, with its own bevel and pattern
            if i < m.grime2.count, m.grime2[i] >= 0 {
                let g2 = m.grime2[i] % Theme.grimeColors.count
                var tri = Path()
                tri.move(to: CGPoint(x: tile.maxX, y: tile.minY))
                tri.addLine(to: CGPoint(x: tile.maxX, y: tile.maxY))
                tri.addLine(to: CGPoint(x: tile.minX, y: tile.maxY))
                tri.closeSubpath()
                var half = ctx
                half.clip(to: tilePath)
                half.clip(to: tri)
                if let painted = tiles.shading(g2, layers: shown.layers) {
                    // painted second colour (world space, the `_double` tile already carries the darker layer)
                    half.fill(Path(tile), with: painted)
                    half.fill(Path(tile), with: .linearGradient(Gradient(colors: [Color.white.opacity(0.1), Color.clear, Color.black.opacity(0.14)]),
                                                                startPoint: CGPoint(x: tile.midX, y: tile.minY),
                                                                endPoint: CGPoint(x: tile.midX, y: tile.maxY)))
                    if colorBlind {
                        drawPattern(half, rect: tile, index: g2, opacity: 0.62,
                                    ink: Theme.grimeIsLight[wrapping: g2])
                    }
                } else {
                    half.fill(Path(tile), with: .color(BoardLook.grimeColor(g2)))
                    half.fill(Path(tile), with: .linearGradient(Gradient(colors: [Color.white.opacity(0.18), Color.clear, Color.black.opacity(0.22)]),
                                                                startPoint: CGPoint(x: tile.midX, y: tile.minY),
                                                                endPoint: CGPoint(x: tile.midX, y: tile.maxY)))
                    drawPattern(half, rect: tile, index: g2, opacity: colorBlind ? 0.62 : 0.35,
                                ink: Theme.grimeIsLight[wrapping: g2])
                    if shown.layers >= 2 { half.fill(Path(tile), with: .color(Color.black.opacity(0.3))) }
                }
                var diag = Path()
                diag.move(to: CGPoint(x: tile.maxX, y: tile.minY))
                diag.addLine(to: CGPoint(x: tile.minX, y: tile.maxY))
                var dc = ctx
                dc.clip(to: tilePath)
                dc.stroke(diag, with: .color(Theme.cream.opacity(0.85)), lineWidth: max(1.2, cell * 0.05))
                dc.stroke(diag, with: .color(ink.opacity(0.55)), lineWidth: max(0.6, cell * 0.018))
            }

            // Mould: pale fuzzy fringe along the edge (6 dots, 45%)
            if i < m.mold.count, m.mold[i] {
                let s = cell * 0.17
                let spin = Double(noise(p.r, p.c, 7)) * 0.8
                for j in 0..<6 {
                    let a = Double(j) / 6 * 2 * Double.pi + spin
                    let x = r.midX + CGFloat(cos(a)) * r.width * 0.36
                    let y = r.midY + CGFloat(sin(a)) * r.height * 0.36
                    ctx.fill(Path(ellipseIn: CGRect(x: x - s / 2, y: y - s / 2, width: s, height: s)),
                             with: .color(Color.white.opacity(0.45)))
                }
                // hardening: short white flash once the bites are done (cracks come from layers == 2)
                if let anim, anim.hardened.contains(i) {
                    let dt = t - anim.eatDone
                    if dt >= 0 && dt < 0.3 {
                        var c = ctx
                        c.opacity = 0.75 * (1 - dt / 0.3)
                        c.fill(tilePath, with: .color(Color.white))
                    }
                }
            }

            // Resin: amber drop with a highlight in the lower half
            if i < m.resin.count, m.resin[i] {
                if let resin = tiles.resin {
                    GrimeTiles.drawResinBand(ctx, shading: resin, tilePath: tilePath, tile: tile, p: p)
                }
                let d = CGRect(x: r.midX - cell * 0.15, y: r.midY + cell * 0.0, width: cell * 0.3, height: cell * 0.38)
                var drop = Path()
                drop.move(to: CGPoint(x: d.midX, y: d.minY))
                drop.addQuadCurve(to: CGPoint(x: d.maxX, y: d.maxY - d.width * 0.5), control: CGPoint(x: d.maxX, y: d.minY + d.height * 0.35))
                drop.addArc(center: CGPoint(x: d.midX, y: d.maxY - d.width * 0.5), radius: d.width * 0.5,
                            startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
                drop.addQuadCurve(to: CGPoint(x: d.midX, y: d.minY), control: CGPoint(x: d.minX, y: d.minY + d.height * 0.35))
                drop.closeSubpath()
                ctx.fill(drop, with: .color(resinAmber.opacity(0.95)))
                ctx.stroke(drop, with: .color(Color(red: 0.45, green: 0.25, blue: 0.05).opacity(0.8)), lineWidth: max(0.8, cell * 0.025))
                ctx.fill(Path(ellipseIn: CGRect(x: d.minX + d.width * 0.22, y: d.minY + d.height * 0.42,
                                                width: d.width * 0.24, height: d.height * 0.2)),
                         with: .color(Color.white.opacity(0.75)))
            }

            // Arrow: white arrow head (50%) with a dark outline, 0 up, 1 right, 2 down, 3 left
            if i < m.arrow.count, (0...3).contains(m.arrow[i]) {
                let h = cell * 0.25
                let pts: [CGPoint] = [CGPoint(x: 0, y: -h), CGPoint(x: h, y: h * 0.75),
                                      CGPoint(x: 0, y: h * 0.35), CGPoint(x: -h, y: h * 0.75)]
                let ang = CGFloat(m.arrow[i]) * .pi / 2
                var tri = Path()
                for (j, q) in pts.enumerated() {
                    let x = r.midX + q.x * cos(ang) - q.y * sin(ang)
                    let y = r.midY + q.x * sin(ang) + q.y * cos(ang)
                    if j == 0 { tri.move(to: CGPoint(x: x, y: y)) } else { tri.addLine(to: CGPoint(x: x, y: y)) }
                }
                tri.closeSubpath()
                ctx.fill(tri, with: .color(.white))
                ctx.stroke(tri, with: .color(ink), style: StrokeStyle(lineWidth: max(1, cell * 0.045), lineJoin: .round))
            }

            // Key: gold key in the top-left corner (40%) while it has grime
            if b.isKey(i) {
                drawKey(ctx, origin: CGPoint(x: r.minX + cell * 0.05, y: r.minY + cell * 0.05), size: cell * 0.4)
            }

            // Lock: padlock while its key (as displayed now) still has grime; opens when the key is cleared
            if i < m.lockKey.count, m.lockKey[i] >= 0, m.lockKey[i] < n {
                let k = m.lockKey[i]
                let keyShown = displayCell(k, p: b.pos(k), board: b, anim: anim, t: t)
                if keyShown.grime != nil {
                    drawPadlock(ctx, rect: r, open: 0)
                } else if let anim, let ko = anim.order[k], anim.before.cells[k].grime != nil {
                    let u = (t - anim.eatTime(ko)) / unlockDuration
                    if u >= 0 && u < 1 { drawPadlock(ctx, rect: r, open: u) }
                }
            }
        }
    }

    /// Padlock 60% of the cell. `open` 0 = shut; 0...1 = shackle swings open, the lock fades and grows.
    static func drawPadlock(_ ctx: GraphicsContext, rect r: CGRect, open: Double) {
        let u = CGFloat(Juice.clamp01(open))
        var c = ctx
        c.opacity = Double(1 - u * u)
        let s = r.width * 0.6 * (1 + 0.2 * u)
        let body = CGRect(x: r.midX - s * 0.42, y: r.midY - s * 0.05, width: s * 0.84, height: s * 0.55)
        // shackle: rotates up-left around its left foot while opening
        var shackle = Path()
        shackle.addArc(center: CGPoint(x: 0, y: 0), radius: s * 0.26, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        shackle.addLine(to: CGPoint(x: s * 0.26, y: s * 0.08))
        shackle.move(to: CGPoint(x: -s * 0.26, y: 0))
        shackle.addLine(to: CGPoint(x: -s * 0.26, y: s * 0.08))
        var sc = c
        sc.translateBy(x: r.midX - s * 0.26, y: body.minY - s * 0.1 * u)
        sc.rotate(by: .degrees(Double(-35 * u)))
        sc.translateBy(x: s * 0.26, y: 0)
        sc.stroke(shackle, with: .color(Color(white: 0.75)), style: StrokeStyle(lineWidth: max(1.5, s * 0.11), lineCap: .round))
        sc.stroke(shackle, with: .color(Theme.ink), style: StrokeStyle(lineWidth: max(0.8, s * 0.04), lineCap: .round))
        c.fill(Path(roundedRect: body, cornerRadius: s * 0.1), with: .linearGradient(
            Gradient(colors: [Color(white: 0.35), Theme.ink]),
            startPoint: CGPoint(x: body.midX, y: body.minY), endPoint: CGPoint(x: body.midX, y: body.maxY)))
        c.stroke(Path(roundedRect: body, cornerRadius: s * 0.1), with: .color(Theme.goldDark), lineWidth: max(0.8, s * 0.04))
        let hole = CGRect(x: body.midX - s * 0.06, y: body.midY - s * 0.1, width: s * 0.12, height: s * 0.12)
        c.fill(Path(ellipseIn: hole), with: .color(Theme.goldLight))
        c.fill(Path(CGRect(x: body.midX - s * 0.025, y: hole.midY, width: s * 0.05, height: s * 0.14)), with: .color(Theme.goldLight))
    }

    /// Small gold key: ring top-left, shaft to the bottom-right with two teeth.
    static func drawKey(_ ctx: GraphicsContext, origin o: CGPoint, size s: CGFloat) {
        let w = max(1.5, s * 0.14)
        var outline = Path()
        outline.addEllipse(in: CGRect(x: o.x, y: o.y, width: s * 0.42, height: s * 0.42))
        var shaft = Path()
        shaft.move(to: CGPoint(x: o.x + s * 0.36, y: o.y + s * 0.36))
        shaft.addLine(to: CGPoint(x: o.x + s * 0.95, y: o.y + s * 0.95))
        shaft.move(to: CGPoint(x: o.x + s * 0.72, y: o.y + s * 0.72))
        shaft.addLine(to: CGPoint(x: o.x + s * 0.86, y: o.y + s * 0.58))
        shaft.move(to: CGPoint(x: o.x + s * 0.86, y: o.y + s * 0.86))
        shaft.addLine(to: CGPoint(x: o.x + s * 0.98, y: o.y + s * 0.74))
        for (path, width) in [(outline, w), (shaft, w)] {
            ctx.stroke(path, with: .color(Theme.ink.opacity(0.8)), style: StrokeStyle(lineWidth: width + 1.5, lineCap: .round))
            ctx.stroke(path, with: .color(keyGold), style: StrokeStyle(lineWidth: width, lineCap: .round))
        }
    }

    /// Tunnel hop between two consecutive eaten cells: the entry and exit holes when the ray went through a
    /// tunnel (cell a -> hole A, hole B -> cell b, same direction on both sides), else nil.
    static func tunnelHop(_ a: Pos, _ b: Pos, board: Board) -> (entry: Pos, exit: Pos)? {
        guard let m = board.mech, max(abs(a.r - b.r), abs(a.c - b.c)) > 1 else { return nil }
        for dr in -1...1 {
            for dc in -1...1 where dr != 0 || dc != 0 {
                let e = Pos(a.r + dr, a.c + dc)
                guard board.inBounds(e) else { continue }
                let ei = board.index(e)
                guard ei < m.tunnel.count, m.tunnel[ei] >= 0 else { continue }
                let x = board.pos(m.tunnel[ei])
                if x.r + dr == b.r && x.c + dc == b.c { return (e, x) }
            }
        }
        return nil
    }
}
