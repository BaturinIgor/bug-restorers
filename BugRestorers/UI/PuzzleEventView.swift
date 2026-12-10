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

    var body: some View {
        let goal = max(1, events.goal(for: event))
        let value = events.progressValue(for: event)
        VStack(spacing: 12) {
            EventHeader(event: event, onClose: onClose)
            ScrollView {
                VStack(spacing: 16) {
                    MosaicView(painting: painting, pieces: goal, revealed: value)
                        .frame(maxWidth: 300)
                    ProgressBar(value: Double(value) / Double(goal), height: 20, tint: Theme.blue, label: "\(value)/\(goal)")
                    Text(L("puzzle.description"))
                        .font(Theme.font(14, .semibold))
                        .foregroundColor(Theme.textOnDarkSoft)
                        .multilineTextAlignment(.center)
                    EventTiersList(event: event)
                    PrimaryButton(L("race.play"), systemImage: "play.fill", kind: .green, fullWidth: true) {
                        onClose()
                        AppRouter.shared.homeTab = .map
                    }
                }
                .padding(16)
            }
        }
        .eventBackground(event)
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
            .overlay(
                GeometryReader { geo in
                    let w = geo.size.width / CGFloat(cols), h = geo.size.height / CGFloat(rows)
                    ForEach(0..<(cols * rows), id: \.self) { i in
                        if !shown.contains(i) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(LinearGradient(colors: [Theme.creamDark, Theme.inkSoft], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .overlay(Image(systemName: "puzzlepiece.fill")
                                    .font(.system(size: min(w, h) * 0.4))
                                    .foregroundColor(Theme.ink.opacity(0.25)))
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
