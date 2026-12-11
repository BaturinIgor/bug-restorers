//
//  HomeMuseumFix.swift
//  UI
//
//  Review round 8 fixes for the home (museum) screen:
//  - the featured painting fills the frame opening (no black mat) and stays in full colour: unrestored fragments
//    are under a semi-transparent grime, the later ones with scaffolding (PaintingHeroFix), not flat blocks;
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

/// The featured painting, aspect-filled into `size` (the frame opening), always in full colour (audit Dec 11 #1).
/// Restored fragments are clean with a thin gold outline; the fragment the next level restores is under a light
/// semi-transparent grime with a dashed gold outline; the fragments after it are under the same grime with wooden
/// scaffolding and a canvas drape (was: a sepia copy and a black block with a lock).
struct HomeGrimyPainting: View {
    let painting: Painting
    let revealed: Set<Int>
    let size: CGSize
    /// The fragment the next level restores (nil: the first one not restored).
    var next: Int? = nil

    var body: some View {
        let aspect = CGFloat(max(1, painting.width)) / CGFloat(max(1, painting.height))
        let fill = Self.fillSize(aspect: aspect, in: size)
        let origin = CGPoint(x: (size.width - fill.width) / 2, y: (size.height - fill.height) / 2)
        let paintingRect = CGRect(origin: origin, size: fill)
        let dirty = (0..<4).filter { !revealed.contains($0) }
        let nextQ: Int? = next.flatMap { dirty.contains($0) ? $0 : nil } ?? dirty.first
        let later = dirty.filter { $0 != nextQ }
        ZStack {
            PaintingThumb(painting: painting, revealed: [0, 1, 2, 3])
                .frame(width: fill.width, height: fill.height)
                .position(x: size.width / 2, y: size.height / 2)
            if !dirty.isEmpty {
                PaintingGrimeVeil()
                    .frame(width: size.width, height: size.height)
                    .mask(
                        Canvas { ctx, _ in
                            for q in dirty {
                                ctx.fill(Path(Self.quadrant(q, origin: origin, fill: fill)), with: .color(.black))
                            }
                        }
                        .frame(width: size.width, height: size.height)
                    )
                PaintingScaffold(quadrants: later, paintingRect: paintingRect)
                    .frame(width: size.width, height: size.height)
                // Clean fragments: thin gold outline; the next one: dashed gold outline.
                Canvas { ctx, canvasSize in
                    let bounds = CGRect(origin: .zero, size: canvasSize)
                    for q in 0..<4 where revealed.contains(q) {
                        let r = Self.quadrant(q, origin: origin, fill: fill).intersection(bounds).insetBy(dx: 1, dy: 1)
                        guard !r.isNull else { continue }
                        ctx.stroke(Path(r), with: .color(Theme.goldLight.opacity(0.75)), lineWidth: 1.5)
                    }
                    if let q = nextQ {
                        let r = Self.quadrant(q, origin: origin, fill: fill).intersection(bounds).insetBy(dx: 2, dy: 2)
                        if !r.isNull {
                            ctx.stroke(Path(r), with: .color(Theme.goldLight),
                                       style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                        }
                    }
                }
                .frame(width: size.width, height: size.height)
                .allowsHitTesting(false)
            }
            // Warm gallery light from above.
            RadialGradient(colors: [Theme.goldLight.opacity(0.22), .clear],
                           center: UnitPoint(x: 0.5, y: 0.1), startRadius: 0, endRadius: max(size.width, size.height) * 0.8)
                .blendMode(.screen)
                .allowsHitTesting(false)
        }
        .frame(width: max(0, size.width), height: max(0, size.height))
        .clipped()
        // A painting is not mirrored in RTL: the fragment grid, the grime mask and the scaffolding stay in picture
        // order (review round 9: in Arabic the lock sat on a clean fragment).
        .environment(\.layoutDirection, .leftToRight)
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

/// Small engraved brass plate (museum label) for a short number such as the "3/4" restoration progress.
struct HomeBrassPlate: View {
    let text: String
    var height: CGFloat = 24

    var body: some View {
        Text(text)
            .font(Theme.display(max(12, height * 0.6)))
            .monospacedDigit()
            .foregroundColor(Color(hex: "#3E2410"))
            .shadow(color: Color.white.opacity(0.45), radius: 0, y: 1)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, height * 0.55)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: height * 0.22, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: "#F4DC97"), Color(hex: "#D4A94E"), Color(hex: "#A97A2C")],
                                         startPoint: .top, endPoint: .bottom))
            )
            .overlay(
                RoundedRectangle(cornerRadius: height * 0.22, style: .continuous)
                    .strokeBorder(Color(hex: "#6E4A1C"), lineWidth: 1.2)
            )
            .overlay(alignment: .leading) { rivet.padding(.leading, height * 0.2) }
            .overlay(alignment: .trailing) { rivet.padding(.trailing, height * 0.2) }
            .shadow(color: .black.opacity(0.45), radius: 3, y: 2)
            .fixedSize()
    }

    private var rivet: some View {
        Circle()
            .fill(RadialGradient(colors: [Color(hex: "#FFF1C2"), Color(hex: "#8A5E22")],
                                 center: UnitPoint(x: 0.35, y: 0.35), startRadius: 0, endRadius: height * 0.1))
            .frame(width: height * 0.16, height: height * 0.16)
    }
}

/// What a paid finish gives on top of the free ones (owner, build 76: "I see no reason why a player should pay"):
/// museum fame (+30 luxury / +60 premium, Museum.fameBonus) and a gold glint that stays on its patch in the hall.
struct MuseumDecorPerks: View {
    let variant: DecorVariant

    var body: some View {
        // Full-width chips under the variant row: never cut («+30 сла…» in build 93).
        let tint = variant == .premium ? Theme.purple : Theme.goldDark
        HStack(spacing: 8) {
            chip(icon("med_fame", fallback: "laurel.leading", tint: tint), LF("museum.decor_fame", Museum.fameBonus(variant)), tint)
            chip(icon("it_sparkle", fallback: "sparkle", tint: tint), L("museum.decor_glow"), tint)
            Spacer(minLength: 0)
        }
    }

    private func chip<I: View>(_ icon: I, _ text: String, _ tint: Color) -> some View {
        HStack(spacing: 4) {
            icon
            Text(text)
                .font(Theme.font(12, .heavy))
                .foregroundColor(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(Capsule().fill(tint.opacity(0.12)))
        .overlay(Capsule().strokeBorder(tint.opacity(0.35), lineWidth: 1))
    }

    @ViewBuilder private func icon(_ art: String, fallback: String, tint: Color) -> some View {
        if UIKitArt.has(art) {
            KitImage(name: art).frame(width: 16, height: 16)
        } else {
            PaintedGlyph(systemName: fallback).font(.system(size: 11, weight: .bold)).foregroundColor(tint)
        }
    }
}
