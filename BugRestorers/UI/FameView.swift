//
//  FameView.swift
//  UI
//
//  Museum Fame (MuseumFame.swift): the small level badge on the museum home (top-left of the hall title row)
//  and the compact sheet it opens: level plaque, progress bar, the next 3 rewards, claim button.
//

import SwiftUI

/// Fame level badge for the museum home. Opens `FameView` as a sheet (like the hall list).
struct FameBadge: View {
    @ObservedObject private var fame = MuseumFame.shared
    @ObservedObject private var museum = Museum.shared
    @State private var open = false

    private var ringProgress: CGFloat {
        let p = fame.levelProgress
        return CGFloat(min(1, max(0, Double(p.current) / Double(max(1, p.needed)))))
    }

    var body: some View {
        if museum.isUnlocked {
            Button {
                SoundEngine.shared.play(.click)
                Haptics.shared.tap()
                open = true
                Analytics.send(name: "fame_open", params: ["fame_level": fame.level])
            } label: {
                ZStack {
                    // Progress to the next fame level as a ring around the plaque.
                    Circle()
                        .stroke(Color.black.opacity(0.45), lineWidth: 4)
                    Circle()
                        .trim(from: 0, to: ringProgress)
                        .stroke(Theme.goldLight, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    FamePlaque(size: 30)
                    Text("\(fame.level)")
                        .font(Theme.font(13, .heavy))
                        .monospacedDigit()
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.6), radius: 0, x: 0, y: 1)
                        .minimumScaleFactor(0.6)
                }
                .frame(width: 40, height: 40)
                .overlay(alignment: .topTrailing) {
                    if fame.hasClaimable && HomeBadgeBudget.allows(.fame) { Badge(text: "!").offset(x: 6, y: -6) }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(LF("fame.badge_a11y", fame.level)))
            .sheet(isPresented: $open) { FameView() }
        }
    }
}

/// Plaque art ("fame_plaque" from the UI kit), gold star fallback.
struct FamePlaque: View {
    var size: CGFloat

    var body: some View {
        if UIKitArt.has("fame_plaque") {
            KitImage(name: "fame_plaque").frame(width: size, height: size)
        } else {
            KitStar(kind: .gold, size: size)
        }
    }
}

struct FameView: View {
    @ObservedObject private var fame = MuseumFame.shared
    @State private var burst = 0
    @State private var claimed: RewardBundle?

    var body: some View {
        let progress = fame.levelProgress
        ScrollView {
        VStack(spacing: 14) {
            KitRibbon(title: L("fame.title"), fontSize: 20)
                .padding(.top, 18)

            ZStack {
                FamePlaque(size: 96)
                Text(fame.levelLabel)
                    .font(Theme.font(30, .heavy))
                    .monospacedDigit()
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.6), radius: 0, x: 0, y: 2)
            }
            .overlay(SparkBurst(trigger: burst, count: 18, color: Theme.goldLight, speed: 170))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(LF("fame.level", fame.level)))

            Text(LF("fame.level", fame.level))
                .font(Theme.font(18, .heavy))
                .foregroundColor(Theme.ink)

            if fame.isMaxed {
                Text(L("fame.max"))
                    .font(Theme.font(14, .bold))
                    .foregroundColor(Theme.inkSoft)
            } else {
                ProgressBar(value: Double(progress.current) / Double(max(1, progress.needed)), height: 22,
                            tint: Theme.gold, label: "\(progress.current) / \(progress.needed)")
                    .padding(.horizontal, 28)
            }

            Text(L("fame.how"))
                .font(Theme.font(12, .bold))
                .foregroundColor(Theme.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)

            let next = fame.nextRewards(3)
            if !next.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("fame.next_rewards"))
                        .font(Theme.font(14, .heavy))
                        .foregroundColor(Theme.ink)
                    ForEach(next) { item in
                        HStack(spacing: 10) {
                            Text(LF("fame.level", item.level))
                                .font(Theme.font(13, .heavy))
                                .foregroundColor(item.level <= fame.level ? Theme.green : Theme.inkSoft)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                                .frame(width: 92, alignment: .leading)
                            RewardRow(reward: item.reward, iconSize: 20)
                            Spacer(minLength: 0)
                            if item.level <= fame.level {
                                Image(systemName: "checkmark.circle.fill").foregroundColor(Theme.green)
                            }
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 40)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.85)))
                    }
                }
                .padding(.horizontal, 20)
            }

            if let claimed {
                RewardRow(reward: claimed, iconSize: 22)
                    .transition(.scale.combined(with: .opacity))
            }

            PrimaryButton(L("fame.claim"), kind: fame.hasClaimable ? .green : .secondary, fullWidth: true) {
                guard fame.hasClaimable else { Haptics.shared.warning(); return }
                let r = fame.claimAll()
                Haptics.shared.success()
                SoundEngine.shared.play(.sparkle)
                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { claimed = r }
                burst += 1
            }
            .disabled(!fame.hasClaimable)
            .opacity(fame.hasClaimable ? 1 : 0.6)
            .padding(.horizontal, 28)
            .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity)
        }
        .background(Theme.cream.ignoresSafeArea())
        .presentationDetents([.large])
        .onAppear { Analytics.screen("fame") }
    }
}
