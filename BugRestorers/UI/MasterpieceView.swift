//
//  MasterpieceView.swift
//  UI
//
//  event_special "Masterpiece of the week": a painting split 3x3; one new fragment per day
//  plus 2 bonus ones are playable; each restored fragment is revealed. Reward: exclusive card
//  and the painting in the "Masterpieces" hall of the gallery.
//

import SwiftUI

struct MasterpieceView: View {
    let event: LiveEventDef
    let onClose: () -> Void
    @ObservedObject private var events = LiveEvents.shared

    private var painting: Painting { MasterpieceGallery.painting(for: event) }

    var body: some View {
        let goal = max(1, events.goal(for: event))
        let done = events.progressValue(for: event)
        let day = max(0, Int(events.now.timeIntervalSince(event.start) / 86_400))
        let unlocked = min(goal, day + 1 + 2)
        VStack(spacing: 12) {
            EventHeader(event: event, onClose: onClose)
            // Fits the screen when it can (grid sized to the space left); scrolls only when the tiers list
            // is longer than the screen.
            GeometryReader { geo in
                CollectionsFit {
                VStack(spacing: 14) {
                    MasterpieceGrid(painting: painting, done: done, unlocked: unlocked)
                        .frame(maxWidth: 320, maxHeight: max(200, geo.size.height * 0.48))
                    Text(done >= goal ? painting.localizedTitle : LF("masterpiece.progress", done, goal))
                        .font(Theme.font(18, .heavy))
                        .foregroundColor(Theme.textOnDark)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                    if done < goal {
                        if done < unlocked {
                            PrimaryButton(LF("masterpiece.play", done + 1), systemImage: "play.fill", art: "ic_play", kind: .green, fullWidth: true) {
                                AppRouter.shared.requestLevel(.masterpiece(eventId: event.id, fragment: done))
                            }
                            .disabled(!event.isActive(at: events.now))
                        } else {
                            let next = event.start.addingTimeInterval(Double(day + 1) * 86_400)
                            TimerLabel(until: next, prefix: L("masterpiece.next"), font: Theme.font(15, .bold), color: Theme.goldLight)
                        }
                    }
                    Text(L("masterpiece.description"))
                        .font(Theme.font(13, .semibold))
                        .foregroundColor(Theme.textOnDarkSoft)
                        .multilineTextAlignment(.center)
                    EventTiersList(event: event)
                }
                .padding(16)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                }
            }
        }
        .eventBackground(event)
    }
}

/// 3x3 grid: restored fragments show the painting, open ones are dusty, locked ones show a lock.
struct MasterpieceGrid: View {
    let painting: Painting
    let done: Int
    let unlocked: Int

    var body: some View {
        PaintingThumb(painting: painting)
            .overlay(
                GeometryReader { geo in
                    let w = geo.size.width / 3, h = geo.size.height / 3
                    ForEach(0..<9, id: \.self) { k in
                        if k >= done {
                            ZStack {
                                Rectangle()
                                    .fill(Theme.grimeColors[wrapping: k])
                                Rectangle()
                                    .fill(LinearGradient(colors: [Color.white.opacity(0.12), Color.black.opacity(0.3)],
                                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                                SymbolArt(k < unlocked ? "paintbrush.pointed.fill" : "lock.fill",
                                          art: k < unlocked ? "dig_brush" : "ic_lock",
                                          size: min(w, h) * 0.3, color: Theme.cream.opacity(k < unlocked ? 0.9 : 0.5))
                                    .opacity(k < unlocked ? 1 : 0.7)
                            }
                            .frame(width: w - 1, height: h - 1)
                            .position(x: (CGFloat(k % 3) + 0.5) * w, y: (CGFloat(k / 3) + 0.5) * h)
                        }
                    }
                }
            )
            .padding(UIKitArt.has("it_frame_gold") ? 18 : 12)
            .background(UIKitArt.has("it_frame_gold") ? AnyShapeStyle(Theme.backgroundDeep) : AnyShapeStyle(Theme.goldFrameGradient))
            .overlay {
                if UIKitArt.has("it_frame_gold") {
                    PaintedFrame(name: "it_frame_gold", width: 156)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .shadow(color: .black.opacity(0.45), radius: 10, x: 0, y: 5)
    }
}
