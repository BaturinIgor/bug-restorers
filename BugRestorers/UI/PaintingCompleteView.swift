//
//  PaintingCompleteView.swift
//  UI
//
//  painting_complete: after the 4th fragment the whole painting is revealed with a golden
//  sweep, "Restoration complete", title / author / year / fact, Share and "To the gallery".
//  Game feel (docs/08-game-feel.md 5): the 4 fragments slide in from the corners (90 ms apart), the gold
//  frame draws itself around them and fills, a museum spotlight comes on, the "Restored" stamp slams
//  down (shake, dust ring, stamp haptic), a glint crosses the painting, fanfare + confetti, the fact
//  panel slides up and the Share button breathes with a glint. Reduce Motion: fades only.
//

import SwiftUI

struct PaintingCompleteView: View {
    let paintingId: String
    let onClose: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pieces = [false, false, false, false]
    @State private var frameTrim: CGFloat = 0
    @State private var frameFill = false
    @State private var spotlight = false
    @State private var stamped = false
    @State private var stampShake: CGFloat = 0
    @State private var dust = 0
    @State private var sweep: CGFloat = -1
    @State private var confetti = 0
    @State private var panelIn = false
    @State private var shareLive = false

    var body: some View {
        let p = PaintingStore.shared.painting(id: paintingId)
        ZStack {
            // Spotlight: the room darkens and a cone of light falls on the painting
            Color.black.opacity(spotlight ? 0.45 : 0)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            SpotlightCone()
                .opacity(spotlight ? 1 : 0)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            VStack(spacing: 16) {
                Spacer(minLength: 10)
                Text(L("complete.title"))
                    .font(Theme.heading(30))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(Theme.goldLight)
                    .shadow(color: Theme.accentDark, radius: 0, x: 0, y: 3)
                    .multilineTextAlignment(.center)

                assembling(p)
                    .frame(maxWidth: 300)
                    .overlay(alignment: .bottom) {
                        RestoredStamp(text: L("complete.stamp"))
                            .rotationEffect(.degrees(stamped ? -8 : -14))
                            .scaleEffect(stamped ? 1 : 2.4)
                            .opacity(stamped ? 1 : 0)
                            .offset(y: 18)
                            .allowsHitTesting(false)
                    }
                    .overlay(RingFlash(trigger: dust, color: Theme.cream).frame(width: 260, height: 260))
                    .overlay(SparkBurst(trigger: confetti, count: 100, speed: 520, confetti: true))
                    .modifier(ShakeEffect(amount: 6, shakes: 3, animatableData: stampShake))

                VStack(spacing: 6) {
                    Text(p.localizedTitle)
                        .font(Theme.heading(24))
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundColor(Theme.ink)
                        .multilineTextAlignment(.center)
                    Text("\(p.localizedAuthor), \(String(p.year))")
                        .font(Theme.font(16, .bold))
                        .foregroundColor(Theme.inkSoft)
                    Text(p.localizedFact)
                        .font(Theme.bodyFont)
                        .foregroundColor(Theme.ink)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                }
                .creamPanel()
                .padding(.horizontal, 20)
                .offset(y: panelIn || reduceMotion ? 0 : 80)
                .opacity(panelIn ? 1 : 0)

                HStack(spacing: 12) {
                    PrimaryButton(L("common.share"), systemImage: "square.and.arrow.up", kind: .gold, fullWidth: true) {
                        ShareRenderer.sharePainting(p)
                    }
                    .juicePulse(shareLive, amount: 0.06, period: 1.2)
                    .juiceGlint(shareLive, period: 2.5)
                    // v2: the painting goes to its hall in the museum (doc 10 2.2); the gallery lives in Collections.
                    PrimaryButton(L("complete.to_museum"), systemImage: "building.columns.fill", kind: .green, fullWidth: true) {
                        AppRouter.shared.homeTab = .museum
                        onClose()
                    }
                }
                .padding(.horizontal, 20)
                .opacity(panelIn ? 1 : 0)
                Button(L("common.close"), action: onClose)
                    .font(Theme.font(16, .bold))
                    .foregroundColor(Theme.textOnDarkSoft)
                Spacer(minLength: 10)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .museumBackground("bg_home")
        .onAppear {
            Analytics.screen("painting_complete")
            runTimeline()
        }
    }

    /// The four fragments sliding together inside a frame that draws itself.
    private func assembling(_ p: Painting) -> some View {
        let aspect = CGFloat(max(1, p.width)) / CGFloat(max(1, p.height))
        return ZStack {
            ForEach(0..<4, id: \.self) { k in
                PaintingThumb(painting: p)
                    .mask { QuadrantShape(index: k) }
                    .offset(x: pieces[k] || reduceMotion ? 0 : (k % 2 == 0 ? -60 : 60),
                            y: pieces[k] || reduceMotion ? 0 : (k / 2 == 0 ? -60 : 60))
                    .opacity(pieces[k] ? 1 : 0)
            }
        }
        .aspectRatio(aspect, contentMode: .fit)
        .overlay(
            GeometryReader { geo in
                LinearGradient(colors: [Color.white.opacity(0), Color.white.opacity(0.55), Color.white.opacity(0)],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: geo.size.width * 0.35)
                    .rotationEffect(.degrees(20))
                    .offset(x: sweep * geo.size.width * 1.2)
                    .blendMode(.screen)
            }
            .clipped()
            .allowsHitTesting(false)
        )
        .padding(16 * 0.35)
        .background(Theme.backgroundDeep.opacity(frameFill ? 1 : 0))
        .padding(16)
        .background(Theme.goldFrameGradient.opacity(frameFill ? 1 : 0))
        .overlay(Rectangle().trim(from: 0, to: frameTrim).stroke(Theme.goldLight, lineWidth: 4))
        .overlay(Rectangle().strokeBorder(Theme.goldDark, lineWidth: 2).opacity(frameFill ? 1 : 0))
        .overlay(Rectangle().inset(by: 14).strokeBorder(Theme.goldLight.opacity(0.7), lineWidth: 1.5).opacity(frameFill ? 1 : 0))
        .shadow(color: .black.opacity(frameFill ? 0.5 : 0), radius: 10, x: 0, y: 6)
    }

    private func runTimeline() {
        func at(_ t: Double, _ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + t, execute: f) }
        // 0-600 ms: fragments slide in from the corners
        for k in 0..<4 {
            at(0.09 * Double(k)) {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) { pieces[k] = true }
                SoundEngine.shared.play(.whoosh, volume: 0.3)
                Haptics.shared.light()
            }
        }
        // 600-1300 ms: the frame draws itself, then fills
        at(0.6) { withAnimation(.easeInOut(duration: 0.55)) { frameTrim = 1 } }
        at(1.15) { withAnimation(.easeOut(duration: 0.2)) { frameFill = true } }
        // 900 ms: spotlight
        at(0.9) { withAnimation(.easeInOut(duration: 0.5)) { spotlight = true } }
        // 1400 ms: stamp
        at(1.4) {
            withAnimation(.easeIn(duration: 0.18)) { stamped = true }
            at(0.18) {
                SoundEngine.shared.play(.stamp)
                Haptics.shared.play(.stamp)
                dust += 1
                if !reduceMotion { withAnimation(.linear(duration: 0.2)) { stampShake += 1 } }
            }
        }
        // 1600 ms: glint
        at(1.6) {
            SoundEngine.shared.play(.sparkle)
            withAnimation(.easeInOut(duration: 1.0)) { sweep = 1 }
        }
        // 1700 ms: fanfare + confetti
        at(1.7) {
            SoundEngine.shared.play(.fanfare)
            Haptics.shared.success()
            confetti += 1
        }
        // 1900 ms: fact panel; 2200 ms: share breathes
        at(1.9) { withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { panelIn = true } }
        at(2.2) { shareLive = true }
    }
}

/// One quadrant of the rect: 0 top-left, 1 top-right, 2 bottom-left, 3 bottom-right.
struct QuadrantShape: Shape {
    let index: Int

    func path(in rect: CGRect) -> Path {
        let w = rect.width / 2, h = rect.height / 2
        return Path(CGRect(x: rect.minX + CGFloat(index % 2) * w, y: rect.minY + CGFloat(index / 2) * h,
                           width: w + 0.5, height: h + 0.5))
    }
}

/// Soft cone of warm light from the top of the screen.
struct SpotlightCone: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            Path { p in
                p.move(to: CGPoint(x: w * 0.42, y: 0))
                p.addLine(to: CGPoint(x: w * 0.58, y: 0))
                p.addLine(to: CGPoint(x: w * 1.05, y: h * 0.62))
                p.addLine(to: CGPoint(x: -w * 0.05, y: h * 0.62))
                p.closeSubpath()
            }
            .fill(LinearGradient(colors: [Theme.goldLight.opacity(0.45), Theme.goldLight.opacity(0.12), Theme.goldLight.opacity(0)],
                                 startPoint: .top, endPoint: .bottom))
            .blur(radius: 18)
        }
    }
}
