//
//  FailView.swift
//  UI
//
//  "Save the attempt" (doc 09 1.1, replaces level_fail): header "Almost!" / "Cleared X%" with a progress bar,
//  a small copy of the board with the ghost of the best move the rescue would allow, the package
//  ("+2 ant, +1 ladybug") and the ways to pay, by `Economy.continueOffer` (k = 1...3 per attempt):
//  a free "restorer's gift" (first rescue ever), a video and coins (k = 1 only), gems with the escalation
//  shown ("next rescue: 3 charges for N"). Gems short -> the "Crystals" sheet. "Give up" -> -1 life
//  (not for free attempts / try-on / photo). Offers never show over this screen (`PopupQueue.rescueVisible`).
//

import SwiftUI

struct FailView: View {
    @ObservedObject var controller: GameController
    @ObservedObject var session: GameSession
    @ObservedObject var bridge: GameSessionBridge
    @ObservedObject private var economy = Economy.shared
    @ObservedObject private var ads = AdsService.shared
    @State private var gemSheet = false
    /// Decided once when the screen opens (Treats.swift near-miss offer).
    @State private var nearMissOffer = false

    /// The coin "Save" button is the screen's one live button: a near miss with a coin price and no free gift.
    nonisolated static func coinsLead(near: Bool, hasCoinsPrice: Bool, freeGift: Bool) -> Bool {
        near && hasCoinsPrice && !freeGift
    }

    private var isTutorial: Bool { controller.launch.context == .tutorial }
    private var info: RescueInfo { session.rescueInfo }
    private var offer: ContinueOffer? { bridge.continueOffer }

    var body: some View {
        ZStack {
            // Review 9: the same burgundy ribbon as every other popup (the grey torn banner read as a different game).
            Popup(title: L(info.near ? "rescue.near_title" : "rescue.title"), onClose: nil) {
                VStack(spacing: 12) {
                    RescueHeader(info: info, level: controller.launch.context.isCampaign ? controller.launch.level.id : 0)
                        .onAppear {
                            guard !isTutorial, controller.launch.context.isCampaign, offer?.freeGift == false,
                                  NearMiss.shouldOffer(level: controller.launch.level.id, cellsLeft: info.cellsLeft) else { return }
                            nearMissOffer = true
                            NearMiss.markShown()
                        }
                    if isTutorial {
                        PrimaryButton(L("fail.retry"), systemImage: "arrow.counterclockwise", kind: .green, fullWidth: true) {
                            controller.restart()
                        }
                    } else {
                        if let offer {
                            RescuePreviewCard(controller: controller, session: session, package: offer.package, k: offer.k)
                            // Round 14: one live element on this screen, the main call to action. On a near
                            // miss that is "Save" for coins; without it, the near-miss purchase. Everything else
                            // (title, villain, mini board, the other buttons) stands still.
                            let coinsLead = FailView.coinsLead(near: info.near, hasCoinsPrice: offer.coinsPrice != nil,
                                                               freeGift: offer.freeGift)
                            if nearMissOffer && !offer.freeGift {
                                NearMissButton(live: !coinsLead) { controller.rescueWithNearMiss() }
                            }
                            RescueButtons(controller: controller, bridge: bridge, offer: offer, near: coinsLead) {
                                gemSheet = true
                                Analytics.log(.rescueGemSheet(packShown: "gems_small", bought: false))
                            }
                        } else {
                            Text(L("rescue.no_more"))
                                .font(Theme.font(14, .bold))
                                .foregroundColor(Theme.inkSoft)
                                .multilineTextAlignment(.center)
                        }
                        if economy.boosterCount(.ladybug) > 0 {
                            Button {
                                controller.useOwnedLadybug()
                            } label: {
                                HStack(spacing: 6) {
                                    SymbolArt("ladybug.fill", art: BoosterID.ladybug.artName, size: 18, color: .white)
                                    Text(LF("fail.use_owned", economy.boosterCount(.ladybug)))
                                }
                            }
                            // Blue: never the same colour as the green gift / video buttons above it.
                            .buttonStyle(BulgeButtonStyle(kind: .blue, fullWidth: true, fontSize: 17))
                        }
                        giveUpButton
                    }
                }
            }
            if gemSheet {
                RescueGemSheet { gemSheet = false }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(2)
            }
        }
        .animation(.easeOut(duration: 0.25), value: gemSheet)
        .onAppear {
            PopupQueue.shared.rescueVisible = true
            guard !isTutorial else { return }
            economy.logRescueShown(level: controller.launch.levelKey, info: info)
            if info.near { SoundEngine.shared.play(.tick) }
        }
        .onDisappear { PopupQueue.shared.rescueVisible = false }
    }

    private var giveUpButton: some View {
        VStack(spacing: 2) {
            // Review round 10: one "Give up" (the red link and "Giving up costs 1 life" under it read as two).
            let costsLife = !economy.hasUnlimitedLives && !controller.launch.freeAttempt
            Button {
                SoundEngine.shared.play(.click)
                controller.giveUp()
            } label: {
                HStack(spacing: 4) {
                    Text(L("rescue.give_up"))
                    if costsLife {
                        Text("−1")
                        SymbolArt("heart.fill", art: "it_heart", size: 14, color: Theme.heart)
                    }
                }
            }
            .font(Theme.font(16, .heavy))
            .foregroundColor(Theme.red)
            .padding(.top, 2)
        }
    }
}

/// "Almost! 3 cells left" and "Cells left N" with the cleaned bar (the game screen's strip).
struct RescueHeader: View {
    let info: RescueInfo
    /// Campaign level (0 = none): picks the villain who teases a near miss (Story.swift).
    var level: Int = 0
    /// Round 14 (one live element per screen): the teasing villain leans in once when the popup opens and then
    /// stands still (it wobbled forever next to a pulsing title and two glinting buttons). Starts upright when
    /// nothing should move (Reduce Motion, screenshots).
    @State private var tauntTilt: Double = (Juice.reduceMotion || SnapshotMode.isActive) ? 0 : -9

    /// Cleared share of the board from the cell counts: at least 1% once anything is cleared
    /// (big boards rounded down to "0%"), at most 99% while grime is left.
    private var shownPct: Int {
        let total = max(1, info.totalCells)
        let cleared = max(0, min(total, total - info.cellsLeft))
        guard cleared > 0 else { return 0 }
        let pct = cleared * 100 / total
        return cleared < total ? max(1, min(99, pct)) : 100
    }

    var body: some View {
        VStack(spacing: 6) {
            if info.near {
                Text(LP("fail.near_miss", info.cellsLeft))
                    .font(Theme.display(22))
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundColor(Theme.accentDark)
                    .multilineTextAlignment(.center)
                if level > 0, let taunt = Story.nearMissTaunt(level: level),
                   let img = BugSprites.image(taunt.speaker, pose: taunt.pose) {
                    HStack(spacing: 8) {
                        img.resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                            .frame(width: 52, height: 52)
                            .rotationEffect(.degrees(tauntTilt), anchor: .bottom)
                            .onAppear {
                                guard tauntTilt != 0 else { return }
                                withAnimation(.interpolatingSpring(stiffness: 160, damping: 6)) { tauntTilt = 0 }
                            }
                        Text(L(taunt.key))
                            .font(Theme.font(14, .bold))
                            .foregroundColor(Theme.ink)
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.creamDark))
                    }
                    .transition(.scale.combined(with: .opacity))
                }
            }
            if !info.near && level > 0 { BossFailTaunt(level: level) }   // round 14: the boss's line (Story API)
            // Audit Dec 11 (4.6): what a give-up costs - the streak and its tier lights / gifts (BoardLookFix), shown
            // for any streak (a fail or give-up burns it from 1 up; a rescue keeps it).
            if level > 0 && Economy.shared.store.state.firstTryStreak > 0 {
                StreakLossLine(streak: Economy.shared.store.state.firstTryStreak)
            }
            // Review 8: one concept with the game screen — "Cells left N" + the cleaned bar (was "Cleared 36%"
            // here while the level showed "Cells left 21").
            CellsLeftStrip(left: info.cellsLeft, total: info.totalCells, onDark: false,
                           tint: info.near ? .gold : .green)
                .accessibilityValue(Text("\(info.cellsLeft), " + LF("rescue.cleared", shownPct)))
        }
    }
}

/// Mini board with the ghost of the best move of the first rescued bug, and the package chips.
struct RescuePreviewCard: View {
    @ObservedObject var controller: GameController
    @ObservedObject var session: GameSession
    let package: RescuePackage
    let k: Int

    var body: some View {
        let grant = session.rescuePreview(package)
        let lead = grant.first(where: { $0.species != .ladybug })?.species
        let ghost = lead.map { session.ghostMove(for: $0) } ?? []
        return HStack(spacing: 12) {
            // Review 9: the real board (painting under the cleared cells, painted grime) in a painted gold frame,
            // not flat pixel colours in a code-drawn border.
            RescueBoardFrame {
                RescueMiniBoard(board: session.board, pixels: controller.launch.pixels, ghost: ghost,
                                art: controller.showDustyGlass ? (controller.artPiece?.dusty ?? controller.artPiece?.image)
                                                               : controller.artPiece?.image,
                                artPreDusted: controller.showDustyGlass && controller.artPiece?.dusty != nil,
                                dusty: controller.showDustyGlass)
                    .frame(width: 108, height: 108)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(LF("rescue.k_of", k, 3))
                    .font(Theme.font(13, .heavy))
                    .foregroundColor(Theme.inkSoft)
                ForEach(Array(grant.enumerated()), id: \.offset) { _, g in
                    HStack(spacing: 6) {
                        SquadBugView(species: g.species)
                            .frame(width: 30, height: 30)
                        Text("+\(g.count)")
                            .font(Theme.display(18))
                            .foregroundColor(Theme.ink)
                        // Review 9: >= 12 pt (shrank to ~10 pt); a long name wraps to 2 lines instead.
                        Text(g.species.displayName)
                            .font(Theme.font(14, .heavy))
                            .foregroundColor(Theme.ink)
                            .labelLines(g.species.displayName)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if !ghost.isEmpty {
                    Text(LF("rescue.ghost_hint", ghost.count))
                        .font(Theme.font(13, .bold))
                        .foregroundColor(Theme.greenDark)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        // Review 12 (SE): the 3-line ghost hint ("...съест 13 клеток") sat on the painted rim at 10 pt.
        .padding(.vertical, 14)
        .background(TodayTileBackground(art: "ui_reward_tile", fallback: Color.white.opacity(0.45)))
    }
}

struct RescueMiniBoard: View {
    let board: Board
    let pixels: [RGB]
    let ghost: [Pos]
    /// The board's piece of the painting (GameController.artPiece): cleared cells show the real picture.
    var art: CGImage? = nil
    var artPreDusted = false
    var dusty = false

    /// Fixed "idle" time of the still picture: the ghost move at the bright point of its old pulse.
    static let stillIdle: Double = 0.3

    var body: some View {
        // Round 14 (one live element per screen, heat): a still picture with the ghost move highlighted. It was a
        // 15 fps timeline that redrew the whole mini board for as long as the popup was up.
        Canvas { ctx, size in
            let snap = BoardSnapshot(board: board, pixels: pixels,
                                     colorBlind: SaveStore.shared.state.settings.colorBlindMode,
                                     preview: Set(ghost.map { board.index($0) }), idleLife: false,
                                     dusty: dusty, art: art, artPreDusted: artPreDusted)
            BoardRenderer.draw(ctx, size: size, snap: snap, anim: nil, t: 0, idle: RescueMiniBoard.stillIdle)
        }
        .aspectRatio(CGFloat(max(1, board.width)) / CGFloat(max(1, board.height)), contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Gift / video / coins / gems, by the offer of this continue.
struct RescueButtons: View {
    @ObservedObject var controller: GameController
    @ObservedObject var bridge: GameSessionBridge
    let offer: ContinueOffer
    let near: Bool
    let onGemsShort: () -> Void
    @ObservedObject private var ads = AdsService.shared
    @ObservedObject private var economy = Economy.shared

    var body: some View {
        VStack(spacing: 9) {
            if offer.freeGift {
                Button {
                    SoundEngine.shared.play(.click)
                    Haptics.shared.tap()
                    controller.rescueWithGift()
                } label: {
                    // Review round 10: "Free gift" did not say what it does. "Continue for free" + why it is free
                    // (first rescue ever / VIP daily continue).
                    HStack(spacing: 8) {
                        SymbolArt("gift.fill", art: "it_icon_gift", size: 24, color: .white)
                        VStack(spacing: 0) {
                            Text(L("rescue.free_continue"))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text(offer.vipFree ? L("rescue.vip_free") : L("rescue.free_first"))
                                .font(Theme.font(12, .heavy))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .opacity(0.9)
                        }
                    }
                }
                .buttonStyle(BulgeButtonStyle(kind: .green, fullWidth: true, fontSize: 19))
                .shadow(color: Theme.goldLight.opacity(0.9), radius: 10)
            } else {
                if offer.adAllowed && !bridge.adContinueUsed && ads.canOfferRewarded(.continueAttempt) {
                    Button {
                        controller.rescueWithAd()
                    } label: {
                        HStack(spacing: 6) {
                            SymbolArt("play.rectangle.fill", art: "it_icon_ad_clapper", size: 18, color: .white)
                            Text(L("rescue.ad"))
                            Spacer(minLength: 4)
                            Text(LF("ads.left_today", ads.rewardedLeftToday))
                                .font(Theme.font(12, .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                    }
                    // Green: the video button; the owned-ladybug button below is blue, coins / gems orange.
                    .buttonStyle(BulgeButtonStyle(kind: .green, fullWidth: true, fontSize: 17))
                    .disabled(!ads.rewardedReady)
                    .onAppear { ads.rewardedOfferShown(.continueAttempt) }
                }
                if let coins = offer.coinsPrice {
                    Button {
                        controller.rescueWithCoins()
                    } label: {
                        HStack(spacing: 6) {
                            Text(L("rescue.save"))
                            Spacer(minLength: 6)
                            CoinIcon(size: 20)
                            Text(CoinLabel.grouped(coins)).monospacedDigit()
                        }
                    }
                    .buttonStyle(BulgeButtonStyle(kind: .primary, fullWidth: true, fontSize: 17))
                    .shadow(color: near ? Theme.goldLight.opacity(0.9) : .clear, radius: 12)
                    .juiceGlint(near, period: 1.8)
                }
                Button {
                    if !controller.rescueWithGems() { onGemsShort() }
                } label: {
                    HStack(spacing: 6) {
                        Text(L("rescue.save"))
                        Spacer(minLength: 6)
                        GemIcon(size: 20)
                        Text(CoinLabel.grouped(offer.gemsPrice)).monospacedDigit()
                    }
                }
                .buttonStyle(BulgeButtonStyle(kind: .gold, fullWidth: true, fontSize: 17))
                .accessibilityLabel(Text(LF("gems.price_a11y", offer.gemsPrice)))
                if offer.k < 3, economy.continuePackages.count > offer.k {
                    let next = economy.continuePackages[offer.k]
                    Text(LF("rescue.next_escalation", next.charges + next.ladybugs))
                        .font(Theme.captionFont)
                        .foregroundColor(Theme.inkSoft)
                        .multilineTextAlignment(.center)
                }
            }
        }
    }
}

/// Gems short on the rescue screen: the gem shop, the rescue stays open behind.
struct RescueGemSheet: View {
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.dim.ignoresSafeArea().onTapGesture { onClose() }
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    GemIcon(size: 26)
                    Text(L("rescue.gems_title"))
                        .font(Theme.font(19, .heavy))
                        .foregroundColor(Theme.ink)
                }
                Text(L("rescue.gems_text"))
                    .font(Theme.font(14, .semibold))
                    .foregroundColor(Theme.inkSoft)
                    .multilineTextAlignment(.center)
                PrimaryButton(L("rescue.gems_shop"), systemImage: "cart.fill", kind: .blue, fullWidth: true) {
                    onClose()
                    AppRouter.shared.openShop(source: "rescue_gems")
                }
                Button(L("common.close")) { onClose() }
                    .buttonStyle(BulgeButtonStyle(kind: .secondary, fullWidth: true, fontSize: 16))
            }
            .padding(18)
            .background(RoundedRectangle(cornerRadius: Theme.panelCornerRadius, style: .continuous).fill(Theme.creamGradient))
            .overlay(RoundedRectangle(cornerRadius: Theme.panelCornerRadius, style: .continuous).strokeBorder(Theme.gold, lineWidth: 3))
            .padding(.horizontal, 12)
            .padding(.bottom, 24)
        }
    }
}

struct PauseView: View {
    @ObservedObject var controller: GameController
    @ObservedObject private var store = SaveStore.shared
    @State private var confirmExit = false

    var body: some View {
        ZStack {
            Popup(title: L("pause.title"), onClose: { withAnimation { controller.showPause = false } }) {
                VStack(spacing: 12) {
                    HStack(spacing: 14) {
                        toggle("speaker.wave.2.fill", off: "speaker.slash.fill", on: store.state.settings.soundOn, name: "sound")
                        toggle("music.note", off: "music.note", on: store.state.settings.musicOn, name: "music")
                        toggle("iphone.radiowaves.left.and.right", off: "iphone.slash", on: store.state.settings.vibrationOn, name: "vibration")
                    }
                    .padding(.bottom, 4)

                    PrimaryButton(L("pause.resume"), systemImage: "play.fill", kind: .green, fullWidth: true) {
                        withAnimation { controller.showPause = false }
                    }
                    let restartCosts = controller.bridge.restartCostsLife(controller.session) && !Economy.shared.hasUnlimitedLives
                    PrimaryButton(restartCosts ? L("pause.restart") + "  −1" : L("pause.restart"),
                                  systemImage: "arrow.counterclockwise", kind: .primary, fullWidth: true,
                                  trailingArt: restartCosts ? "it_heart" : nil) {
                        controller.restart()
                    }
                    if controller.launch.context != .tutorial {
                        PrimaryButton(L("pause.exit"), systemImage: "door.left.hand.open", kind: .red, fullWidth: true) {
                            confirmExit = true
                        }
                    }
                }
            }
            if confirmExit {
                // Game confirm popup over the pause popup (no system alert).
                GameChoicePopup(
                    title: L("pause.exit_title"),
                    message: L("pause.exit_message"),
                    choices: [GameChoice(id: "exit", title: L("pause.exit_confirm"), kind: .red) {
                        confirmExit = false
                        controller.quit()
                    }],
                    onCancel: { confirmExit = false }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
                .zIndex(1)
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: confirmExit)
    }

    private func toggle(_ symbol: String, off: String, on: Bool, name: String) -> some View {
        Button {
            AppBootstrap.shared.setSetting(name, !on)
            Haptics.shared.selection()
        } label: {
            // Painted icon when there is one (greyed when off, with the red slash); SF on/off glyphs otherwise.
            let painted = KitSymbol.art(symbol).map { UIKitArt.has($0) } ?? false
            PaintedGlyph(systemName: on || painted ? symbol : off)
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(on ? Theme.ink : Theme.inkSoft.opacity(0.5))
                .saturation(on ? 1 : 0)
                .opacity(on ? 1 : 0.6)
                .frame(width: 58, height: 58)
                .background(Circle().fill(on ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.creamDark)))
                .overlay(Circle().strokeBorder(Theme.goldDark, lineWidth: 2))
                .overlay {
                    if !on && (symbol == off || painted) {
                        Rectangle().fill(Theme.red).frame(width: 3, height: 40).rotationEffect(.degrees(45))
                    }
                }
        }
        .buttonStyle(.plain)
    }
}

/// "So close!" $0.99 rescue: red button with the local price (StoreKit display price). `live`: it is the
/// screen's one live element (a light band crosses it now and then); otherwise it stands still.
struct NearMissButton: View {
    var live = true
    let action: () -> Void
    @ObservedObject private var store = StoreService.shared

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                PaintedGlyph(systemName: "bolt.heart.fill")
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("near_miss.title")).font(Theme.font(16, .heavy))
                    Text(L("near_miss.sub")).font(Theme.font(12, .bold)).opacity(0.85)
                }
                Spacer(minLength: 6)
                Text(store.displayPrice(.nearMiss)).font(Theme.font(17, .heavy)).monospacedDigit()
            }
        }
        .buttonStyle(BulgeButtonStyle(kind: .red, fullWidth: true, fontSize: 17))
        .shadow(color: Theme.goldLight.opacity(0.9), radius: 12)
        .juiceGlint(live, period: 1.8)
        .disabled(store.purchaseInProgress != nil)
    }
}
