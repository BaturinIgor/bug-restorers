//
//  SurpriseChestView.swift
//  UI
//
//  Surprise chest every 10 levels (GameCore/Treats.swift). The gift box (art 196) shakes harder with each tap,
//  the 3rd tap pops it: lid flies, light rays, confetti, then the prizes rise out one by one.
//  Presented as an overlay from the win screen and as a router popup (home).
//

import SwiftUI

struct SurpriseChestView: View {
    let onClose: () -> Void
    @ObservedObject private var chest = SurpriseChest.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var taps = 0
    @State private var shake: Double = 0
    @State private var opened = false
    @State private var prizes: [WeightedReward] = []
    @State private var shown = 0
    @State private var burst = 0
    @State private var boxScale: CGFloat = 0.3

    private var tapsToOpen: Int { reduceMotion ? 1 : 3 }

    var body: some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
                .onTapGesture { if opened && shown >= prizes.count { onClose() } }
            VStack(spacing: 18) {
                Text(opened ? L("surprise.title_open") : L("surprise.title"))
                    .font(Theme.display(28))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(Theme.goldLight)
                    .shadow(color: .black, radius: 2)
                ZStack {
                    if opened {
                        BurstRays(color: Theme.goldLight.opacity(0.45), rays: 14)
                            .frame(width: 320, height: 320)
                            .transition(.scale.combined(with: .opacity))
                    }
                    UIArtImage(name: opened ? "ui_gift_open" : "ui_gift")
                        .frame(width: 190, height: 190)
                        .rotationEffect(.degrees(shake))
                        .scaleEffect(boxScale)
                        .onTapGesture { tap() }
                    SparkBurst(trigger: burst, count: 60, speed: 320, confetti: true)
                }
                .frame(height: 260)
                HStack(spacing: 14) {
                    ForEach(Array(prizes.prefix(shown).enumerated()), id: \.offset) { _, p in
                        prizeCard(p)
                            .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .scale(scale: 0.3)).combined(with: .opacity),
                                                    removal: .opacity))
                    }
                }
                .frame(height: 110)
                if opened && shown >= prizes.count {
                    PrimaryButton(L("common.great"), kind: .green) { onClose() }
                        .transition(.opacity)
                } else if !opened {
                    Text(L("surprise.tap"))
                        .font(Theme.font(16, .bold))
                        .foregroundColor(Theme.textOnDark)
                }
            }
            .padding(24)
        }
        .onAppear {
            Analytics.screen("surprise_chest")
            withAnimation(.spring(response: 0.45, dampingFraction: 0.55)) { boxScale = 1 }
        }
    }

    private func prizeCard(_ p: WeightedReward) -> some View {
        VStack(spacing: 6) {
            RewardRow(reward: p.reward, iconSize: 30, textColor: Theme.ink)
        }
        .padding(.horizontal, 16)
        .frame(minWidth: 96, minHeight: 92)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(p.big == true ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.cream)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(p.big == true ? Theme.goldLight : Theme.goldDark.opacity(0.5), lineWidth: p.big == true ? 3 : 1.5))
        .shadow(color: p.big == true ? Theme.goldLight.opacity(0.8) : .black.opacity(0.3), radius: p.big == true ? 10 : 4)
    }

    private func tap() {
        guard !opened else { return }
        taps += 1
        Haptics.shared.medium()
        if taps < tapsToOpen {
            // anticipation: each tap shakes harder and squashes the box
            SoundEngine.shared.play(.tick)
            let amp = 6.0 * Double(taps)
            withAnimation(.easeOut(duration: 0.06)) { shake = amp; boxScale = 0.92 }
            withAnimation(.spring(response: 0.22, dampingFraction: 0.25).delay(0.06)) { shake = 0; boxScale = 1 + 0.04 * CGFloat(taps) }
            return
        }
        guard let got = chest.open() else { onClose(); return }
        prizes = got
        SoundEngine.shared.play(.whoosh)
        withAnimation(.easeIn(duration: 0.08)) { boxScale = 0.85 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            SoundEngine.shared.play(got.contains { $0.big == true } ? .fanfare : .coin)
            Haptics.shared.success()
            burst += 1
            withAnimation(.spring(response: 0.35, dampingFraction: 0.5)) { opened = true; boxScale = 1.1 }
            for i in got.indices {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35 + 0.3 * Double(i)) {
                    SoundEngine.shared.play(.sparkle)
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { shown = i + 1 }
                }
            }
        }
    }
}
