//
//  RatingFix.swift
//  UI
//
//  Owner build 76 ("почему место пустует?"): the Rating tab never shows a big empty cream panel.
//  - `LBGhostAvatar` / `LBGhostRow`: faded placeholder seats (beetle silhouette, a blank name bar, no text)
//    that fill the podium and the list while Game Center has few or no entries;
//  - `LBEmptyStage`: the player alone on the podium (1st place) with their score, two ghost seats beside,
//    the "be the first" line, ghost rows and a big "Play" button, vertically centred in the panel. It picks
//    the richest variant that fits (ViewThatFits) so an iPhone SE never scrolls.
//  No new strings: "lb.you", "lb.empty", "lb.empty_friends", "common.play".
//

import SwiftUI

/// Beetle silhouette in a cream disc: an empty seat.
struct LBGhostAvatar: View {
    /// false: the same beetle in full colour (the player's own seat when Game Center has no photo).
    var ghost = true

    var body: some View {
        ZStack {
            Circle().fill(Theme.creamDark)
            if UIKitArt.has("ic_beetle") {
                KitImage(name: "ic_beetle")
                    .padding(8)
                    .saturation(ghost ? 0 : 1)
                    .opacity(ghost ? 0.45 : 1)
            }
        }
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Theme.goldDark.opacity(0.35), lineWidth: 2))
        .accessibilityHidden(true)
    }
}

/// A free place in the list: rank, a ghost avatar and a blank name bar (same metrics as a real row, 40 pt).
struct LBGhostRow: View {
    let rank: Int
    var scoreArt: String = "ui_star_gold"

    var body: some View {
        HStack(spacing: 10) {
            Text("\(rank)")
                .font(Theme.font(14, .heavy))
                .foregroundColor(Theme.inkSoft.opacity(0.7))
                .frame(width: 34)
            LBGhostAvatar().frame(width: 30, height: 30)
            Capsule()
                .fill(Theme.goldDark.opacity(0.16))
                .frame(height: 10)
                .frame(maxWidth: 120)
            Spacer(minLength: 4)
            Text("0")
                .font(Theme.font(16, .heavy))
                .foregroundColor(Theme.inkSoft.opacity(0.55))
                .monospacedDigit()
            if UIKitArt.has(scoreArt) {
                KitImage(name: scoreArt).frame(width: 14, height: 14).saturation(0).opacity(0.5)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .frame(height: 40)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.cream.opacity(0.6)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(Theme.goldDark.opacity(0.22), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
        .accessibilityHidden(true)
    }
}

/// Podium backdrop shared with the filled leaderboard: wine card with soft sunburst rays.
struct LBPodiumBackdrop: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.top, 8)
            .padding(.bottom, 6)
            .background(
                Group {
                    if UIKitArt.has("ui_sunburst") {
                        KitImage(name: "ui_sunburst").opacity(0.35).scaleEffect(1.4)
                    }
                }
                .allowsHitTesting(false)
            )
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: "#6B2230").opacity(0.92)))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// No entries yet: the player stands first on the podium, ghosts beside and below, and a Play button.
struct LBEmptyStage<MyAvatar: View>: View {
    let score: Int
    let scoreArt: String
    let message: String
    let onPlay: () -> Void
    @ViewBuilder let myAvatar: () -> MyAvatar

    var body: some View {
        ViewThatFits(in: .vertical) {
            stage(ghostRows: 3)
            stage(ghostRows: 2)
            stage(ghostRows: 1)
            stage(ghostRows: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func stage(ghostRows: Int) -> some View {
        VStack(spacing: 12) {
            EvPodium(count: 3) { place in
                if place == 1 {
                    EvPodiumSlot(place: 1, name: L("lb.you"), score: CoinLabel.grouped(score), highlighted: true,
                                 scoreArt: scoreArt) {
                        myAvatar()
                            .clipShape(Circle())
                            .overlay(Circle().strokeBorder(Theme.green, lineWidth: 3))
                    }
                } else {
                    EvPodiumSlot(place: place, name: "?", score: "0", scoreArt: scoreArt) {
                        LBGhostAvatar()
                    }
                    .opacity(0.6)
                    .accessibilityHidden(true)
                }
            }
            .modifier(LBPodiumBackdrop())
            Text(message)
                .font(Theme.font(15, .heavy))
                .foregroundColor(Theme.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if ghostRows > 0 {
                VStack(spacing: 5) {
                    ForEach(0..<ghostRows, id: \.self) { i in
                        LBGhostRow(rank: i + 4, scoreArt: scoreArt)
                            .opacity(1 - Double(i) * 0.22)
                    }
                }
            }
            PrimaryButton(L("common.play"), systemImage: "play.fill", art: "ic_play", kind: .green, fullWidth: true,
                          fontSize: 22, action: onPlay)
                .juicePulse(true, amount: 0.04, period: 1.5)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
