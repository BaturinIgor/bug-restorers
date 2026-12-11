//
//  BoardMilestonesView.swift
//  UI
//
//  "Museum Walk" reward road under the board (replaces the paged chest track on this screen): one compact panel,
//  no paging and no scroll.
//    • top row: the next stop (painted chest, "Lap 20 reward" / "Grand prize", its reward icons, "13/20"),
//      or a green "Claim" when the clock guard held rewards;
//    • below: the current segment of the road (the last reached stop and the next three) on a progress bar;
//    • right: the lap-100 grand prize medallion (Golden Ladybug), always visible as the long goal.
//  Stops = the lap tiers (lap_1 ... lap_goal) merged with the lap milestones (BoardMilestones.swift); a lap that
//  is both shows the sum. Tap any stop or the medallion for its popup (`BoardStopPopup`).
//

import SwiftUI

/// One stop of the board's reward road.
struct BoardStop: Identifiable, Equatable {
    var lap: Int
    var reward: RewardBundle
    /// Bonus dice rolls of a milestone.
    var rolls: Int = 0
    /// Lap tier id (`lap_k`) when the stop is a lap tier.
    var tierId: String? = nil
    var milestone = false
    /// The last milestone (lap 100): the super-rare grand prize.
    var grand = false
    /// The lap goal of the event (Valentine skin in that edition).
    var goalPrize = false

    var id: Int { lap }

    /// An EventTier stand-in for the shared chest art.
    var tier: EventTier { EventTier(id: tierId ?? "milestone_\(lap)", threshold: lap, reward: reward, track: "main") }

    var title: String { grand ? L("board.grand_prize") : LF("board.lap_reward", lap) }
}

@MainActor
enum BoardLadder {
    static func stops(_ events: LiveEvents, _ e: LiveEventDef) -> [BoardStop] {
        let goal = BoardRules.lapsGoal(e)
        var map: [Int: BoardStop] = [:]
        for t in events.tiers(for: e) where t.track == "main" {
            map[t.threshold] = BoardStop(lap: t.threshold, reward: t.reward, tierId: t.id, goalPrize: t.threshold >= goal)
        }
        let ms = events.boardMilestones(e)
        let last = ms.last?.lap
        for m in ms {
            var s = map[m.lap] ?? BoardStop(lap: m.lap, reward: .empty)
            s.reward = s.reward + m.reward
            s.rolls += m.rolls
            s.milestone = true
            s.grand = m.lap == last
            map[m.lap] = s
        }
        return map.values.sorted { $0.lap < $1.lap }
    }

    static func grandSkinId(_ e: LiveEventDef?, stop: BoardStop?) -> String {
        stop?.reward.skins.first ?? BoardMilestones.grandSkin
    }
}

// MARK: - Track

struct BoardMilestoneTrack: View {
    let event: LiveEventDef
    /// Bumped by the screen on a lap / milestone: the panel bounces and its rim flashes gold.
    var pulse: Int = 0
    var onTap: (BoardStop) -> Void
    @ObservedObject private var events = LiveEvents.shared
    @State private var claimBurst = 0
    @State private var pulseGlow: Double = 0
    @State private var pulseScale: CGFloat = 1

    static let height: CGFloat = 80

    var body: some View {
        let laps = events.boardState(event).laps
        let stops = BoardLadder.stops(events, event)
        let next = stops.first { $0.lap > laps }
        let grand = stops.last { $0.grand }
        let held = !events.claimableTiers(for: event).isEmpty || !events.pendingBoardMilestones(event).isEmpty
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                nextRow(next: next ?? stops.last, laps: laps, done: next == nil, held: held)
                    .frame(height: 32)
                segment(stops: stops, laps: laps)
                    .frame(height: 30)
            }
            if let grand {
                Button {
                    SoundEngine.shared.play(.click)
                    Haptics.shared.selection()
                    onTap(grand)
                } label: {
                    BoardGrandMedallion(skin: BoardLadder.grandSkinId(event, stop: grand), lap: grand.lap,
                                        reached: laps >= grand.lap, near: next?.grand == true, size: 50)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(grand.title))
            }
        }
        .frame(height: Self.height - 12)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: "#3B2A1E").opacity(0.92), Color(hex: "#1E140D").opacity(0.92)],
                                         startPoint: .top, endPoint: .bottom))
                WinterRewardPanelBackground(event: event, cornerRadius: 18)
            }
            .allowsHitTesting(false)
        )
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 2)
            .allowsHitTesting(false))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Theme.goldLight, lineWidth: 4)
                .shadow(color: Theme.goldLight, radius: 8)
                .opacity(pulseGlow)
                .allowsHitTesting(false)
        )
        .shadow(color: .black.opacity(0.35), radius: 5, y: 3)
        .scaleEffect(pulseScale)
        .onChange(of: pulse) { _ in
            guard !SnapshotMode.isActive else { return }
            pulseGlow = 1
            withAnimation(.easeOut(duration: 0.9)) { pulseGlow = 0 }
            withAnimation(.spring(response: 0.18, dampingFraction: 0.45)) { pulseScale = 1.04 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { pulseScale = 1 }
            }
        }
    }

    /// The next stop: chest, title, reward icons and "laps / lap" (or Claim).
    @ViewBuilder
    private func nextRow(next: BoardStop?, laps: Int, done: Bool, held: Bool) -> some View {
        if let next {
            HStack(spacing: 8) {
                Button {
                    SoundEngine.shared.play(.click)
                    Haptics.shared.selection()
                    onTap(next)
                } label: {
                    HStack(spacing: 8) {
                        MinigameChest(tier: next.tier, isLast: next.grand || next.goalPrize,
                                      look: done ? .open : .locked, size: 32)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(next.title)
                                .font(Theme.font(13, .heavy))
                                .foregroundColor(.white)
                                .shadow(color: .black.opacity(0.6), radius: 1, y: 1)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            HStack(spacing: 6) {
                                if !next.reward.isEmpty {
                                    BoardRewardBadge(reward: next.reward, iconSize: 14)
                                }
                                if next.rolls > 0 {
                                    HStack(spacing: 2) {
                                        EventTokenIcon(size: 16, event: event)
                                        Text("+\(next.rolls)")
                                            .font(Theme.display(12))
                                            .foregroundColor(.white)
                                            .shadow(color: .black.opacity(0.7), radius: 1, y: 1)
                                            .fixedSize()
                                    }
                                }
                            }
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(next.title))
                Spacer(minLength: 4)
                if held {
                    PrimaryButton(L("common.claim"), art: "ui_gift", kind: .green, fontSize: 14) { claim() }
                        .fixedSize()
                        .juicePulse(true, amount: 0.05)
                        .overlay(SparkBurst(trigger: claimBurst, count: 24, color: Theme.goldLight, speed: 170, confetti: true)
                            .allowsHitTesting(false))
                } else {
                    Text("\(min(laps, next.lap))/\(next.lap)")
                        .font(Theme.display(16))
                        .foregroundColor(Theme.goldLight)
                        .shadow(color: .black.opacity(0.7), radius: 1, y: 1)
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                }
            }
        }
    }

    /// Current segment: the last reached stop and the next three on a progress bar.
    private func segment(stops: [BoardStop], laps: Int) -> some View {
        let nextIdx = stops.firstIndex { $0.lap > laps } ?? stops.count
        let from = max(0, nextIdx - 1)
        let window = Array(stops[min(from, stops.count)..<min(stops.count, from + 4)])
        let lo = nextIdx == 0 ? 0 : (window.first?.lap ?? 0)
        let hi = max(lo + 1, window.last?.lap ?? lo + 1)
        return GeometryReader { geo in
            let w = geo.size.width
            let marker: CGFloat = 20
            let inset = marker / 2
            let span = max(1, w - marker)
            let fill = Double(min(max(laps, lo), hi) - lo) / Double(hi - lo)
            ZStack(alignment: .topLeading) {
                ProgressBar(value: fill, height: 8, tint: Theme.green)
                    .frame(width: span, height: 8)
                    .position(x: inset + span / 2, y: marker / 2)
                ForEach(window) { stop in
                    let x = inset + span * CGFloat(stop.lap - lo) / CGFloat(hi - lo)
                    let reached = laps >= stop.lap
                    Button {
                        SoundEngine.shared.play(.click)
                        Haptics.shared.selection()
                        onTap(stop)
                    } label: {
                        VStack(spacing: 0) {
                            MinigameChest(tier: stop.tier, isLast: stop.grand || stop.goalPrize,
                                          look: reached ? .open : .locked, size: marker)
                            Text("\(stop.lap)")
                                .font(Theme.display(12))
                                .foregroundColor(reached ? Theme.goldLight : .white)
                                .shadow(color: .black.opacity(0.8), radius: 1, y: 1)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        .frame(width: 30)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .position(x: x, y: geo.size.height / 2)
                    .accessibilityLabel(Text(stop.title))
                }
            }
        }
    }

    private func claim() {
        var r = events.claimPending(event)
        r = r + events.claimBoardMilestones(event)
        guard !r.isEmpty else { return }
        claimBurst += 1
        SoundEngine.shared.play(.coin)
        Haptics.shared.success()
        AppRouter.shared.showToast(L("common.reward_received"))
        if r.packs.values.reduce(0, +) > 0 { AppRouter.shared.push(.packOpen) }
    }
}

// MARK: - Grand prize medallion

/// Gold medallion with the lap-100 skin (its painted art, else the ladybug sprite gilded) and the lap badge.
struct BoardGrandMedallion: View {
    let skin: String
    let lap: Int
    var reached = false
    /// The grand prize is the next stop: gentle pulse.
    var near = false
    var size: CGFloat = 50

    var body: some View {
        VStack(spacing: -size * 0.12) {
            ZStack {
                if reached || near {
                    Circle()
                        .fill(RadialGradient(colors: [Theme.goldLight.opacity(0.8), Theme.goldLight.opacity(0)],
                                             center: .center, startRadius: 2, endRadius: size * 0.75))
                        .frame(width: size * 1.45, height: size * 1.45)
                }
                Circle().fill(Theme.goldGradient)
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: "#5A3B12"), Color(hex: "#24160A")],
                                         center: .center, startRadius: 1, endRadius: size * 0.45))
                    .padding(size * 0.08)
                Circle().strokeBorder(Theme.goldDark, lineWidth: 1.5)
                bug
                    .frame(width: size * 0.72, height: size * 0.72)
                    .shadow(color: .black.opacity(0.45), radius: 2, y: 1.5)
            }
            .frame(width: size, height: size)
            Text("\(lap)")
                .font(Theme.display(13))
                .foregroundColor(Theme.ink)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 7)
                .padding(.vertical, 1)
                .background(Capsule().fill(Theme.goldGradient))
                .overlay(Capsule().strokeBorder(Theme.goldDark, lineWidth: 1))
        }
        .juicePulse(near && !reached, amount: 0.05)
    }

    @ViewBuilder private var bug: some View {
        if BugSprites.has(skin), let img = BugSprites.image(skin, pose: "master") {
            img.resizable().aspectRatio(contentMode: .fit)
        } else if let img = BugSprites.image("ladybug", pose: "master") {
            // No painted Golden Ladybug yet: the ladybug sprite gilded.
            img.resizable().aspectRatio(contentMode: .fit)
                .saturation(0)
                .colorMultiply(Color(hex: "#FFD25A"))
                .brightness(0.05)
        } else {
            Circle().fill(Theme.goldGradient).padding(size * 0.1)
        }
    }
}

// MARK: - Popup

/// What a stop gives (tap on the road, or right after a milestone is reached).
struct BoardStopPopup: View {
    let event: LiveEventDef
    let stop: BoardStop
    let reached: Bool
    let onClose: () -> Void

    var body: some View {
        Popup(title: stop.title, onClose: onClose) {
            VStack(spacing: 12) {
                if stop.grand {
                    BoardGrandMedallion(skin: BoardLadder.grandSkinId(event, stop: stop), lap: stop.lap,
                                        reached: reached, near: !reached, size: 104)
                    if let id = stop.reward.skins.first, let def = SkinCatalog.skin(id) {
                        Text(def.name)
                            .font(Theme.heading(20))
                            .foregroundColor(Theme.ink)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                    }
                } else {
                    MinigameChest(tier: stop.tier, isLast: stop.goalPrize, look: reached ? .open : .locked, size: 96)
                }
                if !stop.reward.isEmpty {
                    RewardRow(reward: stop.reward, iconSize: 28)
                }
                if stop.rolls > 0 {
                    HStack(spacing: 6) {
                        EventTokenIcon(size: 30, event: event)
                        Text(LF("board.buy", stop.rolls))
                            .font(Theme.display(20))
                            .foregroundColor(Theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
                PrimaryButton(L("common.ok"), kind: .green, fullWidth: true, action: onClose)
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 6)
        }
    }
}
