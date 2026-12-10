//
//  BoardEventView.swift
//  UI
//
//  event_board "Museum Walk" (LiveEventsDigBoard.swift, art 292-299): a 28-tile ring on an 8x8 grid, a ladybug
//  token and a dice in the middle. Roll -> the dice tumbles (dice_tilt / dice_tumble / dice_land, pips drawn
//  here) -> the token hops tile by tile -> shortcut / step back -> tile effect toast. Valentine edition:
//  banner_valentine and the card_bg_valentine reward panel. Every image falls back to a drawn shape.
//

import SwiftUI

struct BoardEventView: View {
    let event: LiveEventDef
    let onClose: () -> Void
    @ObservedObject private var events = LiveEvents.shared
    /// Tile the token is drawn on (animated separately from the saved position).
    @State private var shownTile: Int? = nil
    @State private var diceFrame = "dice_front"
    @State private var diceValue = 1
    @State private var rolling = false
    @State private var lapBurst = 0

    var body: some View {
        let state = events.boardState(event)
        let goal = BoardRules.lapsGoal(event)
        VStack(spacing: 10) {
            EventHeader(event: event, onClose: onClose)
            ScrollView {
                VStack(spacing: 14) {
                    // The header above already names the event: art only, no duplicated title.
                    EventThemeBanner(event: event)
                    HStack {
                        // Dark pill so the lap counter reads on any theme backdrop.
                        Text(LF("board.lap", min(state.laps + 1, goal), goal))
                            .font(Theme.display(18))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.black.opacity(0.62)))
                            .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.6), lineWidth: 1))
                        Spacer()
                        HStack(spacing: 4) {
                            EventTokenIcon(size: 28, event: event)
                            Text("\(events.eventTokenCount(event))")
                                .font(Theme.display(18))
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                                .foregroundColor(Theme.ink)
                                .monospacedDigit()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Theme.cream))
                        .accessibilityElement(children: .combine)
                    }
                    board(state: state)
                    // Readable on the light marble floor: light text on a dark plate (was grey on grey).
                    Text(L("board.how"))
                        .font(Theme.font(13, .bold))
                        .foregroundColor(Theme.textOnDark)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.55)))
                    if event.isActive(at: events.now) && events.tokenPacksLeft(event) > 0 {
                        GemPriceButton(price: events.tokenPackGems(event), kind: .secondary, fontSize: 15, fullWidth: true,
                                       title: LF("board.buy", events.tokenPackSize(event)),
                                       leadingArt: EventArt.tokenName(event, amount: EventArt.packTokenAmount(events.tokenPackSize(event)))) {
                            events.buyTokenPack(event)
                        } onShort: {
                            AppRouter.shared.openShop(source: "board_gems")
                        }
                    }
                    EventTiersList(event: event)
                }
                .padding(16)
            }
        }
        .eventBackground(event)
        .onDisappear { SoundEngine.shared.playEventMusic(theme: nil) }
        .onAppear {
            SoundEngine.shared.playEventMusic(theme: "board")
            events.startTokenEvent(event)
            diceValue = max(1, events.boardState(event).lastRoll)
        }
    }

    // MARK: Board

    private func board(state: DiceBoardProgress) -> some View {
        let n = BoardRules.ring
        return GeometryReader { geo in
            let cell = geo.size.width / CGFloat(n)
            ZStack {
                ForEach(0..<BoardRules.path.count, id: \.self) { i in
                    let p = BoardRules.gridPosition(i)
                    let tile = BoardRules.path[i]
                    DigArt(name: tile.art, fallback: nil, tint: Theme.creamDark)
                        .frame(width: cell * 0.94, height: cell * 0.94)
                        .position(x: (CGFloat(p.col) + 0.5) * cell, y: (CGFloat(p.row) + 0.5) * cell)
                        .accessibilityHidden(true)
                }
                // Token: a ladybug (sprite art, vector fallback) hopping along the ring.
                let at = BoardRules.gridPosition(shownTile ?? state.position)
                SpriteBugView(species: .ladybug, animated: !SnapshotMode.isActive)
                    .frame(width: cell * 0.8, height: cell * 0.8)
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
                    .position(x: (CGFloat(at.col) + 0.5) * cell, y: (CGFloat(at.row) + 0.3) * cell)
                    .animation(.spring(response: 0.22, dampingFraction: 0.6), value: shownTile)
                    .allowsHitTesting(false)
                // Centre: dice, roll button, lap reward.
                VStack(spacing: 8) {
                    dice(size: cell * 1.6)
                    if state.doubleNext {
                        Text(L("board.tile.double"))
                            .font(Theme.font(13, .heavy))
                            .foregroundColor(Theme.goldLight)
                    }
                    PrimaryButton(L("board.roll"), systemImage: "dice.fill", kind: .green, fontSize: 18) { roll() }
                        .disabled(rolling)
                    nextLapReward(state: state)
                        .frame(maxWidth: cell * 5.4)
                }
                .frame(width: cell * 6, height: cell * 6)
                .position(x: CGFloat(n) * cell / 2, y: CGFloat(n) * cell / 2)
                SparkBurst(trigger: lapBurst, count: 30, color: Theme.goldLight, speed: 200, confetti: true)
                    .allowsHitTesting(false)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.black.opacity(0.25)))
    }

    private func dice(size: CGFloat) -> some View {
        ZStack {
            if UIKitArt.has(diceFrame) {
                KitImage(name: diceFrame)
            } else {
                RoundedRectangle(cornerRadius: size * 0.2)
                    .fill(Theme.cream)
                    .overlay(RoundedRectangle(cornerRadius: size * 0.2).strokeBorder(Theme.ink, lineWidth: 3))
                    .rotationEffect(.degrees(diceFrame == "dice_front" ? 0 : 25))
            }
            if diceFrame == "dice_front" || diceFrame == "dice_land" {
                DicePips(value: diceValue)
                    .frame(width: size * 0.5, height: size * 0.5)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(Text("\(diceValue)"))
    }

    /// Reward of the next lap (Valentine: on the card_bg_valentine scene).
    private func nextLapReward(state: DiceBoardProgress) -> some View {
        let goal = BoardRules.lapsGoal(event)
        let next = min(goal, state.laps + 1)
        let reward = BoardRules.lapReward(next, goal: goal, valentine: BoardRules.isValentine(event))
        return VStack(spacing: 2) {
            Text(next >= goal ? L("board.grand_prize") : LF("board.lap_reward", next))
                .font(Theme.font(12, .heavy))
                .foregroundColor(EventArt.rewardPanel(event) == nil ? Theme.ink : .white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            RewardRow(reward: reward, iconSize: 14, textColor: EventArt.rewardPanel(event) == nil ? Theme.ink : .white)
        }
        .padding(6)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(Theme.cream.opacity(EventArt.rewardPanel(event) == nil ? 0.9 : 0))
                WinterRewardPanelBackground(event: event, cornerRadius: 12)
            }
        )
    }

    // MARK: Roll

    private func roll() {
        guard !rolling else { return }
        let before = events.boardState(event)
        guard let move = events.rollBoardDice(event) else {
            Haptics.shared.warning()
            AppRouter.shared.showToast(L("board.no_rolls"))
            return
        }
        if SnapshotMode.isActive {
            diceValue = move.roll
            shownTile = nil
            return
        }
        rolling = true
        shownTile = before.position
        Task { @MainActor in
            // Dice: tilt -> tumble x3 -> land -> front with the pips.
            SoundEngine.shared.play(event: .diceRoll)
            for f in ["dice_tilt", "dice_tumble", "dice_tilt", "dice_tumble"] {
                diceFrame = f
                diceValue = Int.random(in: 1...6)
                Haptics.shared.light()
                try? await Task.sleep(nanoseconds: 90_000_000)
            }
            diceFrame = "dice_land"
            diceValue = move.roll
            Haptics.shared.medium()
            SoundEngine.shared.play(event: .diceLand)
            try? await Task.sleep(nanoseconds: 220_000_000)
            diceFrame = "dice_front"
            // Hop tile by tile.
            let n = BoardRules.path.count
            for k in 1...move.steps {
                shownTile = (move.from + k) % n
                SoundEngine.shared.play(event: .boardHop, volume: 0.7)
                Haptics.shared.selection()
                if shownTile == 0 { lapBurst += 1 }
                try? await Task.sleep(nanoseconds: 160_000_000)
            }
            if move.to != move.landed {
                try? await Task.sleep(nanoseconds: 150_000_000)
                shownTile = move.to
                SoundEngine.shared.play(.whoosh)
                if move.to < move.landed && move.tile == .arrow { lapBurst += 1 }
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
            feedback(move)
            shownTile = nil
            rolling = false
        }
    }

    private func feedback(_ move: BoardMove) {
        if move.lapsCompleted > 0 {
            SoundEngine.shared.play(.fanfare)
            Haptics.shared.play(.win)
            AppRouter.shared.showToast(L("board.lap_done"))
            return
        }
        let text: String?
        switch move.tile {
        case .arrow: text = L("board.tile.shortcut")
        case .back: text = L("board.tile.back")
        case .trap: text = move.coinsLost > 0 ? LF("board.tile.trap", move.coinsLost) : nil
        case .double: text = L("board.tile.double")
        case .dice: text = L("board.tile.extra")
        case .key: text = LF("board.tile.key", events.boardState(event).keys, BoardRules.keysForChest)
        case .mystery: text = move.extraRoll ? L("board.tile.extra") : nil
        default: text = nil
        }
        if !move.reward.isEmpty {
            SoundEngine.shared.play(.coin)
            Haptics.shared.success()
        } else if move.tile == .trap {
            SoundEngine.shared.play(.fail)
            Haptics.shared.error()
        }
        if let text { AppRouter.shared.showToast(text) }
        if move.reward.packs.values.reduce(0, +) > 0 { AppRouter.shared.push(.packOpen) }
    }
}

/// Dice pips (1...6) drawn in code over the blank dice art.
struct DicePips: View {
    let value: Int

    private var spots: [(CGFloat, CGFloat)] {
        let l: CGFloat = 0.18, m: CGFloat = 0.5, r: CGFloat = 0.82
        switch value {
        case 1: return [(m, m)]
        case 2: return [(l, l), (r, r)]
        case 3: return [(l, l), (m, m), (r, r)]
        case 4: return [(l, l), (r, l), (l, r), (r, r)]
        case 5: return [(l, l), (r, l), (m, m), (l, r), (r, r)]
        default: return [(l, l), (r, l), (l, m), (r, m), (l, r), (r, r)]
        }
    }

    var body: some View {
        GeometryReader { geo in
            let d = geo.size.width * 0.22
            ForEach(Array(spots.enumerated()), id: \.offset) { _, s in
                Circle()
                    .fill(Color(hex: "#B3261E"))
                    .frame(width: d, height: d)
                    .position(x: s.0 * geo.size.width, y: s.1 * geo.size.height)
            }
        }
    }
}
