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
        let joined = events.race?.eventId == event.id
        let race = joined ? events.race : nil
        VStack(spacing: 8) {
            EventHeader(event: event, onClose: onClose)
            // Podium + two rows + chests fit an iPhone SE; the scroll is only a fallback for huge text sizes.
            EvFitOrScroll {
                VStack(spacing: 12) {
                    if let race {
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
                    } else {
                        joinPanel
                    }
                    rewardChests(race: race)
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 12)
            }
        }
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .eventBackground(event)
    }

    private static let lobbyAvatars: [AvatarParams] = (0..<5).map { i in
        AvatarParams(hue: Double(i) * 0.19, accentHue: Double(i) * 0.31, pattern: i, shape: i % 4, initials: "")
    }
    private static let lobbySprites: [String?] = ProceduralAvatar.distinctSprites(lobbyAvatars)

    private var joinPanel: some View {
        VStack(spacing: 12) {
            ZStack {
                if UIKitArt.has("ev_race") {
                    KitImage(name: "ev_race").frame(width: 86, height: 86)
                        .shadow(color: .black.opacity(0.35), radius: 4, y: 3)
                }
            }
            // Review r10: five painted rivals side by side (no overlapping letter discs), all different.
            HStack(spacing: 4) {
                ForEach(0..<5, id: \.self) { i in
                    ProceduralAvatar(params: Self.lobbyAvatars[i], size: 48, sprite: Self.lobbySprites[i])
                }
            }
            Text(LF("race.description", events.goal(for: event)))
                .font(Theme.bodyFont)
                .foregroundColor(Theme.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            // Round 14 (honesty): the rivals are bots, said plainly in the rules.
            Text(L("rivals.note"))
                .font(Theme.font(13, .bold))
                .foregroundColor(Theme.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            PrimaryButton(L("race.join"), art: "medal_checkered", kind: .green, fullWidth: true) {
                events.join(event)
                Haptics.shared.success()
            }
            .disabled(!event.isActive(at: events.now))
        }
        .creamPanel()
    }

    private func finishedPanel(place: Int, race: RaceState) -> some View {
        HStack(spacing: 12) {
            Group {
                if place <= 3 {
                    EvPlaceMedal(place: place, size: 64)
                } else {
                    SymbolArt("flag.checkered", art: "medal_checkered", size: 40, color: Theme.inkSoft)
                }
            }
            .frame(width: 64, height: 64)
            VStack(spacing: 8) {
                Text(LF("race.place", place))
                    .font(Theme.display(22))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(Theme.ink)
                if !race.rewardClaimed && place <= 3 {
                    PrimaryButton(L("events.claim"), art: PlaceChest.art(place), kind: .green, fullWidth: true, fontSize: 18) {
                        if let r = events.claimRaceReward() {
                            SoundEngine.shared.play(.win)
                            AppRouter.shared.showToast(L("common.reward_received"))
                            if r.packs.values.reduce(0, +) > 0 { AppRouter.shared.push(.packOpen) }
                        }
                    }
                    .juicePulse(true, amount: 0.03)
                } else {
                    PrimaryButton(L("common.close"), kind: .secondary, fullWidth: true, fontSize: 18) {
                        events.dismissFinishedRace()
                        onClose()
                    }
                }
            }
        }
        .creamPanel(padding: 12)
    }

    /// Taller than an iPhone SE / 8 (Pro, Pro Max, iPad): the prize row grows into the empty bottom third
    /// (F2P review r11); on SE it keeps the compact size so the screen still fits without scrolling.
    private static var largePrizes: Bool { UIScreen.main.bounds.height >= 800 }

    /// Chest per rewarded place (gold / silver / wood) with the reward under it; the player's current place glows.
    private func rewardChests(race: RaceState?) -> some View {
        let p = events.progress(for: event)
        let places = events.tiers(for: event).filter { $0.id.hasPrefix("place_") }
        let myPlace = race?.finalPlace ?? (race != nil ? events.raceStandings().first(where: { $0.isPlayer })?.place : nil)
        let claimable = events.claimableTiers(for: event)
        return VStack(spacing: 8) {
            if !claimable.isEmpty {
                PrimaryButton(L("events.claim"), art: "ui_chest_gold", kind: .green, fullWidth: true) {
                    let r = events.claimPending(event)
                    if !r.isEmpty {
                        SoundEngine.shared.play(.coin)
                        AppRouter.shared.showToast(L("common.reward_received"))
                        if r.packs.values.reduce(0, +) > 0 { AppRouter.shared.push(.packOpen) }
                    }
                }
            }
            HStack(spacing: 8) {
                ForEach(places) { tier in
                    PlaceChestTile(place: tier.threshold, reward: tier.reward,
                                   highlighted: myPlace == tier.threshold,
                                   claimed: p.claimedTiers.contains(tier.id),
                                   large: Self.largePrizes)
                }
            }
        }
    }

    private func standings(goal: Int) -> some View {
        let list = events.raceStandings()
        let top = list.filter { $0.place <= 3 }.sorted { $0.place < $1.place }
        let others = list.filter { $0.place > 3 }
        let podiumSprites = ProceduralAvatar.distinctSprites(top.map { $0.avatar })
        // Places 1-3 stand on a podium with painted medals; the rest are slim rows (rivals blue, the player gold).
        let panelArt = UIKitArt.has("panel_blue") && UIKitArt.has("panel_gold")
        return VStack(spacing: 8) {
            EvPodium(count: top.count) { place in
                if let entry = top.first(where: { $0.place == place }) {
                    EvPodiumSlot(place: place, name: entry.name, score: "\(entry.progress)/\(goal)",
                               highlighted: entry.isPlayer) {
                        ProceduralAvatar(params: entry.avatar, size: place == 1 ? 54 : 44,
                                         sprite: top.firstIndex(where: { $0.place == place }).flatMap { podiumSprites[$0] })
                    }
                    .overlay(alignment: .top) { if entry.isPlayer { overtakeBadge.offset(y: -14) } }
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Theme.green)
                            .opacity(entry.isPlayer ? overtakeGlow : 0)
                            .allowsHitTesting(false)
                    )
                }
            }
            .padding(.top, 10)
            .padding(.bottom, 8)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.black.opacity(0.35))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.gold.opacity(0.6), lineWidth: 1.5))
            )

            ForEach(others) { entry in
                let text = entry.isPlayer || !panelArt ? Theme.ink : Color.white
                HStack(spacing: 8) {
                    RacePlaceBadge(place: entry.place, textColor: text)
                    ProceduralAvatar(params: entry.avatar, size: 32)
                    Text(entry.name)
                        .font(Theme.font(14, .heavy))
                        .foregroundColor(text)
                        .shadow(color: .black.opacity(entry.isPlayer || !panelArt ? 0 : 0.4), radius: 0, x: 0, y: 1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(width: 74, alignment: .leading)
                    RaceTrack(progress: Double(entry.progress) / Double(max(1, goal)), isPlayer: entry.isPlayer,
                              label: "\(entry.progress)/\(goal)")
                    if entry.finishedAt != nil {
                        SymbolArt("flag.checkered", art: "medal_checkered", size: 14, color: text)
                    }
                }
                .colorPanel(entry.isPlayer ? "panel_gold" : "panel_blue", padding: 4)
                .scaleEffect(entry.isPlayer ? 1.02 : 1)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Theme.green)
                        .opacity(entry.isPlayer ? overtakeGlow : 0)
                        .allowsHitTesting(false)
                )
                .overlay(alignment: .topTrailing) {
                    if entry.isPlayer { overtakeBadge.offset(x: -6, y: -10) }
                }
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.75), value: list.map(\.id))
        .onAppear { checkOvertake(list.first(where: { $0.isPlayer })?.place) }
        .onChange(of: list.first(where: { $0.isPlayer })?.place) { checkOvertake($0) }
    }

    @ViewBuilder
    private var overtakeBadge: some View {
        if overtake > 0 {
            HStack(spacing: 3) {
                PaintedGlyph(systemName: "arrow.up")
                Text(L("race.overtake"))
            }
            .font(Theme.font(12, .heavy))
            .foregroundColor(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(Theme.greenDark))
            .transition(.scale.combined(with: .opacity))
        }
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
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.6), radius: 1)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 6)
            }
        }
        .frame(height: 18)
    }
}
