//
//  GameView.swift
//  UI
//
//  game screen: top bar (pause, "Painting X - fragment N/4", cells left, moves vs par with star
//  thresholds), the board in a gilded frame, squad bar and boosters. GameController owns
//  the GameSession and its bridge, runs the eat animation (70 ms per cell, input locked),
//  sound and haptics per cell, the dead-end banner (undo / ladybug as soon as GameSession.isDeadEnd),
//  and the win / fail / pause overlays.
//  Game feel (docs/08-game-feel.md 1-4): live tiers "Yum! / Glutton! / Feast!" at the 6th / 10th / 15th
//  eaten cell with escalating shake, zoom punch, flash and haptics; the combo between moves (badge by
//  the move counter, coin bonus at the end, restored by undo); the final bite in slow motion and the
//  reveal (sparkle, fanfare, pixel confetti) 1.5 s before the win screen (0.7 s with Reduce Motion).
//

import SwiftUI
import Combine

/// A confetti burst on the board (the board view spawns the particles, it knows the cell size).
struct BoardBurst: Equatable {
    enum Kind { case feast, reveal }
    let id: Int
    let kind: Kind
    let pos: Pos
}

@MainActor
final class GameController: ObservableObject {
    let launch: GameLaunch
    let session: GameSession
    let bridge: GameSessionBridge

    @Published private(set) var anim: EatAnimation?
    /// Bugs of earlier moves still running out after the player tapped again (Igor, Dec 9: no waiting).
    /// Their cells are already eaten; only the bug sprite finishes its path. Drawn by BoardView.
    @Published private(set) var ghosts: [EatAnimation] = []
    /// Real picture under the board, resolved once per attempt (ArtImages).
    lazy var art: (image: CGImage, region: CGRect)? = launch.art
    /// The board's piece of `art`, cropped + decoded off the main thread at start (and its dusty-glass variant).
    /// Nil until ready: the board draws the flat pixel colours meanwhile.
    @Published private(set) var artPiece: ArtImages.BoardPiece?
    @Published private(set) var shake: CGFloat = 0
    @Published var hintMove: HintMove?
    @Published private(set) var tutorialMove: HintMove?
    @Published private(set) var tutorialText: String?
    /// The bubble's text as first shown: its space stays reserved after the bubble fades, so the board never
    /// grows on the first move (device report: tapping changed the board size).
    private(set) var tutorialSlot: String?
    // Game feel
    @Published private(set) var tier: MoveTier = .none
    @Published private(set) var tierID = 0
    @Published private(set) var tierCount = 0
    @Published private(set) var combo = ComboState.zero
    @Published private(set) var comboPulse = 0
    @Published private(set) var comboBreak = 0
    @Published private(set) var kick: CGFloat = 0
    @Published private(set) var kickShake: CGFloat = 0
    @Published private(set) var kickShakes: CGFloat = 3
    @Published private(set) var kickZoom: CGFloat = 0
    @Published private(set) var flashOpacity: Double = 0
    @Published private(set) var flashColor: Color = Theme.goldLight
    @Published private(set) var burst: BoardBurst?
    /// Combo coins paid on this win (shown on the win screen), 0 if none.
    @Published private(set) var comboBonus = 0
    let particles = ParticleField()
    private let goodThreshold: Int
    /// Combo after `moves` finished moves, so an undo restores it.
    private var comboAt: [Int: ComboState] = [0: .zero]
    private var burstSeq = 0
    @Published private(set) var ruleTip: Species?
    @Published private(set) var bounce: Species?
    @Published var showPause = false
    @Published private(set) var showWin = false
    @Published private(set) var showFail = false
    /// Booster tapped with an empty stock: the "buy for coins / gems" popup.
    @Published var buyPrompt: BoosterID?
    // Round 3: "the star is slipping" toast + pulsing undo, and "Where did I lose a move?" on the win screen.
    @Published private(set) var starSlipShown = false
    @Published private(set) var undoPulse = false
    @Published private(set) var review: StarLossReview?
    @Published var showReview = false
    private var starSlipTask: Task<Void, Never>?
    private var starSlipToasts = 0
    /// RC `dusty_glass_enabled`: cleared pixels stay "under dusty glass" until the fragment is complete.
    let dustyGlass: Bool
    /// True until the win: the reveal then shows the full colour (with its flash).
    var showDustyGlass: Bool {
        if case .won = session.phase { return false }
        return dustyGlass
    }
    /// At most this many star-slip toasts per attempt (gentle, not nagging).
    static let maxStarSlipToasts = 3

    // v2 boosters (doc 09 2.1)
    /// Vacuum (3x3 frame, top-left cell) / Rainbow bug (chosen colour) waiting for "Apply".
    enum BoosterMode: Equatable {
        case vacuum(Pos)
        case rainbow(Int?)
        var booster: BoosterID {
            switch self {
            case .vacuum: return .vacuum
            case .rainbow: return .rainbow
            }
        }
    }
    @Published private(set) var boosterMode: BoosterMode?
    /// How the pending mode booster is paid (nil = stock).
    private var modePay: GameSessionBridge.BoosterPayment?
    /// X-ray: the 2 next optimal moves (the first is `hintMove`), and "the star is already gone".
    @Published private(set) var xray: XRayResult?
    /// "+" sheet (vacuum, rainbow) under the booster bar.
    @Published var showMoreBoosters = false
    /// Skin feast on the reveal (legendary / epic skins with a feast preset).
    @Published private(set) var feastStart: Date?
    private(set) var feastPreset = ""
    private(set) var feastColors: [Color] = []
    private(set) var feastSkin: SkinDef?
    /// Plaque at the start: "Anthill: +1 ant, +1 bee" / boss mercy (3 s).
    @Published private(set) var startPlaque: String?
    /// Rescue grant toast ("+2 ant, +1 ladybug").
    @Published private(set) var rescueToast: String?

    private var animTask: Task<Void, Never>?
    private var tipTask: Task<Void, Never>?
    private var phaseTask: Task<Void, Never>?
    private var feedbackTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()
    private var started = false

    init(launch: GameLaunch) {
        self.launch = launch
        self.goodThreshold = ComboState.goodThreshold(launch.level)
        self.dustyGlass = RemoteConfigService.shared.bool(.dustyGlassEnabled)
        let bridge = GameSessionBridge(launch: launch)
        self.bridge = bridge
        self.session = GameSession(level: launch.level, bonusSpecies: launch.bonusSpecies,
                                   ladybugCharges: launch.ladybugCharges, freeUndos: launch.freeUndos,
                                   delegate: bridge, preBoosters: launch.pre)
        session.$phase
            .dropFirst()
            .sink { [weak self] phase in self?.phaseChanged(phase) }
            .store(in: &cancellables)
        // Live star check (RC `star_slip_hint_enabled`); off on the hand tutorial (levels 1-3).
        session.starCheckEnabled = RemoteConfigService.shared.bool(.starSlipHintEnabled)
            && !(launch.context.isCampaign && launch.level.id <= 3)
        session.$starSlipCount
            .dropFirst()
            .sink { [weak self] _ in
                // @Published delivers before the store: read the session on the next run-loop turn.
                Task { @MainActor [weak self] in self?.starSlipped() }
            }
            .store(in: &cancellables)
        // Known before the first layout, so the board is sized once (not re-scaled when onAppear sets it).
        let tut = TutorialOverlay.textKey(for: launch)   // a catalog key: read in the language of the moment
        tutorialText = tut
        tutorialSlot = tut
        // Decoded before the screen was inserted (LevelPrep): the first frame already shows the real picture.
        artPiece = LevelPrep.take(launch.id)
        prepareArt()
    }

    /// Crops and decodes the real picture once, off the main thread (it used to be decoded lazily by the first
    /// board frame on the main thread, and re-drawn from the full JPEG with a saturation filter every frame).
    /// Also decodes the grime tiles, the squad's sprite frames and the wallpaper off the main thread, so the
    /// first frames of the level (during the screen transition) do not decode PNGs on the main thread.
    private func prepareArt() {
        let src = artPiece == nil ? art : nil
        let spriteIds = session.squad.compactMap { BugSprites.id(species: $0, skin: $0 == .ladybug ? nil : skin(for: $0)) }
        Task.detached(priority: .userInitiated) { [weak self] in
            if let src {
                let piece = ArtImages.boardPiece(src.image, region: src.region)
                await MainActor.run { self?.artPiece = piece }
            }
            GrimeTiles.prewarmSources()
            BugSprites.prewarm(ids: spriteIds)
            _ = UIKitArt.image("ui_wallpaper", scale: 2)
        }
    }

    /// Levels 1-3 show a hand on the next solution move.
    var handTutorial: Bool { launch.context.isCampaign && launch.level.id <= 3 }

    func start() {
        guard !started else { return }
        started = true
        if PerfFlags.enabled { PerfHooks.gameStarted(self) }
        session.start()
        if launch.startWithHint { hintMove = session.hint() }
        refreshTutorial()
        showStartPlaque()
    }

    /// The skin a species wears in this attempt: the try-on skin, else the equipped one.
    func skin(for species: Species) -> SkinDef? {
        GameController.skin(for: species, tryOnSkinId: launch.tryOn?.skinId ?? session.tryOnSkinId)
    }

    /// The skin a species wears: the try-on skin when it fits the species, else the equipped one.
    static func skin(for species: Species, tryOnSkinId: String?) -> SkinDef? {
        if let id = tryOnSkinId, let s = SkinCatalog.skin(id),
           s.species == species.rawValue || s.allSpecies.contains(species.rawValue) {
            return s
        }
        return Album.shared.equippedSkin(for: species.rawValue)
    }

    /// Anthill / boss mercy: who got the extra charges (3 s plaque).
    private func showStartPlaque() {
        var parts: [String] = []
        if !session.anthillGranted.isEmpty {
            let who = session.anthillGranted.map { "+1 " + $0.displayName }.joined(separator: ", ")
            parts.append(LF("booster.anthill.granted", who))
        }
        if let m = session.mercyGranted {
            parts.append(LF("boss.mercy_granted", m.displayName))
        }
        guard !parts.isEmpty else { return }
        startPlaque = parts.joined(separator: "\n")
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_200_000_000)
            withAnimation(.easeOut(duration: 0.3)) { self?.startPlaque = nil }
        }
    }

    // MARK: Input

    func tap(_ p: Pos) {
        // A move is still animating: settle it now (its bug keeps running as a ghost) so taps never wait.
        if let a = anim, a.booster == nil, !a.isFinal, session.phase == .animating, boosterMode == nil { settleRunning() }
        guard session.phase == .playing else { return }
        if boosterMode != nil {
            boosterTap(p)
            return
        }
        guard let species = session.selectedSpecies,
              let outcome = session.play(at: p),
              let before = session.boardBeforeMove else {
            illegal()
            return
        }
        hintMove = nil
        xray = nil
        tutorialMove = nil
        if !handTutorial { tutorialText = nil }
        clearStarSlip()
        let sk = species == .ladybug ? nil : skin(for: species)
        let a = EatAnimation(species: species, art: sk?.art ?? species.currentArt, golden: species.isGolden,
                             outcome: outcome, before: before, isFinal: session.board.grimeLeft == 0, skin: sk)
        anim = a
        animTask?.cancel()
        animTask = Task { [weak self] in await self?.run(a) }
    }

    func select(_ s: Species) {
        if session.select(s) {
            Haptics.shared.selection()
        } else {
            Haptics.shared.warning()
        }
        ruleTip = s
        tipTask?.cancel()
        tipTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            self?.ruleTip = nil
        }
    }

    private func illegal() {
        Haptics.shared.error()
        if !Juice.reduceMotion { withAnimation(.linear(duration: 0.35)) { shake += 1 } }
    }

    // MARK: Star slip (round 3)

    /// The settled move put 3 stars out of reach: a gentle toast (tap = undo) and the undo button pulses
    /// until the next move or undo. Max `maxStarSlipToasts` per attempt; never on a dead end.
    private func starSlipped() {
        guard session.phase == .playing, !session.isDeadEnd, !session.threeStarsReachable,
              starSlipToasts < GameController.maxStarSlipToasts else { return }
        starSlipToasts += 1
        Haptics.shared.soft()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            starSlipShown = true
            undoPulse = true
        }
        Analytics.log(.starLostHintShown(level: launch.levelKey, moveIndex: session.moves, par: session.par))
        starSlipTask?.cancel()
        starSlipTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) { self?.starSlipShown = false }
        }
    }

    private func clearStarSlip() {
        starSlipTask?.cancel()
        if starSlipShown || undoPulse {
            withAnimation(.easeOut(duration: 0.2)) {
                starSlipShown = false
                undoPulse = false
            }
        }
    }

    /// Toast tapped: the same as the undo button.
    func undoFromStarSlip() {
        useUndo()
    }

    /// Win screen (< 3 stars): finds the move that cost the star and opens the review (ghost preview).
    func showWhereLost() {
        let r = review ?? session.starLossReview()
        review = r
        Analytics.log(.whereLostTap(level: launch.levelKey, stars: session.currentStars, moves: session.moves,
                                    par: session.par, found: r != nil, lostMove: r?.moveIndex ?? 0))
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { showReview = true }
    }

    /// Win screen "Replay for 3 stars": the same level again as a free attempt (no interstitial; a fail or
    /// quit of the replay does not take a life). Painting / pack screens wait until the replay ends.
    func replayForStars() {
        Analytics.log(.replayForStars(level: launch.levelKey, stars: session.currentStars))
        AppRouter.shared.replayForStars(launch.request, completedPainting: bridge.completedPainting)
    }

    // MARK: Game feel

    /// Damped shake + zoom punch of the board (nothing with Reduce Motion).
    func kickBoard(shake: CGFloat, shakes: CGFloat, zoom: CGFloat, duration: Double) {
        guard !Juice.reduceMotion, shake > 0 || zoom > 0 else { return }
        kickShake = shake
        kickShakes = shakes
        kickZoom = zoom
        let target = floor(kick) + 1
        withAnimation(.linear(duration: duration)) { kick = target }
    }

    /// Colour flash over the board, fading out (half as bright with Reduce Motion).
    func flash(_ color: Color, opacity: Double, duration: Double) {
        flashColor = color
        flashOpacity = Juice.reduceMotion ? opacity * 0.5 : opacity
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [weak self] in
            withAnimation(.easeOut(duration: duration)) { self?.flashOpacity = 0 }
        }
    }

    private func emit(_ kind: BoardBurst.Kind, at p: Pos) {
        burstSeq += 1
        burst = BoardBurst(id: burstSeq, kind: kind, pos: p)
    }

    private func hitTier(_ t: MoveTier, at p: Pos) {
        t.fire()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) {
            tier = t
            tierID += 1
        }
        kickBoard(shake: t.shake, shakes: t.shakes, zoom: t.zoom, duration: t.kickDuration)
        if t.flash > 0 {
            flash(t == .feast ? Theme.cream : Theme.goldLight, opacity: t.flash, duration: t == .feast ? 0.42 : 0.3)
        }
        if t == .feast { emit(.feast, at: p) }
    }

    private func updateCombo(cells: Int, species: Species) {
        let before = combo
        let after = combo.after(cells: cells, threshold: goodThreshold, species: species)
        combo = after
        comboAt[session.moves] = after
        // Update 1.1: each combo step pops a semitone higher (up to +8).
        if after.streak > before.streak { SoundEngine.shared.playComboPop(step: after.streak) }
        if after.mult > before.mult {
            comboPulse += 1
            // after the pop, so the two do not blur into one
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { SoundEngine.shared.playComboUp(after.mult) }
            Haptics.shared.light()
        } else if after.mult < before.mult && before.mult >= 2 {
            comboBreak += 1
        }
    }

    /// Fragment cleared: sparkle + win haptic now, whoosh at 0.1 s, fanfare and pixel confetti at 0.15 s,
    /// soft sparkles with the frame glints.
    private func reveal(at p: Pos, skin: SkinDef? = nil) {
        if let skin, let preset = skin.slots.feast {
            // Skin feast (doc 10 4.5): the legendary's own finale over the reveal (a flash with Reduce Motion).
            feastPreset = preset
            feastColors = SkinFX.colors(skin)
            feastSkin = skin
            let start = Date()
            feastStart = start
            // Drop the overlay when the feast is over (its TimelineView otherwise ran at display rate forever).
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64((SkinFeastOverlay.duration + 0.1) * 1_000_000_000))
                guard let self, self.feastStart == start else { return }
                self.feastStart = nil
            }
        }
        SoundEngine.shared.play(.sparkle)
        Haptics.shared.play(.win)
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 100_000_000)
            SoundEngine.shared.play(.whoosh, volume: 0.4)
            try? await Task.sleep(nanoseconds: 50_000_000)
            SoundEngine.shared.play(.fanfare)
            self?.emit(.reveal, at: p)
            for _ in 0..<2 {
                try? await Task.sleep(nanoseconds: 220_000_000)
                SoundEngine.shared.play(.sparkle, volume: 0.25)
            }
        }
        payComboBonus()
    }

    private func payComboBonus() {
        guard comboBonus == 0, launch.context == .campaign else { return }
        // Replays that don't raise the stars pay nothing (no coin farm).
        let prevStars = SaveStore.shared.state.levelStars[launch.level.id] ?? 0
        guard prevStars == 0 || session.currentStars > prevStars else { return }
        let bonus = combo.bonusCoins
        guard bonus > 0 else { return }
        Economy.shared.earn(.coins, bonus, source: .level)
        comboBonus = bonus
    }

    // MARK: Animation

    private func sleep(until date: Date) async {
        let d = date.timeIntervalSinceNow
        if d > 0 { try? await Task.sleep(nanoseconds: UInt64(d * 1_000_000_000)) }
    }

    private func run(_ a: EatAnimation) async {
        SoundEngine.shared.play(.whoosh, volume: a.booster == nil ? 0.25 : 0.45)
        feedbackTask?.cancel()
        if tier != .none { withAnimation(.easeOut(duration: 0.15)) { tier = .none } }
        tierCount = 0
        for i in a.cells.indices {
            await sleep(until: a.start.addingTimeInterval(a.eatTime(i)))
            if Task.isCancelled { return }
            let last = i == a.cells.count - 1
            SoundEngine.shared.playSkinCrunch(sfx: a.skin?.slots.sfx, step: i)
            if i % 2 == 0 { SoundEngine.shared.play(.chomp, volume: 0.35) }
            if a.isFinal && last {
                Haptics.shared.heavy()
                if !Juice.reduceMotion { kickBoard(shake: 0, shakes: 1, zoom: 0.04, duration: 0.5) }
            } else {
                Haptics.shared.crunch(step: i)
            }
            if i % 3 == 2 { SoundEngine.shared.play(.sparkle, volume: 0.25) }
            let n = i + 1
            if n >= 6 { tierCount = n }
            let reached = MoveTier.reached(atCell: n)
            if reached != .none { hitTier(reached, at: a.cells[i]) }
        }
        await sleep(until: a.start.addingTimeInterval(a.eatDone))
        if Task.isCancelled { return }
        afterEat(a)

        await sleep(until: a.start.addingTimeInterval(a.total))
        if anim?.id == a.id { anim = nil }
    }

    /// Settles the animating move at once: remaining bites pop, win/fail resolves, the bug runs on as a ghost.
    private func settleRunning() {
        guard let a = anim else { return }
        animTask?.cancel()
        animTask = nil
        afterEat(a)
        anim = nil
        let end = a.start.addingTimeInterval(a.total)
        if end > Date() {
            ghosts.append(a)
            Task { [weak self] in
                let d = end.timeIntervalSinceNow
                if d > 0 { try? await Task.sleep(nanoseconds: UInt64(d * 1_000_000_000)) }
                self?.ghosts.removeAll { $0.id == a.id }
            }
        }
    }

    /// Everything that happens when the bug has eaten its last cell (shared by run and settleRunning).
    private func afterEat(_ a: EatAnimation) {
        session.finishMove()
        updateCombo(cells: a.cells.count, species: a.species)

        if let s = a.sleepers.last?.species {
            SoundEngine.shared.play(.wake)
            bounce = s
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 600_000_000)
                self?.bounce = nil
            }
        }
        if case .won = session.phase, let p = a.cells.last { reveal(at: p, skin: a.skin) }
        if tier != .none {
            feedbackTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 900_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.3)) { self?.tier = .none }
            }
        }
        refreshTutorial()
    }

    private func refreshTutorial() {
        guard handTutorial, session.phase == .playing else {
            tutorialMove = nil
            return
        }
        tutorialMove = session.hint()
    }

    private func phaseChanged(_ phase: GameSession.Phase) {
        phaseTask?.cancel()
        switch phase {
        case .won:
            tutorialMove = nil
            let delay: UInt64 = Juice.reduceMotion ? 700_000_000 : 1_500_000_000
            phaseTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: delay)
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { self?.showWin = true }
            }
        case .failed:
            phaseTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 600_000_000)
                guard !Task.isCancelled, let self, self.session.phase == .failed else { return }
                withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { self.showFail = true }
                Analytics.screen("level_fail")
            }
        case .playing:
            if showFail { withAnimation { showFail = false } }
        case .animating:
            break
        }
    }

    // MARK: Boosters

    /// Empty stock: ask how to pay (coins or gems) instead of charging coins silently.
    private func needsPurchase(_ b: BoosterID) -> Bool {
        guard Economy.shared.boosterCount(b) == 0 else { return false }
        buyPrompt = b
        return true
    }

    func useLadybug() {
        if needsPurchase(.ladybug) { return }
        if !bridge.useLadybug(session) { notEnoughCoins() }
    }

    func useHint() {
        if session.hint() != nil, needsPurchase(.magnifier) { return }
        applyHint(pay: nil)
    }

    /// Long press on the magnifier: X-ray (2 optimal moves; the plain hint when the solver runs out, not charged).
    func useXRay() {
        guard Economy.shared.isBoosterUnlocked(.xray) else {
            useHint()
            return
        }
        if needsPurchase(.xray) { return }
        applyXRay(pay: nil)
    }

    private func applyXRay(pay: GameSessionBridge.BoosterPayment?) {
        switch bridge.useXRay(session, pay: pay) {
        case .result(let r):
            xray = r
            hintMove = r.moves.first
            if let first = r.moves.first { session.select(first.species) }
            SoundEngine.shared.play(.sparkle)
        case .plainHint(let h):
            xray = nil
            hintMove = h
            session.select(h.species)
        case .failure:
            if session.hint() != nil {
                pay == .gems ? GemsFeedback.notEnoughGems(openShop: true) : notEnoughCoins()
            }
        }
    }

    /// "+" sheet: Vacuum / Rainbow. Enters the placement mode; the booster is taken on "Apply".
    func beginMode(_ b: BoosterID) {
        showMoreBoosters = false
        guard session.phase == .playing, anim == nil else { return }
        if needsPurchase(b) { return }
        enterMode(b, pay: nil)
    }

    private func enterMode(_ b: BoosterID, pay: GameSessionBridge.BoosterPayment?) {
        modePay = pay
        hintMove = nil
        xray = nil
        withAnimation(.easeOut(duration: 0.2)) {
            switch b {
            case .vacuum: boosterMode = .vacuum(session.vacuumBestTopLeft())
            case .rainbow: boosterMode = .rainbow(nil)
            default: boosterMode = nil
            }
        }
        Haptics.shared.selection()
    }

    /// Tap on the board in a mode: moves the vacuum frame (centred on the cell) / picks the rainbow colour.
    func boosterTap(_ p: Pos) {
        guard let mode = boosterMode, session.board.inBounds(p) else { return }
        let b = session.board
        let next: BoosterMode
        switch mode {
        case .vacuum:
            let r = max(0, min(p.r - 1, b.height - 3)), c = max(0, min(p.c - 1, b.width - 3))
            next = .vacuum(Pos(r, c))
        case .rainbow:
            guard let g = b[p].grime else { return }   // clean cell: keep the colour
            next = .rainbow(g)
        }
        guard next != mode else { return }
        boosterMode = next
        Haptics.shared.selection()
    }

    /// Cells the pending mode would eat (outline on the board).
    var modeCells: [Pos] {
        switch boosterMode {
        case .vacuum(let tl): return session.vacuumCells(topLeft: tl)
        case .rainbow(let c?): return session.rainbowCells(color: c)
        default: return []
        }
    }

    var canApplyMode: Bool { !modeCells.isEmpty }

    func cancelMode() {
        withAnimation(.easeOut(duration: 0.2)) { boosterMode = nil }
        modePay = nil
    }

    func applyMode() {
        guard let mode = boosterMode, session.phase == .playing else { return }
        let outcome: MoveOutcome?
        switch mode {
        case .vacuum(let tl): outcome = bridge.useVacuum(session, topLeft: tl, pay: modePay)
        case .rainbow(let c):
            guard let c else { return }
            outcome = bridge.useRainbow(session, color: c, pay: modePay)
        }
        let pay = modePay
        withAnimation(.easeOut(duration: 0.15)) { boosterMode = nil }
        modePay = nil
        guard let outcome, let before = session.boardBeforeMove else {
            pay == .gems ? GemsFeedback.notEnoughGems(openShop: true) : notEnoughCoins()
            return
        }
        clearStarSlip()
        let a = EatAnimation(species: .ladybug, art: Species.ladybug.defaultArt, golden: false, outcome: outcome,
                             before: before, isFinal: session.board.grimeLeft == 0, booster: mode.booster)
        anim = a
        animTask?.cancel()
        animTask = Task { [weak self] in await self?.run(a) }
    }

    private func applyHint(pay: GameSessionBridge.BoosterPayment?) {
        if let move = bridge.useHint(session, pay: pay) {
            hintMove = move
            session.select(move.species)
        } else if session.hint() != nil {
            pay == .gems ? GemsFeedback.notEnoughGems(openShop: true) : notEnoughCoins()
        }
    }

    func useUndo() {
        if session.canUndo, session.freeUndosLeft == 0, needsPurchase(.undo) { return }
        applyUndo(pay: nil)
    }

    /// Buys the booster for coins or gems and uses it at once (popup from `buyPrompt`).
    func buyBooster(_ b: BoosterID, gems: Bool) {
        buyPrompt = nil
        let pay: GameSessionBridge.BoosterPayment = gems ? .gems : .coins
        switch b {
        case .ladybug:
            if !bridge.useLadybug(session, pay: pay) {
                gems ? GemsFeedback.notEnoughGems(openShop: true) : notEnoughCoins()
            }
        case .magnifier:
            applyHint(pay: pay)
        case .undo:
            applyUndo(pay: pay)
        case .xray:
            applyXRay(pay: pay)
        case .vacuum, .rainbow:
            enterMode(b, pay: pay)
        default:
            break   // net / anthill are pre-level only
        }
    }

    private func applyUndo(pay: GameSessionBridge.BoosterPayment?) {
        animTask?.cancel()
        anim = nil
        if bridge.useUndo(session, pay: pay) {
            clearStarSlip()
            hintMove = nil
            combo = comboAt[session.moves] ?? .zero
            refreshTutorial()
        } else if session.canUndo {
            pay == .gems ? GemsFeedback.notEnoughGems(openShop: true) : notEnoughCoins()
        }
    }

    private func notEnoughCoins() {
        Haptics.shared.warning()
        if let offer = StoreService.shared.offer(for: .lowCoins) {
            AppRouter.shared.push(.offer(offer))
        } else {
            AppRouter.shared.openShop(source: "game")
        }
    }

    // MARK: Flow

    func restart() {
        if bridge.restartCostsLife(session) {
            let eco = Economy.shared
            // No life left: the attempt ends like "exit" (the out-of-lives offer shows at home).
            guard eco.hasUnlimitedLives || eco.lives >= 1 else { quit(); return }
            eco.loseLife()
        }
        animTask?.cancel()
        anim = nil
        hintMove = nil
        showPause = false
        bridge.restart(session)
        clearStarSlip()
        starSlipToasts = 0
        review = nil
        combo = .zero
        comboAt = [0: .zero]
        tier = .none
        particles.clear()
        refreshTutorial()
    }

    func next() {
        bridge.leaveAfterWin { [weak self] in
            AppRouter.shared.endGame(completedPainting: self?.bridge.completedPainting, won: true,
                                     completedPhotoId: self?.bridge.completedPhotoId)
        }
    }

    func giveUp() {
        if launch.context == .tutorial {
            restart()
            return
        }
        PopupQueue.shared.rescueVisible = false
        bridge.giveUp()
        // A boss fail gets its own offer from endGame (offer_boss_*); never over the rescue screen.
        let offer = launch.isBoss ? nil : StoreService.shared.offer(for: .failStreak)
        AppRouter.shared.endGame()
        if let offer { AppRouter.shared.enqueue(.offer(offer)) }
    }

    func quit() {
        bridge.quit(session)
        AppRouter.shared.endGame()
    }

    // MARK: Save the attempt (doc 09 1.1)

    func rescueWithGift() {
        if bridge.rescueWithGift(session) { rescued() }
    }

    func rescueWithCoins() {
        if bridge.rescueWithCoins(session) { rescued() } else { notEnoughCoins() }
    }

    func rescueWithAd() {
        bridge.rescueWithAd(session)
    }

    func rescueWithNearMiss() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            if await self.bridge.rescueWithNearMiss(self.session) { self.rescued() }
        }
    }

    /// False = not enough gems (the rescue screen opens its "Crystals" sheet).
    @discardableResult
    func rescueWithGems() -> Bool {
        if bridge.rescueWithGems(session) {
            rescued()
            return true
        }
        Haptics.shared.warning()
        return false
    }

    /// Called when a rescue package was applied (also by the ad callback through `lastRescueGrant`).
    func rescued() {
        PopupQueue.shared.rescueVisible = false
        let grant = bridge.lastRescueGrant
        guard !grant.isEmpty else { return }
        rescueToast = grant.map { "+\($0.count) \($0.species.displayName)" }.joined(separator: "  ")
        bridge.clearRescueGrant()
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            withAnimation(.easeOut(duration: 0.3)) { self?.rescueToast = nil }
        }
    }

    func useOwnedLadybug() {
        guard Economy.shared.boosterCount(.ladybug) > 0 else { return }
        _ = bridge.useLadybug(session)
    }
}

// MARK: - Views

/// Level assets decoded off the main thread BEFORE the game screen is inserted, so its first frame is already
/// the final one (device report: at level start something showed for a split second, plus a short freeze).
/// Before, the screen was inserted at once and GameController started this work in its init: the first frames
/// (during the fade-in) drew the board's clean cells as flat pixel colours until the picture piece arrived a
/// moment later and replaced them, and the first board frame decoded the grime tile PNGs and squad sprite
/// frames on the main thread itself while the background prewarm was still running.
@MainActor
enum LevelPrep {
    private static var pieces: [UUID: ArtImages.BoardPiece] = [:]
    private static var waiting: [UUID: () -> Void] = [:]

    /// Decodes the board piece of the picture, the grime tiles, the squad's sprite frames and the wallpaper,
    /// then calls `show` on the main thread.
    static func prepare(_ launch: GameLaunch, then show: @escaping () -> Void) {
        let id = launch.id
        let src = launch.art
        let tryOnId = launch.tryOn?.skinId ?? launch.pre.tryOnSkinId
        var squad = launch.level.squad
        if launch.ladybugCharges > 0 { squad.append(.ladybug) }
        let spriteIds: [String] = squad.compactMap { s in
            BugSprites.id(species: s, skin: s == .ladybug ? nil : GameController.skin(for: s, tryOnSkinId: tryOnId))
        }
        waiting[id] = show
        Task.detached(priority: .userInitiated) {
            var piece: ArtImages.BoardPiece?
            if let src {
                piece = ArtImages.boardPiece(src.image, region: src.region)
            }
            GrimeTiles.prewarmSources()
            BugSprites.prewarm(ids: spriteIds)
            _ = UIKitArt.image("ui_wallpaper", scale: 2)
            let ready = piece
            await MainActor.run { LevelPrep.finish(id, piece: ready) }
        }
    }

    private static func finish(_ id: UUID, piece: ArtImages.BoardPiece?) {
        if let piece { pieces[id] = piece }
        waiting.removeValue(forKey: id)?()
    }

    /// The prepared piece for this launch (handed over once).
    static func take(_ id: UUID) -> ArtImages.BoardPiece? {
        pieces.removeValue(forKey: id)
    }
}

struct GameView: View {
    @StateObject private var controller: GameController

    init(launch: GameLaunch) {
        _controller = StateObject(wrappedValue: GameController(launch: launch))
    }

    var body: some View {
        GameScreen(controller: controller, session: controller.session, bridge: controller.bridge)
    }
}

struct GameScreen: View {
    @ObservedObject var controller: GameController
    @ObservedObject var session: GameSession
    @ObservedObject var bridge: GameSessionBridge

    /// Round 14: the chapter's villain sits on the board of a campaign boss level (nil elsewhere / RC off).
    private var bossVillain: String? { BossPresence.villain(for: controller.launch) }

    var body: some View {
        ZStack {
            // Review 9: the board sits on its painting's hall (blurred, darkened, vignette) instead of flat dark
            // brown bands above and below it.
            GameBackdrop(hall: controller.launch.painting.hall)

            VStack(spacing: 10) {
                header
                if let slot = controller.tutorialSlot {
                    // Space reserved for the whole attempt; the bubble only fades (board size stays fixed).
                    TutorialBubble(text: L(controller.tutorialText ?? slot))
                        .padding(.horizontal, 16)
                        .opacity(controller.tutorialText == nil ? 0 : 1)
                        .allowsHitTesting(controller.tutorialText != nil)
                }
                // Round 3: "left by colour" chips on big boards (9x9, 10x10). Fixed height: the row keeps its
                // space when the last colour is gone.
                if session.board.width >= 9 {
                    ColorChips(board: session.board, colorBlind: SaveStore.shared.state.settings.colorBlindMode)
                        .frame(height: 22)
                        .padding(.horizontal, 12)
                        // VoiceOver (round 14): the colours have no names, so the row reads as one counter list.
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(L("a11y.colors_left")))
                        .accessibilityValue(Text(ColorChips.counts(session.board).map { "\($0.count)" }.joined(separator: ", ")))
                }
                // The board yields height first (layoutPriority -1), so the
                // squad and booster bars below always keep their full size above the bottom safe area.
                // Device report (board resized on bug taps): nothing transient may change the column's height.
                // The rule tip, dead-end banner and booster-mode bar are overlays; the squad + booster bars
                // always keep their space (hidden while a booster mode bar covers them).
                // Review 11: the gilded frame >= 16 pt from the screen edges on every board size. The board keeps its
                // own aspect (no empty bands inside its slot); "Cells left" hugs it (8 pt) and the board + strip
                // block is centred in the spare height, so the leftover splits evenly instead of two dead bands.
                VStack(spacing: 8) {
                    // Round 14: on a boss level the hall's villain takes the place of "Cells left" - the row moves
                    // above the board (same height, the board keeps its size) and shows the cells as his health.
                    if let boss = bossVillain {
                        BossPerchRow(villain: boss, left: session.board.grimeLeft, total: session.totalCells)
                            .padding(.horizontal, 16)
                    }
                    BoardView(controller: controller, session: session)
                        // The grid is the real board ("left/right" in tutorials): never mirror it in RTL.
                        .environment(\.layoutDirection, .leftToRight)
                        .aspectRatio(CGFloat(max(1, session.board.width)) / CGFloat(max(1, session.board.height)),
                                     contentMode: .fit)
                        .overlay {
                            if let boss = bossVillain {
                                BossOnBoard(villain: boss, level: controller.launch.level.id, session: session)
                            }
                        }
                        .padding(.horizontal, 16)
                        .background(GameBoardStageGlow())
                        .overlay(alignment: .bottom) {
                            if session.isDeadEnd && session.phase == .playing && controller.anim == nil {
                                DeadEndBanner(controller: controller, session: session)
                                    .padding(.horizontal, 12)
                                    .padding(.bottom, 4)
                                    .transition(.move(edge: .bottom).combined(with: .opacity))
                            }
                        }
                        .layoutPriority(-1)
                    // Review 8: "Cells left" + the cleaned bar under the board (the header overflowed in ru / uk / ar).
                    if bossVillain == nil {
                        CellsLeftStrip(left: session.board.grimeLeft, total: session.totalCells)
                            .padding(.horizontal, 16)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                .layoutPriority(-1)
                VStack(spacing: 10) {
                    SquadBar(controller: controller, session: session)
                        .padding(.horizontal, 8)
                        .fixedSize(horizontal: false, vertical: true)
                    BoosterBarV2(controller: controller, session: session)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .opacity(controller.boosterMode == nil ? 1 : 0)
                .allowsHitTesting(controller.boosterMode == nil)
                .overlay(alignment: .bottom) {
                    if controller.boosterMode != nil {
                        BoosterModeBar(controller: controller)
                            .padding(.horizontal, 12)
                            .fixedSize(horizontal: false, vertical: true)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .padding(.bottom, 12)
            }
            .padding(.top, 4)
            // The play column stays inside the safe area (the background alone bleeds under it).
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            // The painted boss frame (boss_frame_*.png, BossPresence) replaces the code-drawn one once it is bundled.
            if controller.launch.isHardRestoration && !BossPresence.hasFrameArt(for: controller.launch) {
                HardLevelFrame(boss: controller.launch.isBoss)
                    .allowsHitTesting(false)
            }

            feedbackPopup

            GameToasts(controller: controller)
                .zIndex(11)

            if let start = controller.feastStart {
                SkinFeastOverlay(preset: controller.feastPreset, colors: controller.feastColors, start: start,
                                 skin: controller.feastSkin)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .zIndex(9)
            }

            if controller.showMoreBoosters {
                MoreBoostersSheet(controller: controller)
                    .transition(.opacity)
                    .zIndex(18)
            }

            if controller.starSlipShown {
                VStack {
                    StarSlipToast { controller.undoFromStarSlip() }
                        .padding(.top, 64)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(12)
            }

            if let b = controller.buyPrompt {
                BoosterBuyPopup(controller: controller, booster: b)
                    .transition(.opacity)
                    .zIndex(19)
            }

            if controller.showPause {
                PauseView(controller: controller)
                    .transition(.opacity)
                    .zIndex(20)
            }
            if controller.showFail {
                FailView(controller: controller, session: session, bridge: bridge)
                    .transition(.opacity)
                    .zIndex(21)
            }
            if controller.showWin {
                WinView(controller: controller, session: session, bridge: bridge)
                    .transition(.opacity)
                    .zIndex(22)
            }
            if controller.showReview {
                StarReviewView(controller: controller)
                    .transition(.opacity)
                    .zIndex(23)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: controller.tutorialText)
        .animation(.easeInOut(duration: 0.25), value: session.isDeadEnd)
        .animation(.easeInOut(duration: 0.2), value: controller.boosterMode)
        .onChange(of: bridge.lastRescueGrant) { grant in
            if !grant.isEmpty { controller.rescued() }
        }
        .onAppear {
            controller.start()
            Analytics.screen(controller.launch.context == .tutorial ? "tutorial" : "game")
        }
    }

    /// First-try win streak at this launch (changes only on win / fail, after the game screen).
    private var streak: Int { Economy.shared.store.state.firstTryStreak }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            IconButton("pause.fill", size: 42) {
                guard session.phase == .playing || session.phase == .animating else { return }
                withAnimation { controller.showPause = true }
                Analytics.screen("pause")
            }
            .accessibilityLabel(Text(L("pause.title")))
            VStack(alignment: .leading, spacing: 1) {
                if controller.launch.isHardRestoration {
                    Text(L(controller.launch.isBoss ? "level.boss" : "level.hard_restoration"))
                        .font(Theme.font(12, .heavy))
                        .foregroundColor(Theme.cream)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(controller.launch.isBoss ? Theme.redDark : Theme.hardLabel))
                }
                Text(controller.launch.title)
                    .font(Theme.font(17, .heavy))
                    .foregroundColor(Theme.textOnDark)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Text(controller.launch.subtitle)
                        .font(Theme.font(13, .bold))
                        .foregroundColor(Theme.textOnDarkSoft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    // Audit Dec 11 (3.3): the first-try win streak as a ribbon of 3 tier lights (Net / Anthill / Ladybug).
                    if controller.launch.context.isCampaign && streak > 0 {
                        StreakHUDChip(streak: streak)
                            .infoTip(L("tip.streak"), title: L("tip.streak.title"), id: "streak_hud")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // VoiceOver (round 14): the level title block reads as one heading.
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            // Review 8: only pause | title | moves in the header (the "Cells left" chip lives under the board),
            // so the row fits a 375 pt screen in all 20 languages and the pause button never shifts.
            movesBox.fixedSize()
                .infoTip(LF("tip.moves", session.effectivePar), id: "moves")
        }
        .padding(.horizontal, 12)
    }

    private var movesBox: some View {
        // Audit Dec 11 (2.2): moves LEFT in the current star tier, large, over the 3 stars that dim as the
        // thresholds pass ("Moves 0 / 11" read as "0 done"). BoardLookFix.MovesLeftBox; same Rules.stars thresholds.
        MovesLeftBox(moves: session.moves, par: session.effectivePar, stars: session.currentStars)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.35)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.gold.opacity(0.7), lineWidth: 1.5))
        .overlay(alignment: .bottom) {
            ComboBadge(combo: controller.combo, pulse: controller.comboPulse, breakID: controller.comboBreak)
                .offset(y: 16)
        }
    }

    /// Live tier popup: upgrades Yum -> Glutton -> Feast during the move, with the running cell count.
    @ViewBuilder private var feedbackPopup: some View {
        let t = controller.tier
        if t != .none {
            VStack(spacing: 0) {
                Text(L(t.textKey))
                    .font(Theme.display(t.fontSize))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundColor(t == .feast ? Theme.cream : Theme.goldLight)
                    .shadow(color: t == .feast ? Theme.accent : Theme.accentDark, radius: 0, x: 0, y: 4)
                    .shadow(color: t == .feast ? Theme.accentDark : .clear, radius: 0, x: 0, y: 7)
                    .shadow(color: .black.opacity(0.5), radius: 8, x: 0, y: 4)
                if controller.tierCount >= 6 {
                    Text("\u{00D7}\(controller.tierCount)")
                        .font(Theme.display(24))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundColor(Theme.cream)
                        .shadow(color: .black.opacity(0.6), radius: 4, x: 0, y: 2)
                        .monospacedDigit()
                }
            }
            .rotationEffect(.degrees(-6))
            .id(controller.tierID)
            .transition(.scale(scale: 0.3).combined(with: .opacity))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .zIndex(10)
        }
    }
}

/// Shown as soon as the remaining bug charges cannot clear the board (`GameSession.isDeadEnd`):
/// undo the last move (free undos first) or take a ladybug. The level is not failed yet.
struct DeadEndBanner: View {
    @ObservedObject var controller: GameController
    @ObservedObject var session: GameSession

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                PaintedGlyph(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 16, weight: .heavy))
                Text(L("game.dead_end"))
                    .font(Theme.font(15, .heavy))
                    .foregroundColor(Theme.textOnDark)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                bannerButton(L("game.dead_end.undo"), icon: "arrow.uturn.backward", enabled: session.canUndo,
                             free: session.freeUndosLeft > 0) {
                    controller.useUndo()
                }
                bannerButton(L("game.dead_end.ladybug"), icon: "ladybug.fill", enabled: true, free: false) {
                    controller.useLadybug()
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black.opacity(0.55)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.accent.opacity(0.8), lineWidth: 1.5))
    }

    private func bannerButton(_ title: String, icon: String, enabled: Bool, free: Bool,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                PaintedGlyph(systemName: icon)
                    .font(.system(size: 14, weight: .heavy))
                Text(title)
                    .font(Theme.font(14, .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if free {
                    Text(L("game.free"))
                        .font(Theme.font(12, .heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .layoutPriority(1)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Theme.green))
                }
            }
            .foregroundColor(Theme.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.goldGradient))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
    }
}

/// "Combo xN" badge under the move counter (game feel 3): pops 1.35 -> 1 when the multiplier grows,
/// jiggles and fades when the streak breaks; hidden below x2.
struct ComboBadge: View {
    let combo: ComboState
    let pulse: Int
    let breakID: Int
    @State private var shown = 2
    @State private var scale: CGFloat = 1
    @State private var opacity: Double = 0
    @State private var jiggle: CGFloat = 0

    var body: some View {
        Text(LF("game.combo", shown))
            .font(Theme.font(12, .heavy))
            .foregroundColor(Theme.ink)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(Capsule().fill(Theme.goldGradient))
            .overlay(Capsule().strokeBorder(Theme.goldLight, lineWidth: 1.5))
            .shadow(color: .black.opacity(0.4), radius: 3, x: 0, y: 2)
            .scaleEffect(scale)
            .modifier(ShakeEffect(amount: 4, shakes: 3, animatableData: jiggle))
            .opacity(opacity)
            .allowsHitTesting(false)
            .onAppear { sync(combo, animated: false) }
            .onChange(of: combo) { c in sync(c, animated: true) }
            .onChange(of: pulse) { _ in
                withAnimation(.easeOut(duration: 0.08)) { scale = 1.35 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { scale = 1 }
                }
            }
            .onChange(of: breakID) { _ in
                withAnimation(.linear(duration: 0.2)) { jiggle += 1 }
            }
    }

    private func sync(_ c: ComboState, animated: Bool) {
        if c.mult >= 2 {
            shown = c.mult
            withAnimation(animated ? .easeOut(duration: 0.2) : nil) { opacity = 1 }
        } else {
            withAnimation(animated ? .easeOut(duration: 0.3).delay(0.2) : nil) { opacity = 0 }
        }
    }
}

/// In-level booster with an empty stock: buy one and use it now, for coins or for gems.
struct BoosterBuyPopup: View {
    @ObservedObject var controller: GameController
    let booster: BoosterID
    @ObservedObject private var economy = Economy.shared

    var body: some View {
        Popup(title: booster.displayName, onClose: { withAnimation { controller.buyPrompt = nil } }) {
            VStack(spacing: 12) {
                SymbolArt(booster.symbolName, art: booster.artName, size: 40, color: booster == .ladybug ? Theme.red : Theme.ink, weight: .bold)
                Text(booster.descriptionText)
                    .font(Theme.bodyFont)
                    .foregroundColor(Theme.ink)
                    .multilineTextAlignment(.center)
                if economy.canBuyWithCoins(booster) {
                    Button {
                        SoundEngine.shared.play(.click)
                        controller.buyBooster(booster, gems: false)
                    } label: {
                        HStack(spacing: 6) {
                            Text(L("booster.buy_use"))
                            Spacer(minLength: 6)
                            CoinIcon(size: 20)
                            Text(CoinLabel.grouped(booster.priceCoins)).monospacedDigit()
                        }
                    }
                    .buttonStyle(BulgeButtonStyle(kind: .primary, fullWidth: true, fontSize: 17))
                }
                GemPriceButton(price: economy.boosterPriceGems(booster), kind: .blue, fontSize: 17, fullWidth: true,
                               title: L("booster.buy_use")) {
                    // GemPriceButton plays the feedback; the controller applies the booster.
                    guard economy.canAfford(.gems, economy.boosterPriceGems(booster)) else { return false }
                    controller.buyBooster(booster, gems: true)
                    return true
                }
            }
        }
    }
}
