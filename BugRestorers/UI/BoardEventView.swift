//
//  BoardEventView.swift
//  UI
//
//  event_board "Museum Walk" (LiveEventsDigBoard.swift, art 292-299): a 28-tile ring on an 8x8 grid, a ladybug
//  token and a dice in the middle. Roll -> the dice jumps and tumbles through its faces (dice_tilt / dice_tumble /
//  dice_front with random pips) -> lands (dice_land, ring flash) -> the token hops tile by tile (arc jump with
//  squash and stretch, a dust puff, hop sound + haptic per tile) -> shortcut / step back as one big jump -> the
//  landing tile bursts, "+30" rises from it, a reward card shows what was won and the reward flies into the
//  "last rewards" ticker under the board. Passing START: confetti, "Lap complete!" ribbon, the lap pill and the
//  chest track pulse.
//  Ring tiles keep their board_* art with a rarity rim (EventMinigamesFix.swift); tap a tile to see what it holds.
//  Under the board: the reward road (BoardMilestonesView.swift): next stop with a progress bar, the current segment
//  and the lap-100 grand prize medallion; reaching a lap milestone plays confetti + its ribbon, then its reward popup.
//  The first visit of a UTC day grants the free daily rolls (BoardMilestones.swift).
//  Economy and rules are untouched: everything here is presentation of `rollBoardDice`'s BoardMove.
//  Animations are withAnimation steps sequenced by one cancellable Task (cancelled on disappear).
//

import SwiftUI

struct BoardEventView: View {
    let event: LiveEventDef
    let onClose: () -> Void
    @ObservedObject private var events = LiveEvents.shared
    @ObservedObject private var storeService = StoreService.shared
    private static let space = "boardEventScreen"

    /// Tile the token is drawn on while it moves (nil = the saved position).
    @State private var shownTile: Int? = nil
    @State private var tokenLift: CGFloat = 0
    @State private var squash = CGSize(width: 1, height: 1)
    @State private var puffTile = 0
    @State private var puffTrigger = 0

    @State private var diceFrame = "dice_front"
    @State private var diceValue = 1
    @State private var diceSpin: Double = 0
    @State private var diceLift: CGFloat = 0
    @State private var diceScale: CGFloat = 1
    @State private var rolling = false
    @State private var rollTask: Task<Void, Never>? = nil
    @State private var presentTask: Task<Void, Never>? = nil

    @State private var popup: MinigamePopup? = nil
    /// Dice landed: ring flash around the dice.
    @State private var landFlash = 0
    /// Token landed: sparks (reward) and a ring at the landing tile.
    @State private var landTile = 0
    @State private var tileBurst = 0
    @State private var tileRing = 0
    /// Passed START.
    @State private var lapBurst = 0
    @State private var lapPop = 0
    @State private var trackPulse = 0
    @State private var lapBanner = false
    @State private var lapBannerID = 0

    /// "+30" rising from the landing tile.
    @State private var floatReward: BoardTickerEntry? = nil
    @State private var floatRise: CGFloat = 0
    @State private var floatScale: CGFloat = 0.4
    @State private var floatOpacity: Double = 0

    /// What the roll gave (centre card), the ticker of the last rewards and the reward flying into it.
    @State private var card: BoardCardInfo? = nil
    @State private var ticker: [BoardTickerEntry] = []
    @State private var pendingEntry: BoardTickerEntry? = nil
    @State private var nextEntryID = 1
    @State private var flight: BoardTickerEntry? = nil
    @State private var flightPos: CGPoint = .zero
    @State private var flightScale: CGFloat = 1
    @State private var frames: [String: CGRect] = [:]

    /// Tapped ring tile (tooltip).
    @State private var tipTile: Int? = nil
    /// Reward road stop shown in a popup (tap on the road, or a milestone just reached).
    @State private var stopPopup: BoardStop? = nil
    /// Ribbon text: "Lap complete!" by default, the milestone title when one is reached.
    @State private var ribbonText: String? = nil
    /// Milestone celebrated last (its packs open when its popup closes).
    @State private var celebratedLap: Int? = nil
    /// Chosen roll multiplier (x1 by default; falls back when the rolls in hand no longer cover it).
    @State private var multiplier = 1

    /// "+" on the rolls chip: a gem pack left, or the App Store bag of rolls (IAP board_rolls) on sale.
    private var canBuy: Bool {
        event.isActive(at: events.now) && (events.tokenPacksLeft(event) > 0 || storeService.isOnSale(.boardRolls))
    }

    var body: some View {
        let state = events.boardState(event)
        let goal = BoardRules.lapsGoal(event)
        ZStack {
            // Tap anywhere outside a tile closes the tile tooltip.
            if tipTile != nil {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { tipTile = nil } }
            }
            VStack(spacing: 6) {
                BoardHeader(event: event, onClose: onClose)
                // One screen: HUD, the board as big as it fits, the last rewards and the lap chests, all one width.
                GeometryReader { geo in
                    let side = boardSide(geo.size)
                    VStack(spacing: 0) {
                        MinigameHUD(event: event, canBuy: canBuy, popup: $popup) {
                            MinigamePill(text: LF("board.lap", min(state.laps + 1, goal), goal), art: "board_start")
                                .modifier(PopBounce(trigger: lapPop))
                        }
                        .frame(width: side)
                        Spacer(minLength: 6)
                        board(state: state, side: side)
                        Spacer(minLength: 6)
                        BoardRewardTicker(entries: ticker, height: Self.tickerHeight)
                            .frame(width: side)
                            .boardFrame("ticker", space: Self.space)
                        Spacer(minLength: 6)
                        // Lap tiers + lap milestones up to the lap-100 grand prize (BoardMilestonesView.swift).
                        BoardMilestoneTrack(event: event, pulse: trackPulse) { stop in
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { stopPopup = stop }
                        }
                        .frame(width: side)
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }
            // The reward flying from the card into the ticker.
            if let f = flight {
                BoardRewardBadge(reward: f.reward, iconSize: 28, negative: f.negative)
                    .scaleEffect(flightScale)
                    .position(flightPos)
                    .allowsHitTesting(false)
                    .zIndex(30)
            }
            if let stop = stopPopup {
                BoardStopPopup(event: event, stop: stop, reached: events.boardState(event).laps >= stop.lap) {
                    closeStopPopup()
                }
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
                .zIndex(40)
            }
        }
        .coordinateSpace(name: Self.space)
        .onPreferenceChange(BoardFrameKey.self) { frames = $0 }
        .eventBackground(event)
        .minigamePopups(event: event, popup: $popup, howKey: "board.how",
                        buyTitle: LF("board.buy", events.tokenPackSize(event)), canBuy: canBuy, shopSource: "board_gems",
                        tierTitle: { LF("board.lap_reward", $0.threshold) },
                        grand: { EmptyView() })
        .onDisappear {
            SoundEngine.shared.playEventMusic(theme: nil)
            rollTask?.cancel()
            presentTask?.cancel()
            rollTask = nil
            presentTask = nil
            rolling = false
            shownTile = nil
            tokenLift = 0
            squash = CGSize(width: 1, height: 1)
            card = nil
            flight = nil
            floatReward = nil
            if let e = pendingEntry { insert(e, animated: false) }
        }
        .onAppear {
            SoundEngine.shared.playEventMusic(theme: "board")
            events.startTokenEvent(event)
            diceValue = max(1, events.boardState(event).lastRoll)
            // Free rolls of the first visit of the day (RC board_milestones.daily_rolls): the chip bounces, a card says how many.
            let daily = events.claimBoardDailyRolls(event)
            if daily > 0 && !SnapshotMode.isActive {
                present(entry: nil, card: BoardCardInfo(tileArt: "board_dice", title: LF("board.buy", daily), reward: nil, negative: false))
            }
        }
    }

    private static let hudHeight: CGFloat = 44
    private static let tickerHeight: CGFloat = 46
    private static let trackHeight: CGFloat = BoardMilestoneTrack.height

    /// Board side: the full width, unless the screen is too short for HUD + board + ticker + track.
    private func boardSide(_ size: CGSize) -> CGFloat {
        let fixed = Self.hudHeight + Self.tickerHeight + Self.trackHeight + 3 * 6
        return max(120, min(size.width, size.height - fixed))
    }

    // MARK: Board

    private func board(state: DiceBoardProgress, side: CGFloat) -> some View {
        let n = BoardRules.ring
        let goal = BoardRules.lapsGoal(event)
        let inner = side - 12
        let cell = inner / CGFloat(n)
        let tokenAt = center(shownTile ?? state.position, cell: cell)
        let mid = CGPoint(x: inner / 2, y: inner / 2)
        return ZStack {
            // Ring tiles: painted board_* art inside a rarity rim; tap for what the tile holds.
            ForEach(0..<BoardRules.path.count, id: \.self) { i in
                let tile = BoardRules.path[i]
                ZStack {
                    BoardTileRim(tier: BoardTileTier.of(tile), size: cell * 0.98)
                    BoardTileArt(name: BoardTileArtName.name(i, laps: state.laps, goal: goal))
                        .frame(width: cell * 0.86, height: cell * 0.86)
                    if tipTile == i {
                        Circle().strokeBorder(Color.white, lineWidth: 2.5).frame(width: cell * 0.98, height: cell * 0.98)
                    }
                }
                .frame(width: cell, height: cell)
                .contentShape(Circle())
                .onTapGesture { tapTile(i) }
                .position(center(i, cell: cell))
                .accessibilityHidden(true)
            }
            // Landing effects.
            Group {
                RingFlash(trigger: tileRing, color: Theme.goldLight)
                    .frame(width: cell * 1.5, height: cell * 1.5)
                    .position(center(landTile, cell: cell))
                BoardDustPuff(trigger: puffTrigger)
                    .frame(width: cell, height: cell)
                    .position(center(puffTile, cell: cell))
                SparkBurst(trigger: tileBurst, count: 18, color: Theme.goldLight, speed: 140)
                    .frame(width: cell, height: cell)
                    .position(center(landTile, cell: cell))
            }
            // Token shadow (shrinks while the ladybug is in the air) and the ladybug itself.
            Group {
                Ellipse()
                    .fill(Color.black.opacity(0.3))
                    .frame(width: cell * 0.5, height: cell * 0.16)
                    .scaleEffect(1 + tokenLift * 0.22)
                    .position(x: tokenAt.x, y: tokenAt.y + cell * 0.28)
                    .allowsHitTesting(false)
                SpriteBugView(species: .ladybug, animated: !SnapshotMode.isActive)
                    .frame(width: cell * 0.8, height: cell * 0.8)
                    .scaleEffect(x: squash.width, y: squash.height, anchor: .bottom)
                    .offset(y: tokenLift * cell * 0.55)
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
                    .position(x: tokenAt.x, y: tokenAt.y - cell * 0.2)
                    .allowsHitTesting(false)
            }
            // Centre: dice (tap it to roll too), roll button, lap reward.
            VStack(spacing: cell * 0.14) {
                ZStack {
                    RingFlash(trigger: landFlash, color: Theme.goldLight)
                        .frame(width: cell * 2.4, height: cell * 2.4)
                    Button { roll() } label: { dice(size: cell * 1.9) }
                        .buttonStyle(BoardPressStyle())
                        .disabled(rolling)
                }
                .frame(height: cell * 2.0)
                if state.doubleNext {
                    Text(L("board.tile.double"))
                        .font(Theme.display(max(13, cell * 0.3)))
                        .foregroundColor(Theme.goldLight)
                        .shadow(color: .black.opacity(0.7), radius: 1.5, y: 1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                let rollsInHand = events.eventTokenCount(event)
                let mults = BoardMultiplier.available(rolls: rollsInHand)
                let mult = mults.contains(multiplier) ? multiplier : 1
                // Fixed widths from the cell size: neither the pill nor the chip moves when x1 <-> x2 changes the label.
                let chipSide = min(56, cell * 1.1)
                HStack(spacing: cell * 0.15) {
                    BoardRollButton(title: mult > 1 ? "\(L("board.roll")) x\(mult)" : L("board.roll"),
                                    height: min(62, cell * 1.2), width: cell * 3.9, enabled: !rolling,
                                    glowing: !rolling && rollsInHand > 0) { roll() }
                        .disabled(rolling)
                    // Always in place (greyed when the rolls in hand cover only x1), so the row never shifts.
                    BoardMultiplierChip(value: mult, size: chipSide) {
                        guard mults.count > 1 else { return }
                        let i = mults.firstIndex(of: mult) ?? 0
                        Haptics.shared.selection()
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.55)) {
                            multiplier = mults[(i + 1) % mults.count]
                        }
                    }
                    .frame(width: chipSide * 1.1, height: chipSide * 1.1)
                    .disabled(rolling || mults.count < 2)
                    .saturation(mults.count < 2 ? 0 : 1)
                    .opacity(mults.count < 2 ? 0.5 : 1)
                }
                .frame(width: cell * 3.9 + cell * 0.15 + chipSide * 1.1)
                nextLapReward(state: state, cell: cell)
                    .frame(maxWidth: cell * 5.2)
                    .allowsHitTesting(false)
            }
            .frame(width: cell * 6, height: cell * 6)
            .position(mid)
            // "+30" rising from the landing tile.
            if let f = floatReward {
                BoardRewardBadge(reward: f.reward, iconSize: max(24, cell * 0.55),
                                 color: f.negative ? Color(hex: "#FFB4A6") : .white, negative: f.negative)
                    .scaleEffect(floatScale)
                    .opacity(floatOpacity)
                    .position(x: min(max(center(landTile, cell: cell).x, cell * 1.6), inner - cell * 1.6),
                              y: center(landTile, cell: cell).y - cell * 0.6 + floatRise)
                    .allowsHitTesting(false)
            }
            // What the roll gave.
            if let c = card {
                BoardRewardCard(tileArt: c.tileArt, title: c.title, reward: c.reward, negative: c.negative, width: cell * 5.2)
                    .position(mid)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                    .onTapGesture { withAnimation(.easeIn(duration: 0.15)) { card = nil } }
                    .zIndex(5)
            }
            if lapBanner {
                lapRibbon(cell: cell)
                    .position(x: mid.x, y: cell * 1.55)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
                    .allowsHitTesting(false)
                    .zIndex(6)
            }
            // Tile tooltip.
            if let t = tipTile {
                let p = center(t, cell: cell)
                let row = BoardRules.gridPosition(t).row
                BoardTileTip(tile: BoardRules.path[t], keys: state.keys,
                             lapReward: lapReward(state: state), lapTitle: lapTitle(state: state))
                    .position(x: min(max(p.x, cell * 2.2), inner - cell * 2.2),
                              y: row == 0 ? p.y + cell * 1.1 : p.y - cell * 1.1)
                    .transition(.scale(scale: 0.7).combined(with: .opacity))
                    .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { tipTile = nil } }
                    .zIndex(8)
            }
            SparkBurst(trigger: lapBurst, count: 30, color: Theme.goldLight, speed: 200, confetti: true)
                .allowsHitTesting(false)
        }
        .frame(width: inner, height: inner)
        .boardFrame("board", space: Self.space)
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [Color.black.opacity(0.35), Color.black.opacity(0.2)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 2.5)
            .allowsHitTesting(false))
        .shadow(color: .black.opacity(0.35), radius: 6, y: 4)
        .frame(width: side, height: side)
    }

    private func center(_ i: Int, cell: CGFloat) -> CGPoint {
        let p = BoardRules.gridPosition(i)
        return CGPoint(x: (CGFloat(p.col) + 0.5) * cell, y: (CGFloat(p.row) + 0.5) * cell)
    }

    private func dice(size: CGFloat) -> some View {
        ZStack {
            if diceFrame == "dice_front" {
                BoardDiceFace(value: diceValue)
            } else if UIKitArt.has(diceFrame) {
                KitImage(name: diceFrame)
            } else {
                RoundedRectangle(cornerRadius: size * 0.2)
                    .fill(Theme.cream)
                    .overlay(RoundedRectangle(cornerRadius: size * 0.2).strokeBorder(Theme.ink, lineWidth: 3))
                    .padding(size * 0.08)
                    .rotationEffect(.degrees(25))
            }
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(diceSpin))
        .scaleEffect(diceScale)
        .offset(y: diceLift * size)
        .shadow(color: .black.opacity(0.35), radius: 4, y: 3 - diceLift * 10)
        .contentShape(Rectangle())
        .accessibilityLabel(Text("\(diceValue)"))
    }

    /// Next stop of the reward road (lap tier or lap milestone); the last one once everything is reached.
    private func nextStop(state: DiceBoardProgress) -> BoardStop? {
        let stops = BoardLadder.stops(events, event)
        return stops.first { $0.lap > state.laps } ?? stops.last
    }

    private func lapReward(state: DiceBoardProgress) -> RewardBundle {
        if let stop = nextStop(state: state) { return stop.reward }
        let goal = BoardRules.lapsGoal(event)
        return BoardRules.lapReward(min(goal, state.laps + 1), goal: goal, valentine: BoardRules.isValentine(event))
    }

    private func lapTitle(state: DiceBoardProgress) -> String {
        if let stop = nextStop(state: state) { return stop.title }
        let goal = BoardRules.lapsGoal(event)
        let next = min(goal, state.laps + 1)
        return next >= goal ? L("board.grand_prize") : LF("board.lap_reward", next)
    }

    /// Reward of the next lap: painted reward tile (winter / Valentine: the event's reward scene).
    private func nextLapReward(state: DiceBoardProgress, cell: CGFloat) -> some View {
        let themed = EventArt.rewardPanel(event) != nil
        return HStack(spacing: 8) {
            if UIKitArt.has("board_start") {
                KitImage(name: "board_start").frame(width: cell * 0.62, height: cell * 0.62)
            }
            VStack(alignment: .leading, spacing: 2) {
                // Review round 10: "Награда за круг 1" ran into the painted rim (12 pt padding on a 15 pt rim).
                // Thin-rim tile (11 pt) + 16 pt sides, and the title wraps to a second line instead of touching it.
                let title = lapTitle(state: state)
                Text(title)
                    .font(Theme.font(13, .heavy))
                    .foregroundColor(themed ? .white : Theme.ink)
                    .shadow(color: .black.opacity(themed ? 0.6 : 0), radius: 1, y: 1)
                    .labelLines(title, 2, minScale: 0.93)
                    .fixedSize(horizontal: false, vertical: true)
                RewardRow(reward: lapReward(state: state), iconSize: 16, textColor: themed ? .white : Theme.ink)
            }
            .layoutPriority(1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(
            ZStack {
                if themed {
                    WinterRewardPanelBackground(event: event, cornerRadius: 12)
                } else {
                    TodayTileBackground(art: "ui_reward_tile", fallback: Theme.cream, rewardTileScale: TodayTileBackground.thinRim)
                }
            }
        )
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: themed ? 1.5 : 0))
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder private func lapRibbon(cell: CGFloat) -> some View {
        if UIKitArt.has("board_reward_ribbon") {
            // Painted arched banner (prompt 414, 768x234): drawn whole (no slicing, the arch would bend),
            // the headline sits on the flat red middle between the gold rosettes.
            let w = cell * 6.4
            ZStack {
                KitImage(name: "board_reward_ribbon")
                Text(ribbonText ?? L("board.lap_done"))
                    .font(Theme.heading(max(18, cell * 0.45)))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.6), radius: 1.5, y: 1.5)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, w * 0.21)
                    .offset(y: -w * 0.035)
            }
            .frame(width: w, height: w * 234 / 768)
        } else {
            lapRibbonCapsule(cell: cell)
        }
    }

    private func lapRibbonCapsule(cell: CGFloat) -> some View {
        Text(ribbonText ?? L("board.lap_done"))
            .font(Theme.heading(max(18, cell * 0.45)))
            .foregroundColor(.white)
            .shadow(color: .black.opacity(0.6), radius: 1.5, y: 1.5)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, cell * 0.7)
            .padding(.vertical, cell * 0.16)
            .background(
                Group {
                    if UIKitArt.has("ui_ribbon_title") {
                        PillArt(name: "ui_ribbon_title", capOfHeight: 0.9)
                    } else {
                        Capsule().fill(LinearGradient(colors: [Theme.red, Color(hex: "#7A1E14")], startPoint: .top, endPoint: .bottom))
                            .overlay(Capsule().strokeBorder(Theme.goldFrameGradient, lineWidth: 2))
                    }
                }
            )
            .frame(maxWidth: cell * 6.4)
    }

    // MARK: Tooltip

    private func tapTile(_ i: Int) {
        guard !rolling else { return }
        Haptics.shared.selection()
        SoundEngine.shared.play(.tick)
        withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) { tipTile = tipTile == i ? nil : i }
    }

    // MARK: Roll

    private func roll() {
        guard !rolling else { return }
        tipTile = nil
        finishPresentation()
        let before = events.boardState(event)
        let reachedBefore = Set(before.milestones + before.pendingMilestones)
        let mults = BoardMultiplier.available(rolls: events.eventTokenCount(event))
        let mult = mults.contains(multiplier) ? multiplier : 1
        guard let move = events.rollBoardDice(event, multiplier: mult) else {
            Haptics.shared.warning()
            if canBuy && events.eventTokenCount(event) == 0 {
                // Out of rolls: the buy popup (gem pack + bag of rolls) instead of a dead end.
                popup = .buy
            } else {
                AppRouter.shared.showToast(L("board.no_rolls"))
            }
            return
        }
        if SnapshotMode.isActive {
            diceValue = move.roll
            shownTile = nil
            return
        }
        let after = events.boardState(event)
        let newLaps = Set(after.milestones + after.pendingMilestones).subtracting(reachedBefore)
        let reachedStop = BoardLadder.stops(events, event).last { newLaps.contains($0.lap) }
        rolling = true
        shownTile = move.from
        rollTask = Task { @MainActor in
            await animateDice(move)
            if Task.isCancelled { return }
            await animateHops(move)
            if Task.isCancelled { return }
            land(move)
            shownTile = nil
            // A milestone keeps the dice locked for its short celebration (then its reward popup opens).
            if let reachedStop { await celebrate(reachedStop) }
            rolling = false
        }
    }

    /// Sleeps; false when the roll was cancelled (screen closed).
    private func pause(_ seconds: Double) async -> Bool {
        try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
        return !Task.isCancelled
    }

    /// The dice jumps, tumbles through random faces and lands on the result.
    private func animateDice(_ move: BoardMove) async {
        SoundEngine.shared.play(event: .diceRoll)
        withAnimation(.easeOut(duration: 0.18)) { diceLift = -0.3; diceScale = 1.1 }
        let faces = ["dice_tilt", "dice_front", "dice_tumble", "dice_front", "dice_tilt", "dice_tumble", "dice_front"]
        var last = diceValue
        for (k, f) in faces.enumerated() {
            diceFrame = f
            if f == "dice_front" {
                var v = Int.random(in: 1...6)
                if v == last { v = v % 6 + 1 }
                diceValue = v
                last = v
            }
            withAnimation(.linear(duration: 0.08)) { diceSpin += 90 }
            Haptics.shared.light()
            if k == 3 { withAnimation(.easeIn(duration: 0.26)) { diceLift = 0; diceScale = 1 } }
            guard await pause(0.08) else { return }
        }
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) {
            diceSpin = 0
            diceLift = 0
            diceFrame = "dice_land"
            diceScale = 0.92
        }
        landFlash += 1
        Haptics.shared.medium()
        SoundEngine.shared.play(event: .diceLand)
        withAnimation(.spring(response: 0.22, dampingFraction: 0.5)) { diceScale = 1 }
        guard await pause(0.2) else { return }
        diceFrame = "dice_front"
        diceValue = move.roll
        diceScale = 1.18
        withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) { diceScale = 1 }
        _ = await pause(0.22)
    }

    /// The token hops tile by tile, then jumps along a shortcut / step back.
    private func animateHops(_ move: BoardMove) async {
        let n = BoardRules.path.count
        for k in 1...max(1, move.steps) {
            let next = (move.from + k) % n
            guard await hop(to: next, height: 1, duration: 0.16) else { return }
            if next == 0 { passStart() }
            guard await pause(0.03) else { return }
        }
        if move.to != move.landed {
            guard await pause(0.18) else { return }
            SoundEngine.shared.play(.whoosh)
            guard await hop(to: move.to, height: 2.4, duration: 0.42) else { return }
            if move.to < move.landed && move.tile == .arrow { passStart() }
            _ = await pause(0.1)
        }
    }

    /// One arc jump: crouch, fly (position eased, lift up then down), land with a squash, puff, tick and haptic.
    private func hop(to tile: Int, height: CGFloat, duration: Double) async -> Bool {
        withAnimation(.easeOut(duration: 0.04)) { squash = CGSize(width: 1.14, height: 0.86) }
        guard await pause(0.04) else { return false }
        withAnimation(.easeInOut(duration: duration)) { shownTile = tile }
        withAnimation(.easeOut(duration: duration / 2)) {
            tokenLift = -height
            squash = CGSize(width: 0.9, height: 1.12)
        }
        guard await pause(duration / 2) else { return false }
        withAnimation(.easeIn(duration: duration / 2)) { tokenLift = 0 }
        guard await pause(duration / 2) else { return false }
        withAnimation(.spring(response: 0.14, dampingFraction: 0.4)) { squash = CGSize(width: 1.2, height: 0.8) }
        puffTile = tile
        puffTrigger += 1
        SoundEngine.shared.play(event: .boardHop, volume: 0.7)
        Haptics.shared.selection()
        guard await pause(0.05) else { return false }
        withAnimation(.spring(response: 0.22, dampingFraction: 0.5)) { squash = CGSize(width: 1, height: 1) }
        return true
    }

    /// A lap milestone reached: big confetti, the milestone ribbon, fanfare, then its reward popup.
    private func celebrate(_ stop: BoardStop) async {
        guard await pause(0.5) else { return }
        lapBurst += 1
        trackPulse += 1
        SoundEngine.shared.play(.fanfare)
        Haptics.shared.play(.win)
        lapBannerID += 1
        let id = lapBannerID
        ribbonText = stop.title
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { lapBanner = true }
        guard await pause(0.35) else { return }
        lapBurst += 1
        guard await pause(1.1) else { return }
        if id == lapBannerID { withAnimation(.easeIn(duration: 0.2)) { lapBanner = false } }
        celebratedLap = stop.lap
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { stopPopup = stop }
    }

    /// Closes the stop popup; packs of a milestone just reached open after it (as tile packs do).
    private func closeStopPopup() {
        let stop = stopPopup
        withAnimation(.easeOut(duration: 0.18)) { stopPopup = nil }
        guard let stop, stop.lap == celebratedLap else { return }
        celebratedLap = nil
        if stop.reward.packs.values.reduce(0, +) > 0 && !events.boardState(event).pendingMilestones.contains(stop.lap) {
            AppRouter.shared.push(.packOpen)
        }
    }

    /// Passing START: confetti, "Lap complete!" ribbon, lap pill and chest track pulse.
    private func passStart() {
        ribbonText = nil
        lapBurst += 1
        lapPop += 1
        trackPulse += 1
        SoundEngine.shared.play(.sparkle)
        Haptics.shared.medium()
        lapBannerID += 1
        let id = lapBannerID
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { lapBanner = true }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            guard id == lapBannerID else { return }
            withAnimation(.easeIn(duration: 0.2)) { lapBanner = false }
        }
    }

    /// Landing: sounds and haptics as before, then the presentation (float text, card, ticker).
    private func land(_ move: BoardMove) {
        landTile = move.to
        tileRing += 1
        if move.lapsCompleted > 0 {
            SoundEngine.shared.play(.fanfare)
            Haptics.shared.play(.win)
        }
        if !move.reward.isEmpty {
            tileBurst += 1
            SoundEngine.shared.play(.coin)
            Haptics.shared.success()
        } else if move.tile == .trap {
            SoundEngine.shared.play(.fail)
            Haptics.shared.error()
        } else {
            Haptics.shared.light()
        }
        let tileText: String?
        switch move.tile {
        case .arrow: tileText = L("board.tile.shortcut")
        case .back: tileText = L("board.tile.back")
        case .trap: tileText = move.coinsLost > 0 ? LF("board.tile.trap", move.coinsLost) : nil
        case .double: tileText = L("board.tile.double")
        case .dice: tileText = L("board.tile.extra")
        case .key: tileText = LF("board.tile.key", events.boardState(event).keys, BoardRules.keysForChest)
        case .mystery: tileText = move.extraRoll ? L("board.tile.extra") : nil
        default: tileText = nil
        }
        if move.reward.packs.values.reduce(0, +) > 0 { AppRouter.shared.push(.packOpen) }

        let art = BoardRules.path[move.landed].art
        var entry: BoardTickerEntry? = nil
        if !move.reward.isEmpty {
            entry = BoardTickerEntry(id: nextEntryID, tileArt: art, reward: move.reward)
        } else if move.tile == .trap && move.coinsLost > 0 {
            entry = BoardTickerEntry(id: nextEntryID, tileArt: art, reward: .coins(move.coinsLost), negative: true)
        }
        if entry != nil { nextEntryID += 1 }
        pendingEntry = entry
        let info: BoardCardInfo?
        if !move.reward.isEmpty {
            info = BoardCardInfo(tileArt: art, title: L("common.reward_received"), reward: move.reward, negative: false)
        } else if let tileText {
            info = BoardCardInfo(tileArt: art, title: tileText, reward: nil, negative: move.tile == .trap)
        } else {
            info = nil
        }
        present(entry: entry, card: info)
    }

    /// "+30" rises from the tile, the card shows what was won, then the reward flies into the ticker.
    private func present(entry: BoardTickerEntry?, card info: BoardCardInfo?) {
        presentTask?.cancel()
        presentTask = Task { @MainActor in
            if let entry {
                floatReward = entry
                floatRise = 0
                floatScale = 0.4
                floatOpacity = 1
                withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { floatScale = 1.15 }
                withAnimation(.easeOut(duration: 1.0)) { floatRise = -40 }
            }
            guard await pause(0.35) else { return }
            if let info { withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { card = info } }
            guard await pause(0.45) else { return }
            withAnimation(.easeIn(duration: 0.3)) { floatOpacity = 0 }
            guard await pause(info == nil ? 0.3 : 1.2) else { return }
            floatReward = nil
            withAnimation(.easeIn(duration: 0.18)) { card = nil }
            if let entry { await fly(entry) }
        }
    }

    /// The reward flies from the board centre into the first ticker slot.
    private func fly(_ e: BoardTickerEntry) async {
        guard let b = frames["board"], let tk = frames["ticker"] else {
            insert(e, animated: true)
            return
        }
        let from = CGPoint(x: b.midX, y: b.midY)
        let slotW = (tk.width - 16 - 6 * CGFloat(BoardRewardTicker.slots - 1)) / CGFloat(BoardRewardTicker.slots)
        let to = CGPoint(x: tk.minX + 8 + slotW / 2, y: tk.midY)
        let mid = CGPoint(x: (from.x + to.x) / 2 + 40, y: min(from.y, to.y) - 30)
        flightPos = from
        flightScale = 1.4
        flight = e
        withAnimation(.easeOut(duration: 0.22)) { flightPos = mid; flightScale = 1.2 }
        guard await pause(0.22) else { return }
        withAnimation(.easeIn(duration: 0.26)) { flightPos = to; flightScale = 0.7 }
        guard await pause(0.26) else { return }
        flight = nil
        insert(e, animated: true)
    }

    private func insert(_ e: BoardTickerEntry, animated: Bool) {
        if pendingEntry?.id == e.id { pendingEntry = nil }
        guard !ticker.contains(where: { $0.id == e.id }) else { return }
        var list = ticker
        list.insert(e, at: 0)
        if list.count > BoardRewardTicker.slots { list.removeLast(list.count - BoardRewardTicker.slots) }
        if animated {
            Haptics.shared.light()
            SoundEngine.shared.play(.tick)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { ticker = list }
        } else {
            ticker = list
        }
    }

    /// A new roll: drop the running card / flight and put the pending reward straight into the ticker.
    private func finishPresentation() {
        presentTask?.cancel()
        presentTask = nil
        card = nil
        flight = nil
        floatReward = nil
        if let e = pendingEntry { insert(e, animated: false) }
    }
}

/// Centre card of a landing.
struct BoardCardInfo: Equatable {
    let tileArt: String
    let title: String
    let reward: RewardBundle?
    let negative: Bool
}


/// Round gold "x2" coin next to the roll button; tap cycles x1 -> x2 -> x3 -> x5 -> x10 (those the rolls cover).
struct BoardMultiplierChip: View {
    let value: Int
    let size: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("x\(value)")
                .font(Theme.display(size * (value >= 10 ? 0.34 : 0.4)))
                .foregroundColor(value > 1 ? .white : Theme.ink)
                .shadow(color: .black.opacity(value > 1 ? 0.45 : 0), radius: 0, y: 1)
                .monospacedDigit()
                .frame(width: size, height: size)
                .background(
                    Circle().fill(value > 1
                                  ? AnyShapeStyle(LinearGradient(colors: [Color(hex: "#FF9A3C"), Color(hex: "#D8461F")], startPoint: .top, endPoint: .bottom))
                                  : AnyShapeStyle(Theme.goldGradient))
                )
                .overlay(Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 2))
                .shadow(color: (value > 1 ? Color.orange : Color.black).opacity(0.45), radius: value > 1 ? 8 : 3, y: 2)
                .scaleEffect(value > 1 ? 1.06 : 1)
        }
        .buttonStyle(BoardPressStyle())
        .accessibilityLabel(Text("x\(value)"))
    }
}
