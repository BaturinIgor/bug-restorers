//
//  PaintingCompleteView.swift
//  UI
//
//  painting_complete: after the 4th fragment, a ~6.5 s directed celebration (audit Dec 11 #11, 1.5):
//   0.0 s  the whole painting appears, still under its old grime ("before");
//   0.5 s  before/after wipe: a gold edge sweeps left to right and the painting comes out in full colour;
//   1.9 s  the gilded frame slams down around it (shake, dust ring, stamp thump, haptic);
//   2.2 s  spotlight, fanfare, confetti, the "Restored" stamp;
//   2.7 s  brass plaque: title, author, year; a glint crosses the painting;
//   4.3 s  the painting's hall fades in behind and the painting flies to its spot on the wall, lands with a thud;
//   5.9 s  fact, Share and "To the museum" (Share breathes).
//  A tap anywhere skips to the end state. Reduce Motion: fades only, no flight. Snapshot mode: end state at once.
//  One-shot animations only (no TimelineView, nothing runs after the sequence except the Share pulse).
//

import SwiftUI

struct PaintingCompleteView: View {
    let paintingId: String
    let onClose: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var shown = false
    @State private var wipe: CGFloat = 0
    @State private var frameOn = false
    @State private var frameShake: CGFloat = 0
    @State private var dust = 0
    @State private var spotlight = false
    @State private var stamped = false
    @State private var confetti = 0
    @State private var plaqueIn = false
    @State private var sweep: CGFloat = 0
    @State private var hallIn = false
    @State private var hung = false
    @State private var landed = 0
    @State private var panelIn = false
    @State private var shareLive = false
    /// Reward chest (round 10): lid opens with a burst after the buttons come in.
    @State private var chestOpen = false
    @State private var chestBurst = 0
    /// Tapped to skip, or the sequence is over: pending steps do nothing.
    @State private var finished = false

    var body: some View {
        let p = PaintingStore.shared.painting(id: paintingId)
        GeometryReader { geo in
            let compact = geo.size.height < 720
            let stageW = min(geo.size.width - 40, compact ? 320 : 360)
            let stageH = stageW * (compact ? 0.68 : 0.92)
            ZStack {
                // Spotlight: the room darkens and a cone of light falls on the painting.
                Color.black.opacity(spotlight ? 0.45 : 0.25)
                    .ignoresSafeArea()
                SpotlightCone()
                    .opacity(spotlight ? 1 : 0)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)

                VStack(spacing: compact ? 8 : 12) {
                    Spacer(minLength: 4)
                    Text(L("complete.title"))
                        .font(Theme.heading(compact ? 26 : 30))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundColor(Theme.goldLight)
                        .shadow(color: Theme.accentDark, radius: 0, x: 0, y: 3)
                        .padding(.horizontal, 20)
                        .opacity(shown ? 1 : 0)

                    stage(p, width: stageW, height: stageH)

                    PaintingPlaque(title: p.localizedTitle, subtitle: "\(p.localizedAuthor), \(String(p.year))",
                                   width: min(stageW, 320))
                        .offset(y: plaqueIn || reduceMotion ? 0 : 40)
                        .opacity(plaqueIn ? 1 : 0)

                    rewardPanel(p, compact: compact)
                        .frame(maxWidth: 400)
                        .padding(.horizontal, 20)
                        .opacity(panelIn ? 1 : 0)
                        .offset(y: panelIn || reduceMotion ? 0 : 30)

                    // Balanced lines (review round 12: a dangling "на холсте." on its own line).
                    BalancedText(p.localizedFact, maxLines: compact ? 3 : 4)
                        .font(Theme.font(13, .bold))
                        .foregroundColor(Theme.ink)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.93)
                        .frame(maxWidth: 360)
                        .creamPanel(padding: 10)
                        .padding(.horizontal, 20)
                        .opacity(panelIn ? 1 : 0)
                        .offset(y: panelIn || reduceMotion ? 0 : 30)

                    HStack(spacing: 12) {
                        PrimaryButton(L("common.share"), kind: .gold, fullWidth: true, fontSize: 18) {
                            ShareRenderer.sharePainting(p)
                        }
                        .juicePulse(shareLive, amount: 0.05, period: 1.4)
                        // v2: the painting goes to its hall in the museum (doc 10 2.2); the gallery lives in Collections.
                        PrimaryButton(L("complete.to_museum"), art: "ic_museum", kind: .green, fullWidth: true, fontSize: 18) {
                            AppRouter.shared.homeTab = .museum
                            onClose()
                        }
                    }
                    .frame(maxWidth: 440)
                    .padding(.horizontal, 20)
                    .opacity(panelIn ? 1 : 0)
                    .allowsHitTesting(panelIn)

                    Button(L("common.close"), action: onClose)
                        .font(Theme.font(16, .bold))
                        .foregroundColor(Theme.textOnDarkSoft)
                        .frame(minHeight: 44)
                        .padding(.horizontal, 24)
                        .opacity(panelIn ? 1 : 0)
                        .allowsHitTesting(panelIn)
                    Spacer(minLength: 4)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            // Tap anywhere (outside the buttons) to skip to the end.
            .contentShape(Rectangle())
            .onTapGesture { skipToEnd() }
        }
        .museumBackground("bg_home")
        .onAppear {
            Analytics.screen("painting_complete")
            runTimeline()
        }
    }

    // MARK: Stage

    /// The painting on its own, then hung on the wall of its hall.
    private func stage(_ p: Painting, width w: CGFloat, height h: CGFloat) -> some View {
        let ratio = CGFloat(max(1, p.height)) / CGFloat(max(1, p.width))
        let border: CGFloat = 14
        let pw = min(w * 0.74, (h * 0.86 - border * 2) / max(0.01, ratio))
        let ph = pw * ratio
        let hungScale: CGFloat = 0.5
        let hungY = -h * 0.16
        let hallArt = "hall_\(p.hall)_restored"
        return ZStack {
            // The hall the painting goes to.
            ZStack {
                if let ui = UIKitArt.image(hallArt) ?? UIKitArt.image("bg_home") {
                    Image(uiImage: ui).resizable().interpolation(.medium).scaledToFill()
                } else {
                    Theme.backgroundDeep
                }
                LinearGradient(colors: [.clear, Color.black.opacity(0.35)], startPoint: .center, endPoint: .bottom)
            }
            .frame(width: w, height: h)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.goldDark, lineWidth: 2))
            .overlay(alignment: .bottom) { hallRibbon(p).padding(.bottom, 10) }
            .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
            .opacity(hallIn ? 1 : 0)

            // The spot on the wall (gold dashed outline) until the painting lands in it.
            RoundedRectangle(cornerRadius: 4)
                .strokeBorder(Theme.goldLight.opacity(0.9), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                .frame(width: (pw + border * 2) * hungScale + 8, height: (ph + border * 2) * hungScale + 8)
                .offset(y: hungY)
                .opacity(hallIn && !hung ? 1 : 0)
            RingFlash(trigger: landed, color: Theme.goldLight)
                .frame(width: pw * 0.8, height: pw * 0.8)
                .offset(y: hungY)
            SparkBurst(trigger: landed, count: 22, color: Theme.goldLight, speed: 160)
                .frame(width: 10, height: 10)
                .offset(y: hungY)

            framedPainting(p, width: pw, height: ph, border: border)
                .scaleEffect(hung ? hungScale : (shown || reduceMotion ? 1 : 0.88))
                .offset(y: hung ? hungY : 0)
                .opacity(shown ? 1 : 0)
        }
        .frame(width: w, height: h)
        .environment(\.layoutDirection, .leftToRight)
    }

    /// The painting with its grime wiping off, the gilded frame that slams around it, the stamp and a glint.
    private func framedPainting(_ p: Painting, width pw: CGFloat, height ph: CGFloat, border: CGFloat) -> some View {
        ZStack {
            PaintingThumb(painting: p)
                .frame(width: pw, height: ph)
            PaintingGrimeVeil(strength: 1.25)
                .frame(width: pw, height: ph)
                .mask(WipeRemainderShape(progress: wipe))
            // Update 1.1: colour wave + sparkles behind the wipe edge.
            RestoreWave(progress: wipe, sparkles: 16)
                .frame(width: pw, height: ph)
            // Bright edge of the wipe.
            SweepBand(progress: wipe, bandWidth: 12, color: Color(hex: "#FFF3B0"))
                .frame(width: pw, height: ph)
            // Glint across the clean painting.
            SweepBand(progress: sweep, bandWidth: pw * 0.3, color: Color.white.opacity(0.5), tilt: 20)
                .frame(width: pw, height: ph)
        }
        .frame(width: pw, height: ph)
        .clipped()
        .padding(border)
        .background(
            // Gilded frame: slams down from above (scale 1.35 -> 1).
            ZStack {
                Rectangle().fill(Theme.goldFrameGradient)
                Rectangle().strokeBorder(Theme.goldDark, lineWidth: 2)
                Rectangle().inset(by: border - 4).strokeBorder(Theme.goldLight.opacity(0.8), lineWidth: 1.5)
                Rectangle().inset(by: border - 1).strokeBorder(Color.black.opacity(0.35), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.5), radius: 10, x: 0, y: 6)
            .scaleEffect(frameOn || reduceMotion ? 1 : 1.35)
            .opacity(frameOn ? 1 : 0)
        )
        .overlay(alignment: UIKitArt.has("ribbon_restored") ? Alignment.bottom : Alignment.bottomTrailing) {
            // Painted «Restored» ribbon across the bottom rail of the frame (art 2026-12); the ink stamp fallback.
            if UIKitArt.has("ribbon_restored") {
                RestoredRibbon(text: L("complete.stamp"), width: min(300, pw + border * 2 + 24))
                    .rotationEffect(.degrees(stamped ? -3 : -9))
                    .scaleEffect(stamped || reduceMotion ? 1 : 2.2)
                    .opacity(stamped && !hung ? 1 : 0)
                    .offset(y: 22)
                    .allowsHitTesting(false)
            } else {
                RestoredStamp(text: L("complete.stamp"))
                    .scaleEffect(0.8)
                    .rotationEffect(.degrees(stamped ? -10 : -16))
                    .scaleEffect(stamped || reduceMotion ? 1 : 2.2)
                    .opacity(stamped && !hung ? 1 : 0)
                    .offset(x: 10, y: 14)
                    .allowsHitTesting(false)
            }
        }
        .overlay(RingFlash(trigger: dust, color: Theme.cream).frame(width: pw * 1.2, height: pw * 1.2))
        .overlay(SparkBurst(trigger: confetti, count: 80, speed: 480, confetti: true))
        .modifier(ShakeEffect(amount: 6, shakes: 3, animatableData: frameShake))
    }

    @ViewBuilder private func hallRibbon(_ p: Painting) -> some View {
        if let hall = p.hallKind {
            Text(L(hall.nameKey))
                .font(Theme.heading(15))
                .foregroundColor(Theme.goldLight)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 14)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.black.opacity(0.55)))
                .overlay(Capsule().strokeBorder(Theme.goldDark, lineWidth: 1.5))
                .padding(.horizontal, 16)
        }
    }

    // MARK: Timeline

    private func at(_ t: Double, _ f: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + t) {
            if !finished { f() }
        }
    }

    private func runTimeline() {
        if SnapshotMode.isActive {
            finalState()
            return
        }
        if reduceMotion {
            // Fades only: before -> after, frame, plaque, hall, buttons.
            withAnimation(.easeOut(duration: 0.3)) { shown = true }
            at(0.5) { withAnimation(.easeInOut(duration: 0.5)) { wipe = 1 } }
            at(1.1) {
                withAnimation(.easeOut(duration: 0.3)) { frameOn = true; stamped = true; spotlight = true }
                SoundEngine.shared.play(.stamp)
                Haptics.shared.play(.stamp)
                SoundEngine.shared.play(.fanfare)
            }
            at(1.6) { withAnimation(.easeOut(duration: 0.3)) { plaqueIn = true } }
            at(2.4) { withAnimation(.easeOut(duration: 0.4)) { hallIn = true; hung = true } }
            at(3.0) {
                withAnimation(.easeOut(duration: 0.3)) { panelIn = true; chestOpen = true }
                SoundEngine.shared.play(.coin)
                finished = true
            }
            return
        }
        // 0.0 s: the grimy painting appears.
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { shown = true }
        SoundEngine.shared.play(.whoosh, volume: 0.4)
        // 0.5 s: before/after wipe.
        at(0.5) {
            withAnimation(.easeInOut(duration: 1.3)) { wipe = 1 }
            SoundEngine.shared.play(.sparkle, volume: 0.6)
            Haptics.shared.light()
        }
        at(1.2) { Haptics.shared.light() }
        // 1.9 s: the gilded frame slams down.
        at(1.9) {
            withAnimation(.spring(response: 0.22, dampingFraction: 0.55)) { frameOn = true }
            at(0.12) {
                SoundEngine.shared.play(.stamp)
                Haptics.shared.play(.stamp)
                dust += 1
                withAnimation(.linear(duration: 0.22)) { frameShake += 1 }
            }
        }
        // 2.2 s: spotlight, fanfare, confetti, stamp.
        at(2.2) {
            withAnimation(.easeInOut(duration: 0.5)) { spotlight = true }
            SoundEngine.shared.play(.fanfare)
            Haptics.shared.success()
            confetti += 1
        }
        at(2.35) { withAnimation(.easeIn(duration: 0.16)) { stamped = true } }
        // 2.7 s: plaque; 3.0 s: glint.
        at(2.7) { withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { plaqueIn = true } }
        at(3.0) {
            SoundEngine.shared.play(.sparkle, volume: 0.5)
            withAnimation(.easeInOut(duration: 1.0)) { sweep = 1 }
        }
        // 4.3 s: the hall appears; 4.6 s: the painting flies to its spot.
        at(4.3) { withAnimation(.easeInOut(duration: 0.5)) { hallIn = true } }
        at(4.6) {
            SoundEngine.shared.play(.whoosh, volume: 0.5)
            withAnimation(.spring(response: 0.7, dampingFraction: 0.78)) { hung = true }
        }
        at(5.4) {
            SoundEngine.shared.play(.thud)
            Haptics.shared.medium()
            landed += 1
        }
        // 5.9 s: fact and buttons.
        at(5.9) { withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { panelIn = true } }
        at(6.3) { openChest() }
        at(6.4) {
            shareLive = true
            finished = true
        }
    }

    /// Tap: jump to the end state (painting hung, plaque, fact and buttons shown).
    private func skipToEnd() {
        guard !finished else { return }
        finished = true
        withAnimation(.easeOut(duration: 0.25)) { finalState() }
        if !reduceMotion {
            landed += 1
            chestBurst += 1
            SoundEngine.shared.play(.coin)
        }
    }

    private func finalState() {
        finished = true
        shown = true
        wipe = 1
        frameOn = true
        spotlight = true
        stamped = true
        plaqueIn = true
        sweep = 1
        hallIn = true
        hung = true
        panelIn = true
        chestOpen = true
        shareLive = !SnapshotMode.isActive
    }

    /// The chest pops open: bounce, ring, sparks, coin sound.
    private func openChest() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) { chestOpen = true }
        chestBurst += 1
        SoundEngine.shared.play(.coin)
        Haptics.shared.success()
    }

    // MARK: Reward

    @ViewBuilder private func rewardItems(_ reward: RewardBundle) -> some View {
        ForEach(reward.displayItems) { item in
            HStack(spacing: 3) {
                RewardIcon(item: item, size: 22)
                Text(item.amount)
                    .font(Theme.display(17))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
    }

    /// Museum fame of the painting, signed: "+30 славы".
    private var fameChip: some View {
        HStack(spacing: 3) {
            if UIKitArt.has("med_fame") {
                KitImage(name: "med_fame").frame(width: 24, height: 24)
            } else {
                PaintedGlyph(systemName: "star.circle.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(Theme.goldDark)
            }
            Text(LF("complete.fame_plus", MuseumFame.pointsPainting))
                .font(Theme.display(17))
                .foregroundColor(Theme.ink)
                .lineLimit(1)
                .fixedSize()
        }
    }

    /// Painting reward chest (granted in `Economy.recordPaintingFragment`), museum fame and the hall progress.
    private func rewardPanel(_ p: Painting, compact: Bool) -> some View {
        let reward = Economy.paintingReward(isMasterpiece: p.isMasterpiece)
        return HStack(spacing: 12) {
            ZStack {
                ShopGlow().frame(width: 84, height: 70).opacity(chestOpen ? 1 : 0)
                chestArt
                    .frame(width: compact ? 48 : 56, height: compact ? 48 : 56)
                    .scaleEffect(chestOpen ? 1 : 0.7)
                RingFlash(trigger: chestBurst, color: Theme.goldLight)
                    .frame(width: 80, height: 80)
                SparkBurst(trigger: chestBurst, count: 28, color: Theme.goldLight, speed: 190)
                    .frame(width: 10, height: 10)
            }
            .frame(width: compact ? 52 : 60, height: compact ? 52 : 60)
            VStack(alignment: .leading, spacing: 4) {
                Text(L("complete.reward"))
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(Theme.inkSoft)
                    .labelLines(L("complete.reward"), 1, minScale: 1)
                // Coins, booster (and the masterpiece pack) with the signed fame chip ("+30 славы", review r11);
                // on a narrow phone the fame chip drops to its own line instead of overflowing.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        rewardItems(reward)
                        fameChip
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 10) { rewardItems(reward) }
                        fameChip
                    }
                }
                .scaleEffect(chestOpen ? 1 : 0.6, anchor: .leading)
                .opacity(chestOpen ? 1 : 0)
                if let line = hallProgressLine(p) {
                    BalancedText(line, maxLines: 2)
                        .font(Theme.font(12, .bold))
                        .foregroundColor(Theme.inkSoft)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, compact ? 6 : 8)
        .glossyTile(.gold, cornerRadius: 16, highlight: chestOpen)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var chestArt: some View {
        let name = chestOpen ? "ui_chest_gold_open" : "ui_chest_gold"
        if UIKitArt.has(name) {
            KitImage(name: name)
        } else {
            PaintedGlyph(systemName: chestOpen ? "shippingbox" : "shippingbox.fill")
                .font(.system(size: 30, weight: .bold))
                .foregroundColor(Theme.goldDark)
        }
    }

    /// "Возрождение: 3/6 картин" (campaign halls only).
    private func hallProgressLine(_ p: Painting) -> String? {
        guard let hall = p.hallKind else { return nil }
        let all = PaintingStore.shared.paintings(in: hall)
        guard !all.isEmpty else { return nil }
        let done = all.filter { Economy.shared.isPaintingComplete($0.id) }.count
        if done >= all.count { return LF("complete.hall_done", L(hall.nameKey)) }
        return LF("complete.hall_progress", L(hall.nameKey), done, all.count)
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
