//
//  BoardEventView.swift
//  UI
//
//  event_board "Museum Walk" (LiveEventsDigBoard.swift, art 292-299): a 28-tile ring on an 8x8 grid, a ladybug
//  token and a dice in the middle. Roll -> the dice tumbles (dice_tilt / dice_tumble / dice_land, pips drawn
//  here) -> the token hops tile by tile -> shortcut / step back -> tile effect toast. Valentine edition:
//  banner_valentine and the card_bg_valentine reward panel. Every ring tile is board_* art (board_finish on the
//  start tile in the last lap, EventMinigamesFix.swift); every image falls back to a drawn shape.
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

    @State private var popup: MinigamePopup? = nil
    /// Dice landed: ring flash around the dice.
    @State private var landFlash = 0
    /// Token landed on a reward tile: sparks at the token.
    @State private var tileBurst = 0

    private var canBuy: Bool { event.isActive(at: events.now) && events.tokenPacksLeft(event) > 0 }

    var body: some View {
        let state = events.boardState(event)
        let goal = BoardRules.lapsGoal(event)
        VStack(spacing: 8) {
            EventHeader(event: event, onClose: onClose)
            // One screen: HUD, the board as big as it fits, the lap chests. How-to and the roll pack live in popups.
            VStack(spacing: 10) {
                MinigameHUD(event: event, canBuy: canBuy, popup: $popup) {
                    MinigamePill(text: LF("board.lap", min(state.laps + 1, goal), goal), art: "board_start")
                }
                board(state: state)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                MinigameRewardTrack(event: event, popup: $popup)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
        .eventBackground(event)
        .minigamePopups(event: event, popup: $popup, howKey: "board.how",
                        buyTitle: LF("board.buy", events.tokenPackSize(event)), canBuy: canBuy, shopSource: "board_gems",
                        tierTitle: { LF("board.lap_reward", $0.threshold) },
                        grand: { EmptyView() })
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
        let goal = BoardRules.lapsGoal(event)
        return GeometryReader { geo in
            let cell = geo.size.width / CGFloat(n)
            ZStack {
                ForEach(0..<BoardRules.path.count, id: \.self) { i in
                    let p = BoardRules.gridPosition(i)
                    BoardTileArt(name: BoardTileArtName.name(i, laps: state.laps, goal: goal))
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
                // Sparks where the token lands on a reward tile.
                SparkBurst(trigger: tileBurst, count: 16, color: Theme.goldLight, speed: 130)
                    .frame(width: cell, height: cell)
                    .position(x: (CGFloat(at.col) + 0.5) * cell, y: (CGFloat(at.row) + 0.5) * cell)
                // Centre: dice (tap it to roll too), roll button, lap reward.
                VStack(spacing: cell * 0.16) {
                    ZStack {
                        RingFlash(trigger: landFlash, color: Theme.goldLight)
                            .frame(width: cell * 2.4, height: cell * 2.4)
                        dice(size: cell * 1.8)
                            .onTapGesture { roll() }
                    }
                    .frame(height: cell * 1.9)
                    if state.doubleNext {
                        Text(L("board.tile.double"))
                            .font(Theme.display(14))
                            .foregroundColor(Theme.goldLight)
                            .shadow(color: .black.opacity(0.7), radius: 1.5, y: 1)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    PrimaryButton(L("board.roll"), art: "token_dice_1", kind: .green, fontSize: min(22, cell * 0.5)) { roll() }
                        .disabled(rolling)
                        .opacity(rolling ? 0.75 : 1)
                        .juicePulse(!rolling && events.eventTokenCount(event) > 0, amount: 0.04)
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
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [Color.black.opacity(0.35), Color.black.opacity(0.2)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 2.5))
        .shadow(color: .black.opacity(0.35), radius: 6, y: 4)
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
                .minimumScaleFactor(0.7)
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
            landFlash += 1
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
            tileBurst += 1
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
