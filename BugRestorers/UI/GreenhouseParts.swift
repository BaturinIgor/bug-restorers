//
//  GreenhouseParts.swift
//  UI
//
//  Pieces of the greenhouse screen (GreenhouseView.swift): the home medallion, a pot with its plant drawn
//  through 4 stages (painted `gh_<plant>_<stage>` when present, a gradient flower otherwise), the watering can,
//  the visiting bug, flying petals. Every animation runs only while it is visible and stops on Reduce Motion;
//  the gentle sway is a repeatForever rotation (no timeline).
//

import SwiftUI

// MARK: - Home entry

/// Medallion on the home museum's right rail: opens the greenhouse (full screen), "!" when something waits.
struct GreenhouseSlot: View {
    @ObservedObject private var gh = Greenhouse.shared
    @ObservedObject private var economy = Economy.shared
    @State private var open = false

    var body: some View {
        if gh.isUnlocked {
            HomeMedallion(art: UIKitArt.has("med_greenhouse") ? "med_greenhouse" : "med_album", symbol: "leaf.fill",
                          caption: L("gh.title"), badge: gh.hasAction ? .count(max(1, gh.readyCount)) : .none,
                          wobble: gh.readyCount > 0) {
                open = true
                Analytics.log(name: "greenhouse_open", params: ["ready": gh.readyCount])
                Analytics.screen("greenhouse")
            }
            .accessibilityLabel(Text(L("gh.title")))
            .fullScreenCover(isPresented: $open) { GreenhouseView() }
        } else if gh.isTeaserVisible {
            HomeMedallion(art: UIKitArt.has("med_greenhouse") ? "med_greenhouse" : "med_album", symbol: "leaf.fill",
                          caption: LF("gh.locked_short", gh.config.minLevel)) {
                SoundEngine.shared.play(.click)
            }
            .saturation(0.2)
            .accessibilityLabel(Text(LF("gh.locked", gh.config.minLevel)))
        }
    }
}

// MARK: - Plant drawing

/// The plant at `stage` 1...4 (0 = empty pot). Painted art wins; the fallback is a stem, leaves and a
/// gradient blossom that opens with the stage.
struct GHPlantArt: View {
    let plant: GreenhousePlant
    let stage: Int
    var size: CGFloat

    var body: some View {
        let art = plant.art(stage: stage)
        if UIKitArt.has(art) {
            KitImage(name: art).frame(width: size, height: size)
        } else {
            fallback.frame(width: size, height: size)
        }
    }

    private var fallback: some View {
        let open: CGFloat = [0, 0.0, 0.45, 0.8, 1.0][max(0, min(4, stage))]
        let stemH: CGFloat = size * [0, 0.25, 0.42, 0.52, 0.56][max(0, min(4, stage))]
        let petal = Color(hex: plant.petal)
        let center = Color(hex: plant.center)
        let petals = plant.tier >= 4 ? 8 : (plant.tier >= 2 ? 6 : 5)
        return ZStack(alignment: .bottom) {
            // stem
            Capsule()
                .fill(LinearGradient(colors: [Color(hex: "#8BCB5A"), Color(hex: "#3E7228")], startPoint: .top, endPoint: .bottom))
                .frame(width: max(3, size * 0.06), height: stemH)
            // leaves
            HStack(spacing: size * 0.02) {
                Ellipse().fill(LinearGradient(colors: [Color(hex: "#A6DB6E"), Color(hex: "#4C8C2E")], startPoint: .top, endPoint: .bottom))
                    .frame(width: size * 0.26, height: size * 0.12).rotationEffect(.degrees(-25))
                Ellipse().fill(LinearGradient(colors: [Color(hex: "#A6DB6E"), Color(hex: "#4C8C2E")], startPoint: .top, endPoint: .bottom))
                    .frame(width: size * 0.26, height: size * 0.12).rotationEffect(.degrees(25))
            }
            .offset(y: -stemH * 0.35)
            .scaleEffect(stage >= 1 ? 1 : 0.01)
            // blossom
            if stage >= 2 {
                ZStack {
                    ForEach(0..<petals, id: \.self) { i in
                        Ellipse()
                            .fill(LinearGradient(colors: [petal.opacity(0.95), petal], startPoint: .top, endPoint: .bottom))
                            .overlay(Ellipse().strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
                            .frame(width: size * 0.17, height: size * 0.3 * (0.5 + 0.5 * open))
                            .offset(y: -size * 0.12 * open)
                            .rotationEffect(.degrees(Double(i) * 360 / Double(petals)))
                    }
                    Circle()
                        .fill(RadialGradient(colors: [center.opacity(0.85), center], center: .topLeading, startRadius: 1, endRadius: size * 0.1))
                        .frame(width: size * 0.16, height: size * 0.16)
                    Circle().fill(Color.white.opacity(0.55)).frame(width: size * 0.05).offset(x: -size * 0.03, y: -size * 0.03)
                }
                .scaleEffect(0.55 + 0.45 * open)
                .offset(y: -stemH)
            }
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, size * 0.02)
    }
}

/// A clay pot (painted `gh_pot` / `gh_pot_ready` when present).
struct GHPot: View {
    var ready: Bool
    var size: CGFloat

    var body: some View {
        let name = ready && UIKitArt.has("gh_pot_ready") ? "gh_pot_ready" : "gh_pot"
        if UIKitArt.has(name) {
            KitImage(name: name).frame(width: size, height: size * 0.62)
        } else {
            ZStack(alignment: .top) {
                PotShape()
                    .fill(LinearGradient(colors: [Color(hex: "#E08A55"), Color(hex: "#B5552B"), Color(hex: "#83391C")],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(PotShape().stroke(Color(hex: "#5C2410").opacity(0.6), lineWidth: 1.2))
                RoundedRectangle(cornerRadius: size * 0.06)
                    .fill(LinearGradient(colors: [Color(hex: "#F0A06A"), Color(hex: "#C0622F")], startPoint: .top, endPoint: .bottom))
                    .frame(height: size * 0.16)
                    .overlay(RoundedRectangle(cornerRadius: size * 0.06).stroke(ready ? Theme.goldLight : Color(hex: "#5C2410").opacity(0.5),
                                                                                lineWidth: ready ? 2 : 1))
                Ellipse().fill(Color(hex: "#4A2C1A")).frame(width: size * 0.78, height: size * 0.08).offset(y: size * 0.03)
            }
            .frame(width: size, height: size * 0.62)
        }
    }
}

struct PotShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + r.width * 0.06, y: r.minY + r.height * 0.1))
        p.addLine(to: CGPoint(x: r.maxX - r.width * 0.06, y: r.minY + r.height * 0.1))
        p.addLine(to: CGPoint(x: r.maxX - r.width * 0.18, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.18, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// Gentle sway (repeatForever rotation around the pot) while `active`.
struct GHSway: ViewModifier {
    var active: Bool
    var seed: Int
    @State private var on = false

    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(on ? 3 : -3), anchor: .bottom)
            // stops off screen, under popups and when hot (heat audit, Dec 11)
            .decorLoop(enabled: active, start: start, stop: { on = false })
    }

    private func start() {
        let period = 2.2 + Double(seed % 5) * 0.25
        withAnimation(.easeInOut(duration: period).repeatForever(autoreverses: true).delay(Double(seed % 3) * 0.3)) { on = true }
    }
}

/// Sparkles twinkling over a ready plant (a slow pulse, only while ready).
struct GHReadySparkle: View {
    var size: CGFloat
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            ForEach(0..<4, id: \.self) { i in
                PaintedGlyph(systemName: "sparkle")
                    .font(.system(size: size * (i % 2 == 0 ? 0.16 : 0.11), weight: .bold))
                    .foregroundColor(Theme.goldLight)
                    .shadow(color: .white, radius: 3)
                    .offset(x: [-0.32, 0.3, -0.18, 0.36][i] * size, y: [-0.3, -0.36, 0.05, -0.05][i] * size)
                    .opacity(on ? (i % 2 == 0 ? 1 : 0.3) : (i % 2 == 0 ? 0.3 : 1))
                    .scaleEffect(on ? 1.1 : 0.8)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .decorLoop(start: {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { on = true }
        }, stop: { on = true })
    }
}

/// A small bug fluttering around a rare ready flower (tiers 4-5).
struct GHVisitorBug: View {
    var size: CGFloat
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if UIKitArt.has("gh_visitor_bug") {
                KitImage(name: "gh_visitor_bug")
            } else {
                ZStack {
                    Ellipse().fill(Color.white.opacity(0.75)).frame(width: size * 0.5, height: size * 0.36)
                        .offset(x: -size * 0.18, y: -size * 0.12).rotationEffect(.degrees(on ? -25 : 10))
                    Ellipse().fill(Color.white.opacity(0.75)).frame(width: size * 0.5, height: size * 0.36)
                        .offset(x: size * 0.18, y: -size * 0.12).rotationEffect(.degrees(on ? 25 : -10))
                    Ellipse().fill(LinearGradient(colors: [Color(hex: "#E2412F"), Color(hex: "#8C1C13")], startPoint: .top, endPoint: .bottom))
                        .frame(width: size * 0.42, height: size * 0.5)
                    Circle().fill(Color.black).frame(width: size * 0.2).offset(y: -size * 0.24)
                }
            }
        }
        .frame(width: size, height: size)
        .offset(x: on ? size * 0.5 : -size * 0.4, y: on ? -size * 0.25 : size * 0.1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .decorLoop(start: {
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { on = true }
        }, stop: { on = false })
    }
}

/// Watering can tilting over the pot with a few drops (played once, ~1.2 s).
struct GHWateringCan: View {
    var size: CGFloat
    @State private var tilt = false
    @State private var pour = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topLeading) {
            Group {
                if UIKitArt.has("gh_watering_can") {
                    KitImage(name: "gh_watering_can")
                } else {
                    Image(systemName: "drop.circle.fill")
                        .resizable()
                        .foregroundStyle(Color(hex: "#7FC4F2"), Color(hex: "#2B6CB0"))
                }
            }
            .frame(width: size, height: size)
            .rotationEffect(.degrees(tilt ? -30 : 0), anchor: .bottomTrailing)
            // Water falls from the rose of the tilted can (painted spout tip, about (-0.08, 0.97) x size)
            // down onto the plant as a loose stream of drops (build 103: a row of blue bars read as code art).
            if tilt {
                ForEach(0..<7, id: \.self) { i in
                    let dx = CGFloat([0, -3, 3, -1, 2, -4, 1][i])
                    Image(systemName: "drop.fill")
                        .font(.system(size: 7 + CGFloat(i % 3), weight: .bold))
                        .foregroundStyle(LinearGradient(colors: [Color(hex: "#DFF3FF"), Color(hex: "#5BB3EE")],
                                                        startPoint: .top, endPoint: .bottom))
                        .shadow(color: Color(hex: "#2B6CB0").opacity(0.35), radius: 0, y: 1)
                        .offset(x: -size * 0.08 + dx - 4, y: size * 0.9 + (pour ? size * 0.75 : 0))
                        .opacity(pour ? 0 : 1)
                        .animation(reduceMotion ? nil :
                                   .easeIn(duration: 0.55).delay(Double(i) * 0.08).repeatForever(autoreverses: false),
                                   value: pour)
                }
            }
        }
        .frame(width: size, height: size, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            withAnimation(.easeOut(duration: 0.3)) { tilt = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { pour = true }
        }
    }
}

/// Nectar / petal icon (painted `gh_icon_nectar` / `gh_icon_petal`, gradient fallback).
struct GHIcon: View {
    enum Kind { case nectar, petal }
    let kind: Kind
    var size: CGFloat = 22

    var body: some View {
        let name = kind == .nectar ? "gh_icon_nectar" : "gh_icon_petal"
        if UIKitArt.has(name) {
            KitImage(name: name).frame(width: size, height: size)
        } else if kind == .nectar {
            Image(systemName: "drop.fill")
                .resizable().scaledToFit()
                .foregroundStyle(LinearGradient(colors: [Color(hex: "#FFE08A"), Color(hex: "#F2A900")], startPoint: .top, endPoint: .bottom))
                .shadow(color: Color(hex: "#8A5A00").opacity(0.5), radius: 0, x: 0, y: 1)
                .frame(width: size * 0.8, height: size)
        } else {
            Ellipse()
                .fill(LinearGradient(colors: [Color(hex: "#FFC2DA"), Color(hex: "#E85C9A")], startPoint: .top, endPoint: .bottom))
                .overlay(Ellipse().stroke(Color.white.opacity(0.6), lineWidth: 1))
                .rotationEffect(.degrees(-30))
                .frame(width: size * 0.7, height: size)
        }
    }
}

/// Petals / nectar flying from a harvested plot to their counter (Canvas, 30 fps, paused when landed).
struct GHFlyingIcons: View {
    let from: CGPoint
    let to: CGPoint
    let count: Int
    let start: Date
    let color: Color
    @State private var finished = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: finished)) { tl in
            Canvas { ctx, _ in
                let t = tl.date.timeIntervalSince(start)
                for j in 0..<count {
                    let u = (t - Double(j) * 0.07) / 0.6
                    guard u >= 0, u < 1 else { continue }
                    let e = CGFloat(u * u * (3 - 2 * u))
                    let ctrl = CGPoint(x: (from.x + to.x) / 2 + CGFloat((j * 23) % 60 - 30), y: min(from.y, to.y) - 60)
                    let x = (1 - e) * (1 - e) * from.x + 2 * (1 - e) * e * ctrl.x + e * e * to.x
                    let y = (1 - e) * (1 - e) * from.y + 2 * (1 - e) * e * ctrl.y + e * e * to.y
                    let s: CGFloat = 14 * (1 - 0.3 * e)
                    var path = Path(ellipseIn: CGRect(x: -s * 0.35, y: -s / 2, width: s * 0.7, height: s))
                    path = path.applying(CGAffineTransform(rotationAngle: CGFloat(j) + e * 3).concatenating(CGAffineTransform(translationX: x, y: y)))
                    ctx.fill(path, with: .color(color))
                    ctx.stroke(path, with: .color(.white.opacity(0.7)), lineWidth: 1)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: start) {
            finished = false
            let left = start.addingTimeInterval(Double(max(0, count - 1)) * 0.07 + 0.65).timeIntervalSinceNow
            if left > 0 { try? await Task.sleep(nanoseconds: UInt64(left * 1_000_000_000)) }
            finished = true
        }
    }
}

/// Frames of the counters (for the flying petals' target).
struct GHFrameKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    func ghFrame(_ id: String) -> some View {
        background(GeometryReader { g in
            Color.clear.preference(key: GHFrameKey.self, value: [id: g.frame(in: .named("gh"))])
        })
    }
}
