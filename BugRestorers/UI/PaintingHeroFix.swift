//
//  PaintingHeroFix.swift
//  UI
//
//  Audit Dec 11, top-15 #1 and #11: the painting is the colourful hero everywhere.
//  - `PaintingGrimeVeil`: semi-transparent old varnish (warm film ~38 % + dust texture) over the painting in full
//    colour, instead of the grey/sepia copy; no image filters, so it costs one flat layer.
//  - `PaintingScaffoldArt` / `PaintingScaffold`: wooden scaffolding with a canvas drape over a fragment that is
//    not being restored yet (was a black block with a lock), drawn once in a static Canvas.
//  - `QuadrantsShape` / `WipeRemainderShape`: animatable masks for the grime (the fragment wiping clean).
//  - `WinWholePainting`: the win card shows the whole painting; the fragment just restored wipes clean left to
//    right, earlier ones are clean, the rest stay under grime and scaffolding (was a blurry crop of one quarter).
//  - `DrapedFrameSlot`: an empty hall slot is a gilded frame under a tied cloth, not a black square.
//  Painting space is never mirrored in RTL.
//

import SwiftUI

// MARK: - Grime

/// Old varnish and dust over a painting that keeps its colour underneath.
struct PaintingGrimeVeil: View {
    var strength: Double = 1

    var body: some View {
        ZStack {
            Color(hex: "#5E4426").opacity(0.38 * strength)
            if let dust = UIKitArt.image("tile_dust") {
                Image(uiImage: dust)
                    .resizable(resizingMode: .tile)
                    .blendMode(.multiply)
                    .opacity(0.42 * strength)
            }
            LinearGradient(colors: [Color(hex: "#F3E2BC").opacity(0.10 * strength), Color.black.opacity(0.14 * strength)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .allowsHitTesting(false)
    }
}

/// Quadrants (0 top-left, 1 top-right, 2 bottom-left, 3 bottom-right) of the rect; `wiping` keeps only the part
/// right of `wipe` (0...1 of its width), so animating `wipe` cleans that fragment left to right.
struct QuadrantsShape: Shape {
    var quadrants: [Int]
    var wiping: Int? = nil
    var wipe: CGFloat = 0

    var animatableData: CGFloat {
        get { wipe }
        set { wipe = newValue }
    }

    static func rect(_ k: Int, in rect: CGRect) -> CGRect {
        let w = rect.width / 2, h = rect.height / 2
        return CGRect(x: rect.minX + CGFloat(k % 2) * w, y: rect.minY + CGFloat(k / 2) * h, width: w, height: h)
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        for k in quadrants where k != wiping && k >= 0 && k < 4 {
            p.addRect(Self.rect(k, in: rect))
        }
        if let k = wiping, k >= 0, k < 4 {
            let r = Self.rect(k, in: rect)
            let done = max(0, min(1, wipe))
            if done < 1 {
                p.addRect(CGRect(x: r.minX + r.width * done, y: r.minY, width: r.width * (1 - done), height: r.height))
            }
        }
        return p
    }
}

/// The part of the rect right of `progress` (0...1): the grime still left during a left-to-right wipe.
struct WipeRemainderShape: Shape {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let p = max(0, min(1, progress))
        guard p < 1 else { return Path() }
        return Path(CGRect(x: rect.minX + rect.width * p, y: rect.minY, width: rect.width * (1 - p), height: rect.height))
    }
}

// MARK: - Scaffolding

/// Wooden scaffolding with a canvas drape, drawn into any rect (one fragment of a painting).
enum PaintingScaffoldArt {
    static func draw(_ ctx: GraphicsContext, in r: CGRect) {
        guard r.width > 6, r.height > 6 else { return }
        // Painted scaffold with a cloth drape (prompt 411), aspect-fit and centred in the fragment.
        if let cg = UIKitArt.image("ui_scaffold_quarter")?.cgImage, cg.width > 0, cg.height > 0 {
            let aspect = CGFloat(cg.width) / CGFloat(cg.height)
            let fw = min(r.width, r.height * aspect)
            let fh = fw / aspect
            let fit = CGRect(x: r.midX - fw / 2, y: r.midY - fh / 2, width: fw, height: fh)
            ctx.draw(Image(decorative: cg, scale: 1), in: fit)
            return
        }
        let w = r.width, h = r.height, u = min(w, h)
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + w * x, y: r.minY + h * y) }

        // Canvas drape hanging from the top edge on the right.
        var drape = Path()
        drape.move(to: pt(0.50, 0))
        drape.addLine(to: pt(1, 0))
        drape.addLine(to: pt(1, 0.66))
        drape.addQuadCurve(to: pt(0.80, 0.52), control: pt(0.93, 0.70))
        drape.addQuadCurve(to: pt(0.50, 0), control: pt(0.58, 0.30))
        drape.closeSubpath()
        var shadow = ctx
        shadow.translateBy(x: -u * 0.02, y: u * 0.025)
        shadow.fill(drape, with: .color(Color.black.opacity(0.28)))
        ctx.fill(drape, with: .linearGradient(Gradient(colors: [Color(hex: "#F4EAD2"), Color(hex: "#D3BC8F")]),
                                              startPoint: pt(0.6, 0), endPoint: pt(0.95, 0.62)))
        for (sx, ex, ey) in [(0.62, 0.70, 0.40), (0.74, 0.84, 0.54), (0.87, 0.95, 0.62)] as [(CGFloat, CGFloat, CGFloat)] {
            var fold = Path()
            fold.move(to: pt(sx, 0.01))
            fold.addQuadCurve(to: pt(ex, ey), control: pt(sx + 0.02, ey * 0.6))
            ctx.stroke(fold, with: .color(Color(hex: "#9C7F52").opacity(0.55)), lineWidth: max(1, u * 0.014))
        }
        ctx.stroke(drape, with: .color(Color(hex: "#8F724A").opacity(0.7)), lineWidth: max(0.8, u * 0.008))

        // Two poles.
        let pw = max(2.5, u * 0.045)
        for x in [0.17, 0.84] as [CGFloat] {
            let pole = CGRect(x: r.minX + w * x - pw / 2, y: r.minY, width: pw, height: h)
            ctx.fill(Path(pole), with: .color(Color(hex: "#7E5128")))
            ctx.fill(Path(CGRect(x: pole.minX, y: pole.minY, width: pw * 0.35, height: h)),
                     with: .color(Color(hex: "#C08A50").opacity(0.8)))
        }
        // Diagonal brace.
        var brace = Path()
        brace.move(to: pt(0.17, 0.48))
        brace.addLine(to: pt(0.84, 0.82))
        ctx.stroke(brace, with: .color(Color(hex: "#6E4520")), lineWidth: max(1.5, pw * 0.6))
        // Two planks with nails.
        let ph = max(3, u * 0.075)
        for y in [0.40, 0.80] as [CGFloat] {
            let plank = CGRect(x: r.minX + w * 0.05, y: r.minY + h * y, width: w * 0.9, height: ph)
            ctx.fill(Path(plank).offsetBy(dx: 0, dy: ph * 0.35), with: .color(Color.black.opacity(0.25)))
            ctx.fill(Path(plank), with: .linearGradient(Gradient(colors: [Color(hex: "#C9934F"), Color(hex: "#91602F")]),
                                                        startPoint: CGPoint(x: plank.midX, y: plank.minY),
                                                        endPoint: CGPoint(x: plank.midX, y: plank.maxY)))
            ctx.stroke(Path(plank), with: .color(Color(hex: "#5E3B1B")), lineWidth: max(0.8, u * 0.008))
            for x in [0.17, 0.84] as [CGFloat] {
                let d = max(1.5, ph * 0.28)
                ctx.fill(Path(ellipseIn: CGRect(x: r.minX + w * x - d / 2, y: plank.midY - d / 2, width: d, height: d)),
                         with: .color(Color(hex: "#3A2614")))
            }
        }
        // A paint pot on the lower plank.
        let pot = CGRect(x: r.minX + w * 0.30, y: r.minY + h * 0.80 - u * 0.13, width: u * 0.11, height: u * 0.13)
        ctx.fill(Path(roundedRect: pot, cornerRadius: u * 0.015), with: .color(Color(hex: "#5C6E86")))
        ctx.fill(Path(CGRect(x: pot.minX, y: pot.minY, width: pot.width, height: pot.height * 0.28)),
                 with: .color(Color(hex: "#D9A441")))
    }
}

/// Scaffolding over the given quadrants of a rect of this view's size.
struct PaintingScaffold: View {
    let quadrants: [Int]
    /// Where the painting sits inside this view (defaults to the whole view).
    var paintingRect: CGRect? = nil

    var body: some View {
        Canvas { ctx, size in
            let area = paintingRect ?? CGRect(origin: .zero, size: size)
            for q in quadrants where q >= 0 && q < 4 {
                let r = QuadrantsShape.rect(q, in: area).intersection(CGRect(origin: .zero, size: size))
                guard !r.isNull else { continue }
                var c = ctx
                c.clip(to: Path(r))
                PaintingScaffoldArt.draw(c, in: r.insetBy(dx: 2, dy: 2))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Win card

/// The whole painting on the win card: earlier fragments clean, the fragment just restored wiping clean left to right
/// (`wipe` 0 -> 1, animate it), the others under grime with scaffolding. A thin gold line marks the wipe edge.
struct WinWholePainting: View {
    let image: CGImage
    let doneBefore: Set<Int>
    let current: Int
    let wipe: CGFloat

    var body: some View {
        let later = (0..<4).filter { $0 != current && !doneBefore.contains($0) }
        GeometryReader { geo in
            let size = geo.size
            let cur = QuadrantsShape.rect(current, in: CGRect(origin: .zero, size: size))
            ZStack(alignment: .topLeading) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: size.width, height: size.height)
                PaintingGrimeVeil()
                    .frame(width: size.width, height: size.height)
                    .mask(QuadrantsShape(quadrants: later + [current], wiping: current, wipe: wipe))
                PaintingScaffold(quadrants: later)
                    .frame(width: size.width, height: size.height)
                // The fragment just restored: gold outline, and a bright edge while the grime wipes off.
                Rectangle()
                    .strokeBorder(Theme.goldLight, lineWidth: 2)
                    .frame(width: cur.width, height: cur.height)
                    .offset(x: cur.minX, y: cur.minY)
                    .shadow(color: Theme.goldLight.opacity(0.8), radius: 4)
                // Update 1.1: colour wave + sparkles over the fragment as it comes clean.
                RestoreWave(progress: wipe, sparkles: 8)
                    .frame(width: cur.width, height: cur.height)
                    .offset(x: cur.minX, y: cur.minY)
                SweepBand(progress: wipe, bandWidth: 8, color: Color(hex: "#FFF3B0"))
                    .frame(width: cur.width, height: cur.height)
                    .offset(x: cur.minX, y: cur.minY)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
        .allowsHitTesting(false)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// A bright vertical band at `progress` (0...1) of this view's width, visible only while it moves: an Animatable
/// view, so it follows the animated value frame by frame (a plain `.opacity(progress < 1 ...)` would only see
/// the final value).
struct SweepBand: View, Animatable {
    var progress: CGFloat
    var bandWidth: CGFloat
    var color: Color = .white
    var tilt: Double = 0

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        GeometryReader { geo in
            LinearGradient(colors: [color.opacity(0), color, color.opacity(0)], startPoint: .leading, endPoint: .trailing)
                .frame(width: bandWidth, height: geo.size.height * (tilt == 0 ? 1 : 1.5))
                .rotationEffect(.degrees(tilt))
                .position(x: geo.size.width * progress, y: geo.size.height / 2)
                .opacity(progress > 0.01 && progress < 0.99 ? 1 : 0)
                .blendMode(.screen)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Hall slot

/// A painting still to come in a hall: a gilded frame with a tied canvas cloth over it.
struct DrapedFrameSlot: View {
    let side: CGFloat

    var body: some View {
        if UIKitArt.has("ui_draped_frame") {
            // Painted gilded frame under a tied linen cloth (prompt 412).
            KitImage(name: "ui_draped_frame")
                .frame(width: side, height: side)
                .shadow(color: .black.opacity(0.4), radius: 3, y: 2)
                .accessibilityHidden(true)
        } else {
            drawnSlot
        }
    }

    private var drawnSlot: some View {
        Canvas { ctx, size in
            let r = CGRect(origin: .zero, size: size)
            let border = max(3, size.width * 0.08)
            // Gilded frame.
            ctx.fill(Path(r), with: .linearGradient(Gradient(colors: [Color(hex: "#F6D77A"), Color(hex: "#B07A22"), Color(hex: "#E9BE57")]),
                                                    startPoint: .zero, endPoint: CGPoint(x: r.maxX, y: r.maxY)))
            ctx.stroke(Path(r.insetBy(dx: 0.75, dy: 0.75)), with: .color(Color(hex: "#6E4A12")), lineWidth: 1.5)
            let inner = r.insetBy(dx: border, dy: border)
            ctx.fill(Path(inner), with: .color(Color(hex: "#3B2618")))
            // Cloth over the opening, gathered at a cord in the middle.
            var cloth = Path()
            cloth.move(to: CGPoint(x: inner.minX - 1, y: inner.minY - 1))
            cloth.addLine(to: CGPoint(x: inner.maxX + 1, y: inner.minY - 1))
            cloth.addQuadCurve(to: CGPoint(x: inner.maxX - inner.width * 0.06, y: inner.maxY),
                               control: CGPoint(x: inner.midX + inner.width * 0.12, y: inner.midY))
            cloth.addLine(to: CGPoint(x: inner.minX + inner.width * 0.06, y: inner.maxY))
            cloth.addQuadCurve(to: CGPoint(x: inner.minX - 1, y: inner.minY - 1),
                               control: CGPoint(x: inner.midX - inner.width * 0.12, y: inner.midY))
            cloth.closeSubpath()
            ctx.fill(cloth, with: .linearGradient(Gradient(colors: [Color(hex: "#F1E4C6"), Color(hex: "#C9AE7E")]),
                                                  startPoint: CGPoint(x: inner.midX, y: inner.minY),
                                                  endPoint: CGPoint(x: inner.midX, y: inner.maxY)))
            for k in [-0.22, 0, 0.22] as [CGFloat] {
                var fold = Path()
                fold.move(to: CGPoint(x: inner.midX + inner.width * k * 1.6, y: inner.minY))
                fold.addQuadCurve(to: CGPoint(x: inner.midX + inner.width * k * 1.4, y: inner.maxY),
                                  control: CGPoint(x: inner.midX + inner.width * k * 0.3, y: inner.midY))
                ctx.stroke(fold, with: .color(Color(hex: "#9C7F52").opacity(0.6)), lineWidth: max(1, size.width * 0.02))
            }
            // Red cord with a tassel.
            let cy = inner.midY
            var cord = Path()
            cord.move(to: CGPoint(x: inner.midX - inner.width * 0.16, y: cy))
            cord.addLine(to: CGPoint(x: inner.midX + inner.width * 0.16, y: cy))
            ctx.stroke(cord, with: .color(Color(hex: "#9E2A20")), lineWidth: max(2, size.width * 0.05))
            let knot = max(3, size.width * 0.09)
            ctx.fill(Path(ellipseIn: CGRect(x: inner.midX - knot / 2, y: cy - knot / 2, width: knot, height: knot)),
                     with: .color(Color(hex: "#C8402F")))
            ctx.fill(Path(CGRect(x: inner.midX - knot * 0.18, y: cy, width: knot * 0.36, height: knot * 1.4)),
                     with: .color(Color(hex: "#D9A441")))
        }
        .frame(width: side, height: side)
        .shadow(color: .black.opacity(0.4), radius: 3, y: 2)
        .accessibilityHidden(true)
    }
}

// MARK: - Restored plaque

/// Brass museum plaque: title, then "author, year".
struct PaintingPlaque: View {
    let title: String
    let subtitle: String
    var width: CGFloat

    var body: some View {
        VStack(spacing: 2) {
            Text(title)
                .font(Theme.heading(20))
                .foregroundColor(Color(hex: "#3B2410"))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
            Text(subtitle)
                .font(Theme.font(14, .heavy))
                .foregroundColor(Color(hex: "#5A3A18"))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .frame(width: width)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: "#F8E08E"), Color(hex: "#D7A641"), Color(hex: "#B9832A")],
                                     startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color(hex: "#7A5214"), lineWidth: 2))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).inset(by: 4)
            .strokeBorder(Color(hex: "#FFF1B8").opacity(0.7), lineWidth: 1))
        .overlay(alignment: .leading) { screw.padding(.leading, 8) }
        .overlay(alignment: .trailing) { screw.padding(.trailing, 8) }
        .shadow(color: .black.opacity(0.45), radius: 5, y: 3)
        .accessibilityElement(children: .combine)
    }

    private var screw: some View {
        Circle()
            .fill(RadialGradient(colors: [Color(hex: "#FFF1B8"), Color(hex: "#8A5C18")], center: UnitPoint(x: 0.35, y: 0.3),
                                 startRadius: 0, endRadius: 4))
            .frame(width: 6, height: 6)
    }
}
