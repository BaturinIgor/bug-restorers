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
                Picker("", selection: $segment) {
                    Text(L("lb.title")).tag(Segment.leaderboards)
                    Text(L("event.race")).tag(Segment.race)
                }
                .pickerStyle(.segmented)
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

    private var leaderboards: some View {
        LeaderboardView(onClose: {}, embedded: true)
            .padding(.horizontal, 14)
            .padding(.top, 30)
            .padding(.bottom, 10)
    }
}
