//
//  PuzzleEventView.swift
//  UI
//
//  event_puzzle "Mosaic": every win adds 1-3 pieces; 25 pieces reveal a picture.
//  Pieces cannot be bought. Rewards along the way, exclusive card at the end.
//

import SwiftUI

struct PuzzleEventView: View {
    let event: LiveEventDef
    let onClose: () -> Void
    @ObservedObject private var events = LiveEvents.shared

    /// Picture of the mosaic: a painting chosen by the event's "image" key.
    private var painting: Painting {
        let all = PaintingStore.shared.paintings
        let key = event.string("image") ?? event.id
        return all[Int(RaceBots.fnv1a(key) % UInt64(max(1, all.count)))]
    }

    @State private var popup: MinigamePopup? = nil
    @State private var burst = 0

    var body: some View {
        let goal = max(1, events.goal(for: event))
        let value = events.progressValue(for: event)
        VStack(spacing: 8) {
            EventHeader(event: event, onClose: onClose)
            // One screen: the mosaic as big as it fits, its progress, play, the piece chests.
            VStack(spacing: 12) {
                MinigameHUD(event: event, showTokens: false, canBuy: false, popup: $popup) {
                    MinigamePill(text: "\(min(value, goal))/\(goal)", art: "stamp_frame")
                }
                MosaicView(painting: painting, pieces: goal, revealed: value)
                    .overlay(SparkBurst(trigger: burst, count: 30, color: Theme.goldLight, speed: 200, confetti: true))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                ProgressBar(value: Double(value) / Double(goal), height: 22, tint: Theme.blue, label: "\(value)/\(goal)")
                    .padding(.horizontal, 8)
                PrimaryButton(L("race.play"), art: "ic_play", kind: .green, fullWidth: true) {
                    onClose()
                    AppRouter.shared.homeTab = .map
                }
                .juicePulse(value < goal, amount: 0.03)
                MinigameRewardTrack(event: event, popup: $popup)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
        .eventBackground(event)
        .minigamePopups(event: event, popup: $popup, howKey: "puzzle.description",
                        tierTitle: { "\($0.threshold)/\(goal)" },
                        grand: { EmptyView() })
        .onAppear {
            // Finished mosaic: a confetti hello.
            if value >= goal { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { burst += 1 } }
        }
    }
}

/// Painting split into a near-square grid of `pieces`; the first `revealed` pieces are shown.
struct MosaicView: View {
    let painting: Painting
    let pieces: Int
    let revealed: Int

    var body: some View {
        let cols = max(1, Int(Double(pieces).squareRoot().rounded(.up)))
        let rows = max(1, Int((Double(pieces) / Double(cols)).rounded(.up)))
        // Reveal order: a fixed shuffle so the picture fills in evenly.
        let order = (0..<(cols * rows)).sorted { RaceBots.fnv1a("p\($0)") < RaceBots.fnv1a("p\($1)") }
        let shown = Set(order.prefix(revealed))
        PaintingThumb(painting: painting)
            .aspectRatio(CGFloat(max(1, painting.width)) / CGFloat(max(1, painting.height)), contentMode: .fit)
            .overlay(
                GeometryReader { geo in
                    let w = geo.size.width / CGFloat(cols), h = geo.size.height / CGFloat(rows)
                    ForEach(0..<(cols * rows), id: \.self) { i in
                        if !shown.contains(i) {
                            // Bevelled wooden tile hiding a piece (painted look, no symbol).
                            RoundedRectangle(cornerRadius: 4)
                                .fill(LinearGradient(colors: [Color(hex: "#C9A27A"), Color(hex: "#8A6142")],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                                .overlay(RoundedRectangle(cornerRadius: 4)
                                    .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.55), Color.black.opacity(0.35)],
                                                                 startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5))
                                .overlay(Circle().fill(Color.black.opacity(0.18)).frame(width: min(w, h) * 0.28, height: min(w, h) * 0.28))
                                .frame(width: w - 2, height: h - 2)
                                .position(x: (CGFloat(i % cols) + 0.5) * w, y: (CGFloat(i / cols) + 0.5) * h)
                        }
                    }
                }
            )
            .padding(10)
            .background(Theme.goldFrameGradient)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .shadow(color: .black.opacity(0.4), radius: 8, x: 0, y: 4)
    }
}
