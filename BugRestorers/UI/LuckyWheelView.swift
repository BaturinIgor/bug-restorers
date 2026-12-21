//
//  LuckyWheelView.swift
//  UI
//
//  Lucky wheel (GameCore/Treats.swift): painted disc + pointer + stand (art 200-201, Resources/UIArt),
//  8 prize icons drawn on the sectors. One free spin a day, then RC `ad_spins` spins for a rewarded video.
//  Feel: wind-up back-swing, ~4 s ease-out spin, a tick + pointer flick + light haptic on every sector edge
//  (scheduled from the easing curve: no per-frame work), landing bounce, glow + confetti, bigger party for
//  the "big" sector. Reduce Motion: a short spin, no ticks.
//  Performance: the disc is one bitmap + 8 small icons rotated as one layer (drawingGroup), no TimelineView.
//

import SwiftUI
import UIKit

struct LuckyWheelView: View {
    let onClose: () -> Void
    @ObservedObject private var wheel = LuckyWheel.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var angle: Double = 0          // disc rotation, degrees clockwise
    @State private var spinning = false
    @State private var flick: Double = 0          // pointer kick on each tick
    @State private var won: WeightedReward?
    @State private var wonIndex: Int?
    @State private var burst = 0
    @State private var glow: Double = 0
    @State private var landScale: CGFloat = 1
    @State private var tickWork: [DispatchWorkItem] = []

    private static let duration = 4.2
    /// The config this wheel was drawn from, taken once when the popup opens (review round 14): the disc, every
    /// spin and the "Odds" screen use it, so a Remote Config update while the popup is open cannot grant a
    /// prize the disc does not show. @State, not a `let`: SwiftUI builds this struct again whenever the parent
    /// redraws, and a plain property would pick up a new config in the middle of a spin.
    @State private var snapshot: LuckyWheelConfig
    /// Decoded once (RC JSON), not on every frame of the spin.
    private var sectors: [WeightedReward] { snapshot.sectors }

    init(onClose: @escaping () -> Void) {
        self.onClose = onClose
        _snapshot = State(initialValue: LuckyWheel.shared.config)
    }
    private var step: Double { 360 / Double(max(1, sectors.count)) }

    var body: some View {
        Popup(title: L("wheel.title"), onClose: spinning ? nil : onClose) {
            VStack(spacing: 12) {
                wheelStage
                    .frame(width: 290, height: 342)
                resultArea
                    .frame(minHeight: 96)
                // Review round 14: the chance of every prize, as on the card packs.
                WheelOddsButton(config: snapshot)
                    .disabled(spinning)
                    .opacity(spinning ? 0.5 : 1)
            }
            // The stage starts right under the ribbon (the cream strip above the pointer read as empty).
            .padding(.top, -14)
        }
        .onAppear { Analytics.screen("lucky_wheel") }
        .onDisappear { tickWork.forEach { $0.cancel() } }
    }

    // MARK: Stage

    private var wheelStage: some View {
        ZStack(alignment: .top) {
            // Review 11: soft golden halo (SoftGlow) behind the wheel instead of the ui_sunburst rays.
            SoftGlow()
                .frame(width: 290, height: 290)
                .opacity(0.6)
                .offset(y: -4)
            // ui_wheel_stand is 469 x 512 px: at 230 pt wide it was 251 pt tall and, 150 pt down, ran 71 pt past
            // the 330 pt stage under the Spin button (review round 10). 200 pt wide (218 tall) 124 pt down ends
            // at 342 pt, inside the stage.
            UIArtImage(name: "ui_wheel_stand")
                .frame(width: 200, height: 218)
                .offset(y: 124)
            ZStack {
                // glow behind the disc
                Circle()
                    .fill(RadialGradient(colors: [Theme.goldLight.opacity(0.9), Theme.goldLight.opacity(0)],
                                         center: .center, startRadius: 60, endRadius: 170))
                    .frame(width: 340, height: 340)
                    .opacity(glow)
                disc
                    .frame(width: 260, height: 260)
                    .rotationEffect(.degrees(angle))
                    .scaleEffect(landScale)
            }
            .frame(width: 290, height: 290)
            .overlay(SparkBurst(trigger: burst, count: won?.big == true ? 60 : 30, speed: 300, confetti: true))
            UIArtImage(name: "ui_wheel_pointer")
                .frame(height: 58)
                .rotationEffect(.degrees(flick), anchor: .top)
                .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
                .offset(y: -6)
        }
    }

    private var disc: some View {
        ZStack {
            UIArtImage(name: "ui_wheel_disc")
            ForEach(Array(sectors.enumerated()), id: \.offset) { i, s in
                prizeIcon(s)
                    .rotationEffect(.degrees(-(step / 2 + step * Double(i))))   // keep icons upright-ish at the top
                    .offset(y: -82)
                    .rotationEffect(.degrees(step / 2 + step * Double(i)))
                    .opacity(wonIndex == nil || wonIndex == i || spinning ? 1 : 0.55)
            }
        }
        .drawingGroup()
    }

    @ViewBuilder
    private func prizeIcon(_ s: WeightedReward) -> some View {
        let item = s.reward.displayItems.first
        VStack(spacing: 1) {
            Group {
                // Painted item art from the one reward resolver (SF Symbol only as the last fallback).
                if let item { RewardIcon(item: item, size: 24) }
                else { SymbolArt("gift.fill", art: "it_icon_gift", size: 19, color: Theme.accent, weight: .heavy) }
            }
            .shadow(color: .black.opacity(0.35), radius: 1.5, y: 1)
            // Dark brown on a thin cream outline: readable on the cream and the burgundy sectors alike.
            Text(item?.amount ?? "")
                .font(.system(size: 13, weight: .black, design: .rounded))
                .foregroundColor(Color(hex: "#3A1F0E"))
                .shadow(color: Theme.cream, radius: 0, x: 1, y: 0)
                .shadow(color: Theme.cream, radius: 0, x: -1, y: 0)
                .shadow(color: Theme.cream, radius: 0, x: 0, y: 1)
                .shadow(color: Theme.cream, radius: 0, x: 0, y: -1)
        }
        .scaleEffect(s.big == true ? 1.15 : 1)
    }

    // MARK: Result / buttons

    @ViewBuilder
    private var resultArea: some View {
        if let won, !spinning {
            VStack(spacing: 10) {
                Text(won.big == true ? L("wheel.jackpot") : L("wheel.won"))
                    .font(Theme.display(won.big == true ? 22 : 18))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(won.big == true ? Theme.accent : Theme.ink)
                RewardRow(reward: won.reward, iconSize: 26)
                buttons
            }
            .transition(.scale(scale: 0.5).combined(with: .opacity))
        } else {
            buttons
        }
    }

    @ViewBuilder
    private var buttons: some View {
        if spinning {
            Text(L("wheel.spinning"))
                .font(Theme.font(15, .bold))
                .foregroundColor(Theme.inkSoft)
        } else if wheel.freeSpinAvailable {
            PrimaryButton(L("wheel.spin_free"), systemImage: "arrow.clockwise.circle.fill", art: "med_wheel", kind: .green,
                          fullWidth: true) {
                start(.free)
            }
        } else if wheel.adSpinsLeft > 0 {
            PrimaryButton(LF("wheel.spin_ad", wheel.adSpinsLeft), systemImage: "play.rectangle.fill", art: "it_icon_ad_clapper",
                          kind: .primary, fullWidth: true) {
                AdsService.shared.showRewarded(.wheelSpin) { ok in
                    if ok { start(.ad) }
                }
            }
        } else {
            VStack(spacing: 8) {
                TimerLabel(until: DailySystems.shared.nextResetDate, prefix: L("wheel.next"), color: Theme.ink)
                PrimaryButton(L("common.great"), art: "ui_badge_check", kind: .green, fullWidth: true) { onClose() }
            }
        }
    }

    // MARK: Spin

    private func start(_ kind: LuckyWheel.SpinKind) {
        guard !spinning, let idx = wheel.spin(kind, snapshot: snapshot) else { return }
        tickWork.forEach { $0.cancel() }
        tickWork = []
        spinning = true
        withAnimation(.easeOut(duration: 0.2)) { won = nil; wonIndex = nil; glow = 0 }
        SoundEngine.shared.play(.whoosh)
        Haptics.shared.medium()

        // Sector i is centred at step/2 + step*i clockwise from the top; the pointer is at the top.
        let current = angle.truncatingRemainder(dividingBy: 360)
        let target = 360 - (step / 2 + step * Double(idx))
        // a little random offset inside the sector so it never looks canned (+-35% of a sector)
        let jitter = Double.random(in: -0.35...0.35) * step
        var delta = (target + jitter - current).truncatingRemainder(dividingBy: 360)
        if delta < 0 { delta += 360 }
        let turns = reduceMotion ? 1.0 : 5.0
        let total = delta + 360 * turns
        let dur = reduceMotion ? 0.8 : Self.duration
        let windUp = reduceMotion ? 0 : 0.22

        if windUp > 0 {
            // anticipation: small back-swing before the throw
            withAnimation(.easeOut(duration: windUp)) { angle -= 12 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + windUp) {
            let from = angle
            // easeOutCubic: a(t) = A * (1 - (1-t)^3)
            withAnimation(.timingCurve(0.33, 1, 0.68, 1, duration: dur)) { angle = from + total + 12 }
            if !reduceMotion { scheduleTicks(from: from, total: total + 12, duration: dur) }
            DispatchQueue.main.asyncAfter(deadline: .now() + dur) { land(idx) }
        }
    }

    /// One tick per sector edge passing the pointer, timed by inverting the ease-out curve.
    private func scheduleTicks(from: Double, total: Double, duration: Double) {
        let firstEdge = ceil(from / step) * step - from
        var d = firstEdge
        var items: [DispatchWorkItem] = []
        while d < total && items.count < 80 {
            let u = d / total
            let t = 1 - pow(1 - u, 1.0 / 3.0)    // invert 1-(1-t)^3
            let item = DispatchWorkItem {
                SoundEngine.shared.play(.tick)
                Haptics.shared.selection()
                withAnimation(.easeOut(duration: 0.05)) { flick = -14 }
                withAnimation(.spring(response: 0.18, dampingFraction: 0.45).delay(0.05)) { flick = 0 }
            }
            items.append(item)
            DispatchQueue.main.asyncAfter(deadline: .now() + t * duration, execute: item)
            d += step
        }
        tickWork = items
    }

    private func land(_ idx: Int) {
        spinning = false
        let s = sectors[idx]
        wonIndex = idx
        burst += 1
        let big = s.big == true
        SoundEngine.shared.play(big ? .fanfare : .coin)
        SoundEngine.shared.play(.sparkle)
        Haptics.shared.success()
        withAnimation(.spring(response: 0.25, dampingFraction: 0.4)) { landScale = 1.06 }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6).delay(0.15)) { landScale = 1 }
        withAnimation(.easeOut(duration: 0.3)) { glow = big ? 1 : 0.6 }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.65)) { won = s }
        if big && !reduceMotion {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { burst += 1 }
        }
    }
}

/// A PNG from Resources/UIArt (folder reference) or the bundle root; empty if missing.
struct UIArtImage: View {
    let name: String

    var body: some View {
        if let ui = UIArtImage.load(name) {
            Image(uiImage: ui).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
        } else {
            Color.clear
        }
    }

    @MainActor private static var cache: [String: UIImage] = [:]
    @MainActor static func load(_ name: String) -> UIImage? {
        if let c = cache[name] { return c }
        let ui = UIImage(named: name) ?? UIImage(named: "UIArt/\(name)")
            ?? Bundle.main.path(forResource: name, ofType: "png", inDirectory: "UIArt").flatMap(UIImage.init(contentsOfFile:))
        if let ui { cache[name] = ui }
        return ui
    }
}
