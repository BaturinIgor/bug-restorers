//
//  RatingView.swift
//  UI
//
//  "Rating" home tab (TF49): the Game Center leaderboards (LeaderboardView, embedded) and, while a weekly
//  race event is on, the race (RaceView) behind a segmented switch. Opens on the race when the player is in it.
//

import SwiftUI

struct RatingView: View {
    private enum Segment: Hashable { case leaderboards, race }

    @ObservedObject private var events = LiveEvents.shared
    @State private var segment: Segment = .leaderboards

    private var race: LiveEventDef? { events.activeEvents(of: .race).first }

    var body: some View {
        VStack(spacing: 10) {
            if let race {
                HStack(spacing: 8) {
                    segmentTab(L("lb.title"), art: "tab_rating", .leaderboards)
                    segmentTab(L("event.race"), art: "ev_race", .race)
                }
                .padding(4)
                .background(Capsule().fill(Color.black.opacity(0.4)))
                .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.6), lineWidth: 1.5))
                .padding(.horizontal, 16)
                .padding(.top, 8)

                if segment == .race {
                    RaceView(event: race, onClose: { segment = .leaderboards })
                } else {
                    leaderboards
                }
            } else {
                leaderboards
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .museumBackground()
        .onAppear {
            if let race, events.race?.eventId == race.id { segment = .race }
        }
    }

    /// Painted-icon capsule tab (gold when selected) instead of the system segmented control.
    private func segmentTab(_ title: String, art: String, _ value: Segment) -> some View {
        let on = segment == value
        return Button {
            guard !on else { return }
            SoundEngine.shared.play(.click)
            Haptics.shared.selection()
            withAnimation(.easeInOut(duration: 0.2)) { segment = value }
        } label: {
            HStack(spacing: 6) {
                if UIKitArt.has(art) {
                    KitImage(name: art).frame(width: 26, height: 26)
                }
                Text(title)
                    .font(Theme.display(15))
                    .foregroundColor(on ? .white : Theme.textOnDarkSoft)
                    .shadow(color: .black.opacity(on ? 0.5 : 0), radius: 0, x: 0, y: 1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(
                Capsule()
                    .fill(LinearGradient(colors: [Theme.goldLight, Theme.accent], startPoint: .top, endPoint: .bottom))
                    .opacity(on ? 1 : 0)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var leaderboards: some View {
        LeaderboardView(onClose: {}, embedded: true)
            .padding(.horizontal, 14)
            .padding(.top, 30)
            .padding(.bottom, 10)
    }
}
