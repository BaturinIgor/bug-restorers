//
//  HomeMuseumFix.swift
//  UI
//
//  Review round 8 fixes for the home (museum) screen:
//  - the featured painting fills the frame opening (no black mat) and its unrestored fragments are the painting
//    itself under grime (desaturated, darkened, dust texture) with a small lock seal, not flat maroon blocks;
//  - the hall art runs under the HUD and the status bar (clip shape open at the top);
//  - the task button names what the stars buy (painted decor thumbnail + task title);
//  - a ribbon banner names the restored object when a hall patch is revealed.
//

import SwiftUI

/// Clips left, right and bottom like `.clipped()`, but lets the content draw above the top edge (the hall art under
/// the top bar and the status bar). `open == false` behaves exactly like `.clipped()`.
struct OpenTopClip: Shape {
    var open: Bool = true

    func path(in rect: CGRect) -> Path {
        guard open else { return Path(rect) }
        let extra: CGFloat = 2000
        return Path(CGRect(x: rect.minX, y: rect.minY - extra, width: rect.width, height: rect.height + extra))
    }
}

/// The featured painting, aspect-filled into `size` (the frame opening). Fragments (2x2 quadrants of the painting)
/// not in `revealed` show the same picture under old grime: grey, dark, a dust texture on top and a small gold lock
/// seal, so the player sees the painting waiting under the dirt instead of a flat coloured block.
struct HomeGrimyPainting: View {
    let painting: Painting
    let revealed: Set<Int>
    let size: CGSize

    var body: some View {
        let aspect = CGFloat(max(1, painting.width)) / CGFloat(max(1, painting.height))
        let fill = Self.fillSize(aspect: aspect, in: size)
        let origin = CGPoint(x: (size.width - fill.width) / 2, y: (size.height - fill.height) / 2)
        let dirty = (0..<4).filter { !revealed.contains($0) }
        ZStack {
            PaintingThumb(painting: painting, revealed: [0, 1, 2, 3])
                .frame(width: fill.width, height: fill.height)
                .position(x: size.width / 2, y: size.height / 2)
            if !dirty.isEmpty {
                grime(fill: fill)
                    .mask(
                        Canvas { ctx, _ in
                            for q in dirty {
                                ctx.fill(Path(Self.quadrant(q, origin: origin, fill: fill)), with: .color(.black))
                            }
                        }
                        .frame(width: size.width, height: size.height)
                    )
                ForEach(dirty, id: \.self) { q in
                    let r = Self.quadrant(q, origin: origin, fill: fill)
                        .intersection(CGRect(origin: .zero, size: size))
                    if !r.isNull, r.width > 8, r.height > 8 {
                        seal(side: min(r.width, r.height))
                            .position(x: r.midX, y: r.midY)
                    }
                }
                // Thin seams between the clean and the dirty parts.
                Canvas { ctx, _ in
                    for q in dirty {
                        ctx.stroke(Path(Self.quadrant(q, origin: origin, fill: fill)),
                                   with: .color(Theme.goldLight.opacity(0.28)), lineWidth: 1)
                    }
                }
                .frame(width: size.width, height: size.height)
                .allowsHitTesting(false)
            }
            // Warm gallery light from above.
            RadialGradient(colors: [Theme.goldLight.opacity(0.18), .clear],
                           center: UnitPoint(x: 0.5, y: 0.1), startRadius: 0, endRadius: max(size.width, size.height) * 0.8)
                .blendMode(.screen)
                .allowsHitTesting(false)
        }
        .frame(width: max(0, size.width), height: max(0, size.height))
        .clipped()
    }

    @ViewBuilder private func grime(fill: CGSize) -> some View {
        ZStack {
            PaintingThumb(painting: painting, revealed: [0, 1, 2, 3])
                .frame(width: fill.width, height: fill.height)
                .saturation(0.12)
                .brightness(-0.16)
                .blur(radius: 1.2)
                .position(x: size.width / 2, y: size.height / 2)
            // Old varnish: warm brown multiply.
            Color(hex: "#6B4A2A").opacity(0.55).blendMode(.multiply)
            if let dust = UIKitArt.image("tile_dust") {
                Image(uiImage: dust).resizable(resizingMode: .tile)
                    .blendMode(.multiply)
                    .opacity(0.85)
            }
            LinearGradient(colors: [Color.white.opacity(0.10), Color.black.opacity(0.28)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .allowsHitTesting(false)
    }

    @ViewBuilder private func seal(side: CGFloat) -> some View {
        let d = max(18, min(40, side * 0.34))
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Theme.goldLight.opacity(0.55), .clear], center: .center,
                                     startRadius: 0, endRadius: d * 0.9))
                .frame(width: d * 1.8, height: d * 1.8)
            Circle()
                .fill(Color.black.opacity(0.45))
                .overlay(Circle().strokeBorder(Theme.goldLight.opacity(0.8), lineWidth: 1.2))
                .frame(width: d, height: d)
            if UIKitArt.has("it_icon_lock") {
                KitImage(name: "it_icon_lock").frame(width: d * 0.66, height: d * 0.66)
            } else {
                Text("?")
                    .font(Theme.display(d * 0.6))
                    .foregroundColor(Theme.goldLight)
            }
        }
        .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    static func fillSize(aspect: CGFloat, in size: CGSize) -> CGSize {
        guard size.width > 0, size.height > 0 else { return .zero }
        if size.width / size.height > aspect {
            return CGSize(width: size.width, height: size.width / aspect)
        }
        return CGSize(width: size.height * aspect, height: size.height)
    }

    static func quadrant(_ q: Int, origin: CGPoint, fill: CGSize) -> CGRect {
        CGRect(x: origin.x + CGFloat(q % 2) * fill.width / 2, y: origin.y + CGFloat(q / 2) * fill.height / 2,
               width: fill.width / 2, height: fill.height / 2)
    }
}

/// Painted item the task places (bench, lamp, floor...), small, for the task button / sheet. Nil without art.
struct MuseumTaskThumb: View {
    let template: String
    var size: CGFloat = 28

    var body: some View {
        if let art = DecorPainter.artName(template: template), UIKitArt.has(art) {
            KitImage(name: art)
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.35), radius: 1, y: 1)
                .accessibilityHidden(true)
        } else if UIKitArt.has("medal_brush") {
            KitImage(name: "medal_brush")
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }
}

/// What the home shows when a hall patch is revealed: "Hooray!" ribbon, the restored object's art and name, and the
/// hall progress, with sparkles.
struct MuseumRestoredInfo: Equatable {
    let title: String
    let template: String
    let progress: String
    let stamp: Date
}

struct MuseumRestoredBanner: View {
    let info: MuseumRestoredInfo
    @State private var burst = 0
    @State private var shown = false

    var body: some View {
        VStack(spacing: 6) {
            KitRibbon(title: L("museum.room_hooray"), fontSize: 22)
            HStack(spacing: 10) {
                ZStack(alignment: .bottomTrailing) {
                    MuseumTaskThumb(template: info.template, size: 54)
                    if UIKitArt.has("ic_check") {
                        KitImage(name: "ic_check").frame(width: 22, height: 22).offset(x: 6, y: 4)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(info.title)
                        .font(Theme.heading(20))
                        .foregroundColor(Theme.goldLight)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(info.progress)
                        .font(Theme.font(13, .heavy))
                        .foregroundColor(Theme.cream)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: 320)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(LinearGradient(colors: [Color(hex: "#5A3A22"), Color(hex: "#2E1C10")], startPoint: .top, endPoint: .bottom)).opacity(0.94))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 2))
        }
        .overlay(SparkBurst(trigger: burst, count: 22, color: Theme.goldLight, speed: 180))
        .shadow(color: .black.opacity(0.5), radius: 10, y: 4)
        .scaleEffect(shown ? 1 : 0.6)
        .opacity(shown ? 1 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { shown = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { burst += 1 }
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }
}
