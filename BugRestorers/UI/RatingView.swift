//
//  RatingView.swift
//  UI
//
//  "Rating" home tab (TF49): the weekly bot league first (LeagueView, never empty at launch), the Game Center
//  leaderboards (LeaderboardView, embedded) as the second tab and, while a weekly race event is on, the race
//  (RaceView). Opens on the race when the player is in it, else on the league. A settled league week pops its
//  result (LeagueResultPopup) over the tab once.
//

import SwiftUI

struct RatingView: View {
    private enum Segment: Hashable { case league, leaderboards, race }

    @ObservedObject private var events = LiveEvents.shared
    @ObservedObject private var league = League.shared
    @State private var segment: Segment = .league

    private var race: LiveEventDef? { events.activeEvents(of: .race).first }

    var body: some View {
        VStack(spacing: 10) {
            if league.isEnabled || race != nil {
                HStack(spacing: 8) {
                    if league.isEnabled {
                        segmentTab(L("league.title"), art: LeagueArt.emblemName(league.tier), .league)
                    }
                    // "Game Center" is Apple's brand name: the same in every language.
                    segmentTab("Game Center", art: "tab_rating", .leaderboards)
                    if race != nil {
                        segmentTab(L("event.race"), art: "ev_race", .race)
                    }
                }
                .padding(4)
                .background(Capsule().fill(Color.black.opacity(0.4)))
                .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.6), lineWidth: 1.5))
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
            if segment == .race, let race {
                RaceView(event: race, onClose: { segment = league.isEnabled ? .league : .leaderboards })
            } else if segment == .league && league.isEnabled {
                LeagueView()
                    .padding(.horizontal, 14)
                    .padding(.top, 30)
                    .padding(.bottom, 10)
            } else {
                leaderboards
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Review r10: the trophy hall painting instead of the flat damask.
        .background(SceneTabBackground(scene: "hall_masterpieces_restored"))
        .overlay {
            if let result = league.pendingResult {
                LeagueResultPopup(result: result, onDone: {})
                    .id(result.weekKey)
                    .transition(.opacity)
            }
        }
        .onAppear {
            league.ensureWeek()
            if !league.isEnabled { segment = .leaderboards }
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
