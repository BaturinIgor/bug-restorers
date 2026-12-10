//
//  WinView.swift
//  UI
//
//  level_win: stars pop in one by one, coins, chest, event progress bars animate in turn,
//  "x2 for video", "Next" (interstitial by the rules, then pack_open / painting_complete / home).
//  Game feel (docs/08-game-feel.md 4): the title drops in; stars land one by one at 0.35 / 0.65 / 0.95 s
//  (scale 2.2 -> 1, turn -30 -> 0, ring + sparks, rising chime, heavy tap; a missed star thuds);
//  at 1.25 s the coins fly from the painting into the coin counter, which rolls up; then the combo
//  bonus row; then the bars fill with a glint; then "Next" breathes. Reduce Motion: no flights.
//  Round 3: with < 3 stars, "Where did I lose a move?" (StarReviewView) and "Replay for 3 stars".
//  v2: quick win on levels 1-3 (stars + coins + Next, auto-continue), boss / hard titles, museum stars,
//  blestki (only once collections are revealed), booster unlock gifts, x2 only when `canDoubleForAd`,
//  the try-on line ("The Starry Ant is back in the showcase").
//

import SwiftUI

struct WinView: View {
    @ObservedObject var controller: GameController
    @ObservedObject var session: GameSession
    @ObservedObject var bridge: GameSessionBridge
    @ObservedObject private var ads = AdsService.shared
    @ObservedObject private var economy = Economy.shared
    @ObservedObject private var surprise = SurpriseChest.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showSurprise = false
    @State private var step = 0
    @State private var titleIn = false
    @State private var sunTurn = false
    @State private var landed = [0, 0, 0]
    @State private var shownCoins: Double = 0
    @State private var counterBump = false
    @State private var flightStart: Date?
    @State private var flightCount = 0
    @State private var settled = false
    /// Coins in the reward row: count up from 0 (0.8 s) when the coins land.
    @State private var rewardCoins: Double = 0
    /// Museum stars in the reward row fly up toward the top.
    @State private var starsFly = false

    private var stars: Int {
        if case .won(let s) = session.phase { return s }
        return bridge.winResult?.stars ?? 1
    }

    @State private var leaving = false

    private var title: String {
        switch controller.launch.context {
        case .daily: return L("win.daily_title")
        case .masterpiece: return L("win.masterpiece_title")
        case .photo: return L("win.photo_title")
        case .tutorial, .campaign:
            if controller.launch.isBoss { return L("win.boss_title") }
            if controller.launch.isHardRestoration { return L("win.hard_title") }
            return L("win.title")
        }
    }

    /// Levels 1-3 (doc 10 2.1): short screen, no extra buttons, continues by itself.
    private var quickWin: Bool {
        controller.launch.context.isCampaign && OnboardingDirector.shared.isQuickWin(level: controller.launch.level.id)
    }

    private func goNext() {
        guard !leaving else { return }
        leaving = true
        controller.next()
    }

    /// Coins credited on this screen (level coins + combo bonus) that fly into the counter.
    private var flyingCoinTotal: Int {
        (bridge.winResult?.levelCoins ?? bridge.dailyCoins) + controller.comboBonus
    }

    /// Kit victory banner (art 214): title on the ribbon, gold stars land in the three sockets, sunburst behind.
    private func winBanner(width w: CGFloat) -> some View {
        let h = w * 424 / 768
        let sockets: [(CGFloat, CGFloat, CGFloat)] = [(0.302, 0.357, 0.19), (0.5, 0.265, 0.25), (0.70, 0.354, 0.19)]
        return ZStack(alignment: .topLeading) {
            // Warm glow + gold rays, added (not dimmed) over the dark backdrop so they read bright gold, not olive.
            RadialGradient(colors: [Color(hex: "#FFC94A").opacity(0.55), Color(hex: "#FF9F1C").opacity(0.18), .clear],
                           center: .center, startRadius: 0, endRadius: w * 0.55)
                .frame(width: w * 1.15, height: w * 1.15)
                .blendMode(.plusLighter)
                .opacity(stars > 0 ? 1 : 0)
                .position(x: w / 2, y: h * 0.3)
            KitImage(name: "ui_sunburst")
                .saturation(0)
                .colorMultiply(Color(hex: "#FFC94A"))
                .frame(width: w * 1.15, height: w * 1.15)
                .rotationEffect(.degrees(sunTurn ? 360 : 0))
                .blendMode(.plusLighter)
                .opacity(stars > 0 ? 0.8 : 0)
                .position(x: w / 2, y: h * 0.3)
                .animation(reduceMotion ? nil : .linear(duration: 24).repeatForever(autoreverses: false), value: sunTurn)
            KitImage(name: "ui_win_banner").frame(width: w, height: h)
            ForEach(0..<3, id: \.self) { i in
                let on = step > i && i < stars
                let (x, y, sz) = sockets[i]
                KitStar(kind: .gold, size: w * sz)
                    .scaleEffect(on ? 1 : (reduceMotion ? 1 : 2.2))
                    .rotationEffect(.degrees(on || reduceMotion ? 0 : -30))
                    .opacity(on ? 1 : 0)
                    .background(RingFlash(trigger: landed[i], color: Theme.goldLight).frame(width: w * sz * 1.4, height: w * sz * 1.4))
                    .overlay(SparkBurst(trigger: landed[i], count: 10, color: Theme.goldLight, speed: 150))
                    .position(x: w * x, y: h * y)
            }
            Text(title)
                .font(Theme.display(26))
                .foregroundColor(Color(hex: "#5A1420"))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: w * 0.5, height: h * 0.19)
                .position(x: w * 0.5, y: h * 0.665)
                .opacity(titleIn ? 1 : 0)
                .scaleEffect(titleIn || reduceMotion ? 1 : 0.6)
        }
        .frame(width: w, height: h)
        .onAppear { sunTurn = true }
    }

    var body: some View {
        GeometryReader { geo in
        ZStack {
            Theme.dim.ignoresSafeArea()
            VStack(spacing: 14) {
                if UIKitArt.has("ui_win_banner") {
                    winBanner(width: min(geo.size.width - 40, 360))
                } else {
                Text(title)
                    .font(Theme.display(34))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(Theme.goldLight)
                    .shadow(color: Theme.accentDark, radius: 0, x: 0, y: 3)
                    .offset(y: titleIn || reduceMotion ? 0 : -120)
                    .opacity(titleIn ? 1 : 0)

                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { i in
                        let on = step > i
                        Image(systemName: "star.fill")
                            .font(.system(size: i == 1 ? 64 : 50, weight: .heavy))
                            .foregroundColor(i < stars ? Theme.coin : Theme.inkSoft.opacity(0.6))
                            .shadow(color: i < stars ? Theme.coinDark : .clear, radius: 0, x: 0, y: 3)
                            .scaleEffect(on ? 1 : (reduceMotion ? 1 : 2.2))
                            .rotationEffect(.degrees(on || reduceMotion ? 0 : -30))
                            .offset(y: on || reduceMotion ? 0 : 90)
                            .opacity(on ? 1 : 0)
                            .background(RingFlash(trigger: landed[i], color: Theme.goldLight).frame(width: 90, height: 90))
                            .overlay(SparkBurst(trigger: landed[i], count: 10, color: Theme.goldLight, speed: 150))
                            .offset(y: i == 1 ? -10 : 0)
                    }
                }
                .frame(height: 80)
                }

                VStack(spacing: 12) {
                    paintingPreview(maxWidth: min(geo.size.width * 0.6, 280), maxHeight: geo.size.height * 0.27)
                    rewards
                    if !quickWin {
                        WinMetaRows(controller: controller, bridge: bridge, visible: step >= 5)
                        eventProgress
                    }
                }
                .creamPanel()
                .padding(.horizontal, 22)

                buttons
                    .padding(.horizontal, 30)
            }

            // Coin counter the coins fly into
            VStack {
                HStack {
                    Spacer()
                    HStack(spacing: 6) {
                        CoinIcon(size: 24)
                        CountingText(value: shownCoins, font: Theme.display(18), color: Theme.textOnDark)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.black.opacity(0.45)))
                    .overlay(Capsule().strokeBorder(Theme.gold, lineWidth: 1.5))
                    .scaleEffect(counterBump ? 1.2 : 1)
                    .padding(.trailing, 16)
                }
                Spacer()
            }
            .padding(.top, 8)

            if let start = flightStart, !reduceMotion {
                FlyingSprites(count: flightCount,
                              from: CGPoint(x: geo.size.width / 2, y: geo.size.height * 0.42),
                              to: CGPoint(x: geo.size.width - 80, y: 26),
                              start: start)
            }
        }
        }
        .onChange(of: bridge.doubled) { d in
            guard let r = bridge.winResult else { return }
            withAnimation(.easeOut(duration: 0.6)) { rewardCoins = Double(d ? r.levelCoins * 2 : r.levelCoins) }
        }
        .onChange(of: economy.coins) { c in
            // x2 for video after the flight: roll up to the new balance
            if settled { withAnimation(.easeOut(duration: 0.6)) { shownCoins = Double(c) } }
        }
        .onAppear {
            Analytics.screen("level_win")
            runTimeline()
            if canDouble && ads.rewardedReady { ads.rewardedOfferShown(.doubleReward) }
            if quickWin {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { goNext() }
            }
        }
        .overlay {
            if showSurprise {
                SurpriseChestView(onClose: { showSurprise = false })
                    .transition(.opacity)
            }
        }
    }

    /// The win screen timeline (game feel 4).
    private func runTimeline() {
        let total = flyingCoinTotal
        // Snapshot mode (contact-sheet screenshots): the end state at once. The timeline runs on asyncAfter, and
        // under load (ar / th captures) the stars and the step >= 5 rows (gift lines, event bars) were not in yet.
        if SnapshotMode.isActive {
            titleIn = true
            if let r = bridge.winResult { rewardCoins = Double(bridge.doubled ? r.levelCoins * 2 : r.levelCoins) }
            shownCoins = Double(economy.coins)
            starsFly = true
            step = 7
            settled = true
            return
        }
        shownCoins = Double(max(0, economy.coins - total))
        withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { titleIn = true }
        func at(_ t: Double, _ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + t, execute: f) }
        // Reward row coins count up from 0 while the stars land (done by ~1.15 s).
        if let r = bridge.winResult {
            let target = Double(bridge.doubled ? r.levelCoins * 2 : r.levelCoins)
            if reduceMotion {
                rewardCoins = target
            } else {
                at(0.35) { withAnimation(.easeOut(duration: 0.8)) { rewardCoins = target } }
            }
        }
        // Stars
        for i in 0..<3 {
            at(0.35 + 0.3 * Double(i)) {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.55)) { step = i + 1 }
                at(0.18) {
                    if i < stars {
                        SoundEngine.shared.playStar(i)
                        Haptics.shared.play(.starLand)
                        landed[i] += 1
                    } else {
                        SoundEngine.shared.play(.thud)
                        Haptics.shared.soft()
                    }
                }
            }
        }
        // Coins
        let n = total > 0 ? max(3, min(12, total / 5)) : 0
        var t = 1.25
        at(t) {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { step = 4 }
            guard n > 0 else { return }
            flightCount = n
            flightStart = Date()
            let base = Double(max(0, economy.coins - total))
            for j in 0..<n {
                let arrive = reduceMotion ? 0.05 * Double(j) : 0.06 * Double(j) + 0.55
                at(arrive) {
                    SoundEngine.shared.playCoinTick(j)
                    if j % 2 == 0 { Haptics.shared.light() }
                    withAnimation(.easeOut(duration: 0.12)) {
                        shownCoins = base + Double(total) * Double(j + 1) / Double(n)
                    }
                }
            }
            at((reduceMotion ? 0.05 * Double(n) : FlyingSprites.duration(count: n)) + 0.05) {
                flightStart = nil
                shownCoins = Double(economy.coins)
                withAnimation(.spring(response: 0.18, dampingFraction: 0.5)) { counterBump = true }
                at(0.15) { withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { counterBump = false } }
            }
        }
        t += n > 0 ? (reduceMotion ? 0.05 * Double(n) : FlyingSprites.duration(count: n)) + 0.1 : 0.3
        // Combo bonus row
        at(t) {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.65)) { step = 5 }
            if !reduceMotion { withAnimation(.easeIn(duration: 0.9)) { starsFly = true } }
            if controller.comboBonus > 0 {
                SoundEngine.shared.playComboUp(controller.combo.mult)
                Haptics.shared.light()
            }
        }
        // Bars
        at(t + 0.35) {
            withAnimation(.easeOut(duration: 0.7)) { step = 6 }
            if !bridge.eventUpdates.isEmpty || bridge.winResult?.chest != nil {
                SoundEngine.shared.play(.sparkle, volume: 0.6)
            }
            if bridge.eventUpdates.contains(where: { $0.after >= $0.goal && $0.before < $0.goal }) {
                at(0.7) { Haptics.shared.medium() }
            }
        }
        at(t + 1.1) {
            step = 7
            settled = true
        }
    }

    /// The restored painting, ~60% of the screen width (height capped for tall paintings), gold frame,
    /// with a light shine sweeping across it.
    private func paintingPreview(maxWidth: CGFloat, maxHeight: CGFloat) -> some View {
        let lv = controller.launch.level
        let pixels = controller.launch.pixels
        let ratio = CGFloat(lv.height) / CGFloat(max(1, lv.width))
        let w = min(maxWidth, maxHeight / max(0.01, ratio))
        return Group {
            // The decoded board piece (prepared once at level start); cropping in body made a new CGImage on
            // every re-render of this screen, so the JPEG was decoded again during the coin flight.
            if let crop = controller.artPiece?.image ?? Self.cropped(controller.art) {
                // Igor (Dec 9): the real painting, not the pixel grid.
                Image(decorative: crop, scale: 1)
                    .resizable()
                    .interpolation(.high)
            } else {
                pixelPreview(lv: lv, pixels: pixels)
            }
        }
        .frame(width: w, height: w * ratio)
        // Restored = bright: a touch of light and a warm, light vignette (dark fragments read as "dirty").
        .brightness(0.04)
        .overlay(
            RadialGradient(colors: [.clear, .clear, Color(hex: "#FFE7A8").opacity(0.35)],
                           center: .center, startRadius: 0, endRadius: max(w, w * ratio) * 0.75)
                .blendMode(.screen)
                .allowsHitTesting(false)
        )
        .juiceGlint(!reduceMotion, period: 2.6, opacity: 0.6)
        .clipped()
        .padding(6)
        .background(Theme.goldFrameGradient)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        // Gold halo from a static shape under the frame: a shadow on the whole view re-rendered it offscreen on every
        // glint frame.
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Theme.goldLight)
                .shadow(color: Theme.goldLight.opacity(step >= 1 || SnapshotMode.isActive ? 0.8 : 0), radius: 14)
        )
        // Warm glow around the frame.
        .background(
            RadialGradient(colors: [Color(hex: "#FFF3B0").opacity(0.9), Color(hex: "#FFC94A").opacity(0.45), .clear],
                           center: .center, startRadius: 4, endRadius: max(w, w * ratio) * 0.85)
                .padding(-28)
                .allowsHitTesting(false)
        )
    }

    private static func cropped(_ art: (image: CGImage, region: CGRect)?) -> CGImage? {
        guard let art else { return nil }
        let w = CGFloat(art.image.width), h = CGFloat(art.image.height)
        let r = CGRect(x: art.region.minX * w, y: art.region.minY * h,
                       width: art.region.width * w, height: art.region.height * h).integral
        return art.image.cropping(to: r)
    }

    private func pixelPreview(lv: LevelDef, pixels: [RGB]) -> some View {
        Canvas { ctx, size in
            let cell = min(size.width / CGFloat(max(1, lv.width)), size.height / CGFloat(max(1, lv.height)))
            for i in 0..<min(pixels.count, lv.width * lv.height) {
                let r = i / lv.width, c = i % lv.width
                let rect = CGRect(x: CGFloat(c) * cell, y: CGFloat(r) * cell, width: cell + 0.4, height: cell + 0.4)
                ctx.fill(Path(rect), with: .color(pixels[i].color))
            }
        }
    }

    @ViewBuilder private var rewards: some View {
        if let r = bridge.winResult {
            // The reward row (coins count-up, stars, keys, chest n/10) shows with the first star, not after the
            // coin flight, so it is on screen early (and in screenshots); the coins still fly at 1.25 s.
            rewardChips(r)
                .scaleEffect(step >= 1 || reduceMotion ? 1 : 0.6)
                .opacity(step >= 1 || reduceMotion ? 1 : 0)
            if session.coinsCollected > 0 {
                Text(LF("win.crumbs", session.coinsCollected))
                    .font(Theme.font(13, .bold))
                    .foregroundColor(Theme.inkSoft)
                    .opacity(step >= 1 || reduceMotion ? 1 : 0)
            }
            if controller.comboBonus > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundColor(Theme.accent)
                    Text(LF("win.combo_bonus", controller.comboBonus))
                        .font(Theme.font(16, .heavy))
                        .foregroundColor(Theme.accentDark)
                    CoinIcon(size: 18)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(Theme.goldLight.opacity(0.6)))
                .offset(x: step >= 5 || reduceMotion ? 0 : 260)
                .opacity(step >= 5 ? 1 : 0)
            }
            if let chest = r.chest {
                HStack(spacing: 8) {
                    SymbolArt("shippingbox.fill", art: "ui_chest_wood", size: 22, color: Theme.goldDark)
                    Text(L("win.chest"))
                        .font(Theme.font(15, .heavy))
                        .foregroundColor(Theme.ink)
                    RewardRow(reward: chest, iconSize: 18)
                }
                .opacity(step >= 5 ? 1 : 0)
            }
            if r.firstTryStreak >= 3 {
                HStack(spacing: 6) {
                    Image(systemName: "flame.fill").foregroundColor(Theme.accent)
                    Text(LF("win.streak", r.firstTryStreak))
                        .font(Theme.font(14, .bold))
                        .foregroundColor(Theme.accentDark)
                }
                .opacity(step >= 5 ? 1 : 0)
            }
        } else if bridge.dailyCoins > 0 {
            HStack(spacing: 8) {
                CoinIcon(size: 28)
                Text("+\(bridge.dailyCoins)")
                    .font(Theme.display(26))
                    .lineLimit(1)
                    .foregroundColor(Theme.ink)
            }
            .opacity(step >= 4 ? 1 : 0)
        }
        if case .daily = controller.launch.context {
            Text(LF("win.daily_moves", session.moves, session.par))
                .font(Theme.font(15, .bold))
                .foregroundColor(Theme.inkSoft)
        }
    }

    /// Levels between level chests (RC `level_chest.every`).
    private var chestEvery: Int { max(1, RemoteConfigService.shared.object(.levelChest).int("every", 10)) }

    /// One uncluttered row: coins (count up from 0), museum stars (fly up), event tokens, level chest n/10.
    private func rewardChips(_ r: LevelWinResult) -> some View {
        let museumStars = Museum.shared.isUnlocked ? r.museumStarsGained : 0
        let tokens = r.reward.eventTokens
        let showsChestProgress = controller.launch.context.isCampaign && r.isFirstCompletion && r.chest == nil
            && !r.isTryOn && !r.isReplayNoGain
        return HStack(spacing: 16) {
            HStack(spacing: 6) {
                CoinIcon(size: 30)
                HStack(spacing: 0) {
                    Text("+").font(Theme.display(26)).foregroundColor(Theme.ink)
                    CountingText(value: rewardCoins, font: Theme.display(26), color: Theme.ink)
                }
                .environment(\.layoutDirection, .leftToRight)   // "+120", not "120+", in RTL too
            }
            if museumStars > 0 {
                HStack(spacing: 4) {
                    KitStar(kind: .gold, size: 26)
                        .overlay {
                            // Earned stars fly up toward the top of the screen.
                            ForEach(0..<min(3, museumStars), id: \.self) { i in
                                KitStar(kind: .gold, size: 20)
                                    .offset(x: CGFloat(i - 1) * 14 * (starsFly ? 1 : 0), y: starsFly ? -300 - CGFloat(i) * 30 : 0)
                                    .scaleEffect(starsFly ? 0.6 : 1)
                                    .opacity(starsFly ? 0 : (step >= 1 ? 1 : 0))
                                    .allowsHitTesting(false)
                            }
                        }
                    Text("+\(museumStars)")
                        .font(Theme.display(20))
                        .lineLimit(1)
                        .foregroundColor(Theme.ink)
                }
                .accessibilityLabel(Text(LF("win.museum_stars", museumStars)))
            }
            if tokens > 0 {
                HStack(spacing: 4) {
                    EventTokenIcon(size: 20)
                    Text("+\(tokens)")
                        .font(Theme.display(20))
                        .lineLimit(1)
                        .foregroundColor(Theme.ink)
                }
            }
            if showsChestProgress {
                HStack(spacing: 4) {
                    SymbolArt("shippingbox.fill", art: "ui_chest_wood", size: 20, color: Theme.goldDark)
                    Text("\(r.level % chestEvery)/\(chestEvery)")
                        .font(Theme.font(16, .heavy))
                        .foregroundColor(Theme.inkSoft)
                        .monospacedDigit()
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    @ViewBuilder private var eventProgress: some View {
        let updates = bridge.eventUpdates
        if !updates.isEmpty {
            VStack(spacing: 8) {
                ForEach(updates) { u in
                    HStack(spacing: 8) {
                        Image(systemName: u.type.symbolName)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(u.type.accent)
                            .frame(width: 26)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(u.type.title)
                                .font(Theme.font(13, .heavy))
                                .foregroundColor(Theme.ink)
                            let value = step >= 6 ? u.after : u.before
                            ProgressBar(value: Double(value) / Double(max(1, u.goal)), height: 16, tint: u.type.accent,
                                        label: "\(value)/\(u.goal)")
                                .juiceGlint(step >= 6, period: 2.2, opacity: 0.6)
                                .overlay(SparkBurst(trigger: step >= 6 && u.after >= u.goal ? 1 : 0, count: 12,
                                                    color: Theme.goldLight, speed: 120))
                        }
                        if !u.rewards.isEmpty {
                            RewardRow(reward: u.rewards, iconSize: 14)
                        }
                    }
                }
            }
            .opacity(step >= 5 ? 1 : 0)
        }
    }

    private var canDouble: Bool {
        guard !quickWin, let r = bridge.winResult else { return false }
        return r.canDoubleForAd && !bridge.doubled && ads.rewardedLeftToday > 0
    }

    private var buttons: some View {
        VStack(spacing: 10) {
            // Hidden (not a disabled ghost) when no rewarded video is loaded.
            if canDouble && ads.rewardedReady {
                PrimaryButton(L("win.double"), systemImage: "play.rectangle.fill", kind: .blue, fullWidth: true) {
                    bridge.doubleReward()
                }
                .opacity(step >= 3 ? 1 : 0)
            }
            if case .daily = controller.launch.context {
                PrimaryButton(L("common.share"), systemImage: "square.and.arrow.up", kind: .gold, fullWidth: true) {
                    ShareRenderer.shareDaily(moves: session.moves, par: session.par, sequence: session.shareSpeciesSequence)
                }
            }
            // Round 3: less than 3 stars -> free "Where did I lose a move?" and "Replay for 3 stars" (campaign).
            if stars < 3 && !session.history.isEmpty && controller.launch.context != .tutorial && !quickWin
                && controller.launch.tryOn == nil {
                HStack(spacing: 10) {
                    PrimaryButton(L("win.where_lost"), systemImage: "magnifyingglass", kind: .secondary,
                                  fullWidth: true, fontSize: 15) {
                        controller.showWhereLost()
                    }
                    if controller.launch.context == .campaign {
                        PrimaryButton(L("win.replay_3"), systemImage: "arrow.counterclockwise", kind: .secondary,
                                      fullWidth: true, fontSize: 15) {
                            controller.replayForStars()
                        }
                    }
                }
                .opacity(step >= 3 ? 1 : 0)
            }
            if surprise.pending > 0 && !quickWin {
                PrimaryButton(L("surprise.button"), systemImage: "gift.fill", kind: .primary, fullWidth: true) {
                    showSurprise = true
                }
                .juiceWobble(step >= 3, angle: 3, period: 1.6)
                .opacity(step >= 3 ? 1 : 0)
            }
            PrimaryButton(L("common.next"), systemImage: "arrow.forward", kind: .green, fullWidth: true, fontSize: 24) {
                goNext()
            }
            .juicePulse(step >= 7, amount: 0.04, period: 1.2)
        }
    }
}

/// v2 rows under the coins: museum stars, blestki (only once collections are revealed), unlock gifts, try-on.
struct WinMetaRows: View {
    @ObservedObject var controller: GameController
    @ObservedObject var bridge: GameSessionBridge
    let visible: Bool

    var body: some View {
        if let r = bridge.winResult {
            VStack(spacing: 6) {
                if r.blestkiGained > 0 && FeatureGate.shared.isRevealed(.collections) {
                    row(icon: "sparkles", art: "it_sparkle", tint: Theme.purple, text: LF("win.blestki", r.blestkiGained))
                }
                ForEach(Array(r.boosterGifts.enumerated()), id: \.offset) { _, b in
                    row(icon: b.symbolName, art: b.artName, tint: Theme.blueDark, text: LF("win.booster_gift", b.displayName))
                }
                if r.isTryOn, let id = controller.launch.tryOn?.skinId {
                    row(icon: "tshirt.fill", tint: Theme.accentDark,
                        text: LF("win.tryon_line", SkinCatalog.skin(id)?.name ?? ""))
                }
            }
            .opacity(visible ? 1 : 0)
        }
    }

    private func row(icon: String, art: String? = nil, tint: Color, text: String) -> some View {
        HStack(spacing: 6) {
            SymbolArt(icon, art: art, size: 16, color: tint, weight: .heavy)
            Text(text)
                .font(Theme.font(14, .heavy))
                .foregroundColor(Theme.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
