//
//  RaceView.swift
//  UI
//
//  event_race: join, a track with the player and 4 bots (procedural avatars), places,
//  timer, final place and its reward (1: gold pack, 2: rare pack, 3: coins).
//  Game feel (docs/08-game-feel.md 6): rows swap on a spring; when the player overtakes someone since
//  the last look, the player's row flashes green with "Overtake!" and an up arrow (whoosh + combo chime).
//

import SwiftUI

struct RaceView: View {
    let event: LiveEventDef
    let onClose: () -> Void
    @ObservedObject private var events = LiveEvents.shared
    @ObservedObject private var economy = Economy.shared
    @State private var overtake = 0
    @State private var overtakeGlow: Double = 0

    var body: some View {
        VStack(spacing: 12) {
            EventHeader(event: event, onClose: onClose)
            ScrollView {
                VStack(spacing: 14) {
                    let joined = events.race?.eventId == event.id
                    if !joined {
                        joinPanel
                    } else if let race = events.race {
                        if let place = race.finalPlace {
                            finishedPanel(place: place, race: race)
                        }
                        TimelineView(.periodic(from: .now, by: 5)) { _ in
                            standings(goal: race.goal)
                        }
                        if race.finalPlace == nil {
                            PrimaryButton(L("race.play"), systemImage: "play.fill", kind: .green, fullWidth: true) {
                                onClose()
                                AppRouter.shared.homeTab = .map
                                AppRouter.shared.requestLevel(.campaign(min(economy.maxLevel, max(1, LevelStore.shared.count))))
                            }
                        }
                    }
                    EventTiersList(event: event)
                }
                .padding(16)
            }
        }
        .eventBackground(event)
    }

    private var joinPanel: some View {
        VStack(spacing: 12) {
            HStack(spacing: -12) {
                ForEach(0..<5, id: \.self) { i in
                    ProceduralAvatar(params: AvatarParams(hue: Double(i) * 0.19, accentHue: Double(i) * 0.31,
                                                          pattern: i, shape: i, initials: ""), size: 48)
                }
            }
            Text(LF("race.description", events.goal(for: event)))
                .font(Theme.bodyFont)
                .foregroundColor(Theme.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            PrimaryButton(L("race.join"), systemImage: "flag.checkered", kind: .green, fullWidth: true) {
                events.join(event)
                Haptics.shared.success()
            }
            .disabled(!event.isActive(at: events.now))
        }
        .creamPanel()
    }

    private func finishedPanel(place: Int, race: RaceState) -> some View {
        VStack(spacing: 10) {
            Image(systemName: place <= 3 ? "trophy.fill" : "flag.checkered")
                .font(.system(size: 44, weight: .bold))
                .foregroundColor(place == 1 ? Theme.coin : (place <= 3 ? Theme.gold : Theme.inkSoft))
            Text(LF("race.place", place))
                .font(Theme.display(22))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundColor(Theme.ink)
            if !race.rewardClaimed && place <= 3 {
                PrimaryButton(L("events.claim"), systemImage: "gift.fill", kind: .green, fullWidth: true) {
                    if let r = events.claimRaceReward() {
                        SoundEngine.shared.play(.win)
                        AppRouter.shared.showToast(L("common.reward_received"))
                        if r.packs.values.reduce(0, +) > 0 { AppRouter.shared.push(.packOpen) }
                    }
                }
            } else {
                PrimaryButton(L("common.close"), kind: .secondary, fullWidth: true) {
                    events.dismissFinishedRace()
                    onClose()
                }
            }
        }
        .creamPanel()
    }

    private func standings(goal: Int) -> some View {
        let list = events.raceStandings()
        // Rows are glossy panel cards: the player's gold, the rivals' blue (white text on the art; cream + ink
        // when the panel art is missing). Places 1-3 wear gold / silver / bronze medal discs.
        let panelArt = UIKitArt.has("panel_blue") && UIKitArt.has("panel_gold")
        return VStack(spacing: 8) {
            ForEach(list) { entry in
                let text = entry.isPlayer || !panelArt ? Theme.ink : Color.white
                HStack(spacing: 10) {
                    RacePlaceBadge(place: entry.place, textColor: text)
                    ProceduralAvatar(params: entry.avatar, size: 40)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(entry.name)
                                .font(Theme.font(15, .heavy))
                                .foregroundColor(text)
                                .shadow(color: .black.opacity(entry.isPlayer || !panelArt ? 0 : 0.4), radius: 0, x: 0, y: 1)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            Spacer()
                            if entry.finishedAt != nil {
                                Image(systemName: "flag.checkered")
                                    .foregroundColor(text)
                            }
                        }
                        RaceTrack(progress: Double(entry.progress) / Double(max(1, goal)), isPlayer: entry.isPlayer,
                                  label: "\(entry.progress)/\(goal)")
                    }
                }
                .colorPanel(entry.isPlayer ? "panel_gold" : "panel_blue", padding: 6)
                .scaleEffect(entry.isPlayer ? 1.02 : 1)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Theme.green)
                        .opacity(entry.isPlayer ? overtakeGlow : 0)
                        .allowsHitTesting(false)
                )
                .overlay(alignment: .topTrailing) {
                    if entry.isPlayer && overtake > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.up")
                            Text(L("race.overtake"))
                        }
                        .font(Theme.font(12, .heavy))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Theme.greenDark))
                        .offset(x: -6, y: -10)
                        .transition(.scale.combined(with: .opacity))
                    }
                }
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.75), value: list.map(\.id))
        .onAppear { checkOvertake(list.first(where: { $0.isPlayer })?.place) }
        .onChange(of: list.first(where: { $0.isPlayer })?.place) { checkOvertake($0) }
    }

    /// The player's place improved since it was last shown: celebrate the overtake.
    private func checkOvertake(_ place: Int?) {
        guard let place else { return }
        let key = "juice.race.place.\(event.id)"
        let last = UserDefaults.standard.integer(forKey: key)
        UserDefaults.standard.set(place, forKey: key)
        guard last > 0, place < last else { return }
        SoundEngine.shared.play(.whoosh, volume: 0.5)
        SoundEngine.shared.playComboUp(min(5, 1 + last - place))
        Haptics.shared.medium()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { overtake += 1 }
        overtakeGlow = 0.55
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
            withAnimation(.easeOut(duration: 0.9)) { overtakeGlow = 0 }
        }
    }
}

/// Place number on a medal disc: gold / silver / bronze for 1-3, plain number otherwise.
struct RacePlaceBadge: View {
    let place: Int
    var textColor: Color = Theme.ink

    private var medal: [Color]? {
        switch place {
        case 1: return [Color(hex: "#FFE58A"), Color(hex: "#E0A82E"), Color(hex: "#A8731A")]
        case 2: return [Color(hex: "#F4F6F8"), Color(hex: "#C3CBD3"), Color(hex: "#8A949E")]
        case 3: return [Color(hex: "#F2BE8C"), Color(hex: "#C47F43"), Color(hex: "#86512A")]
        default: return nil
        }
    }

    var body: some View {
        ZStack {
            if let medal {
                Circle()
                    .fill(LinearGradient(colors: medal, startPoint: .top, endPoint: .bottom))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.7), lineWidth: 1.5).padding(2))
                    .overlay(Circle().strokeBorder(medal[2], lineWidth: 1.5))
                    .shadow(color: .black.opacity(0.3), radius: 1.5, y: 1)
                Text("\(place)")
                    .font(Theme.font(17, .heavy))
                    .foregroundColor(.white)
                    .shadow(color: medal[2], radius: 0, x: 0, y: 1.5)
            } else {
                Text("\(place)")
                    .font(Theme.font(17, .heavy))
                    .foregroundColor(textColor)
            }
        }
        .frame(width: 30, height: 30)
    }
}

/// A lane with a small running bug.
struct RaceTrack: View {
    let progress: Double
    let isPlayer: Bool
    let label: String

    var body: some View {
        GeometryReader { geo in
            let p = CGFloat(min(1, max(0, progress)))
            ZStack(alignment: .leading) {
                KitProgressBar(value: Double(p), fill: isPlayer ? .green : .gold, height: 18)
                BugShape(species: isPlayer ? .ladybug : .ant)
                    .frame(width: 22, height: 22)
                    .rotationEffect(.degrees(90))
                    .offset(x: max(0, geo.size.width * p - 20))
                Text(label)
                    .font(Theme.font(10, .heavy))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.6), radius: 1)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 6)
            }
        }
        .frame(height: 18)
    }
}
