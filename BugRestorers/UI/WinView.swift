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
//  TF49: opaque velvet backdrop (the level HUD and boosters no longer show through), optional curtains
//  (win_curtains_left/right), staged sequence stars -> card slides up -> rewards pop one by one -> the
//  "Fragment n/4" segment lights up -> buttons; rays spin only while shown; tap the backdrop to skip.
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
    /// Sparks on the coin counter each time the coin flight lands.
    @State private var coinLand = 0
    /// Where the coin reward tile sits (the coins fly from it into the counter).
    @State private var coinTileCenter: CGPoint?
    /// Centre of the counter's coin icon (the flight lands on the picture, not on a guessed point).
    @State private var counterIconCenter: CGPoint?
    @State private var flightStart: Date?
    @State private var flightCount = 0
    @State private var settled = false
    /// Coins in the reward row: count up from 0 (0.8 s) when the coins land.
    @State private var rewardCoins: Double = 0
    /// Museum stars in the reward row fly up toward the top.
    @State private var starsFly = false
    /// Staged sequence: curtains, card, reward chips (count shown), fragment segment, buttons.
    @State private var curtainsOpen = false
    @State private var cardIn = false
    @State private var rewardShown = 0
    @State private var fragLit = false
    /// The restored fragment wiping clean on the whole painting (0 -> 1).
    @State private var fragWipe: CGFloat = 0
    @State private var fragPop = false
    @State private var buttonsIn = false
    @State private var cardBurst = 0
    /// Rays exist (and spin) only while the screen is on.
    @State private var raysOn = false
    /// Tapped the backdrop: the end state at once, pending steps do nothing.
    @State private var skipped = false
    /// Fit to screen: measured natural heights of the content stack and the buttons, and of the content without
    /// its painting (`WinFit.rest`; negative = not measured yet).
    @State private var contentHeight: CGFloat = 0
    @State private var fitRest: CGFloat = -1
    @State private var buttonsHeight: CGFloat = 0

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
        ExitWatch.shared.crumb("win goNext")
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
        // Build 76 (owner): the original painted `ui_star_gold` (its own colour and gloss, pixels untouched) placed
        // exactly over each socket. Centre (x of w, y of h), side (of w), turn in degrees: fitted in PIL to the
        // socket's inner star outline (preview win_stars_v3.png; tools/fit_win_stars.py).
        let spots: [(CGFloat, CGFloat, CGFloat, Double)] = [(0.2991, 0.3306, 0.1370, -11.2),
                                                           (0.5003, 0.2386, 0.1825, 0),
                                                           (0.7006, 0.3321, 0.1375, 11.0)]
        return ZStack(alignment: .topLeading) {
            // Warm glow + gold rays, added (not dimmed) over the dark backdrop so they read bright gold, not olive.
            sunRays(size: w * 1.15)
                .position(x: w / 2, y: h * 0.3)
            KitImage(name: "ui_win_banner").frame(width: w, height: h)
            ForEach(0..<3, id: \.self) { i in
                let on = step > i && i < stars
                let (sx, sy, ss, turn) = spots[i]
                let sz = ss * w
                KitStar(kind: .gold, size: sz)
                    // Round 14: one gleam per screen, on the last star won (was a loop on every star).
                    .overlay(WinStarGleam(size: sz, delay: 0, active: on && i == stars - 1 && !reduceMotion))
                    .rotationEffect(.degrees(turn))
                    .scaleEffect(on ? 1 : (reduceMotion ? 1 : 2.2))
                    .rotationEffect(.degrees(on || reduceMotion ? 0 : -30))
                    .opacity(on ? 1 : 0)
                    .background(RingFlash(trigger: landed[i], color: Theme.goldLight).frame(width: sz * 1.4, height: sz * 1.4))
                    .overlay(SparkBurst(trigger: landed[i], count: 10, color: Theme.goldLight, speed: 150))
                    .position(x: w * sx, y: h * sy)
            }
            Text(title)
                .font(Theme.heading(26))
                .foregroundColor(Color(hex: "#5A1420"))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: w * 0.5, height: h * 0.19)
                .position(x: w * 0.5, y: h * 0.665)
                .opacity(titleIn ? 1 : 0)
                .scaleEffect(titleIn || reduceMotion ? 1 : 0.6)
        }
        .frame(width: w, height: h)
    }

    var body: some View {
        GeometryReader { geo in
        let compact = geo.size.height < 720
        ZStack {
            backdrop
                .contentShape(Rectangle())
                .onTapGesture { skipToEnd() }

            if hasCurtains {
                curtains(size: geo.size, insets: geo.safeAreaInsets)
            }

            // Owner (device): on a phone the stack (banner, card, buttons) was taller than the screen and pushed
            // "Next" (and the boss "surprise chest" button) off the bottom. The buttons keep their natural size and a
            // 16 pt margin above the safe area; the content above gets what is left: first the painting shrinks,
            // then (only if still too tall) the whole content stack is scaled down to fit.
            let gap: CGFloat = compact ? 8 : 12
            let avail = max(120, geo.size.height - Self.topReserve - Self.bottomMargin - gap - buttonsHeight)
            let scale = fitScale(available: avail)
            VStack(spacing: 0) {
                Spacer(minLength: Self.topReserve)
                winContent(size: geo.size, compact: compact, available: avail)
                    .fixedSize(horizontal: false, vertical: true)
                    .background(GeometryReader { g in
                        Color.clear.preference(key: WinFitHeightKey.self, value: ["content": g.size.height])
                    })
                    .scaleEffect(scale, anchor: .center)
                    .frame(height: contentHeight > 0 ? contentHeight * scale : nil)
                Color.clear.frame(height: gap)
                buttons
                    .padding(.horizontal, 30)
                    .fixedSize(horizontal: false, vertical: true)
                    .background(GeometryReader { g in
                        Color.clear.preference(key: WinFitHeightKey.self, value: ["buttons": g.size.height])
                    })
                    .offset(y: buttonsIn || reduceMotion ? 0 : 60)
                    .opacity(buttonsIn ? 1 : 0)
                    .allowsHitTesting(buttonsIn)
                Spacer(minLength: Self.bottomMargin)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onPreferenceChange(WinFitHeightKey.self) { d in
                if let c = d["content"], abs(c - contentHeight) > 0.5 { contentHeight = c }
                if let b = d["buttons"], abs(b - buttonsHeight) > 0.5 { buttonsHeight = b }
                // Content and painting of the same pass, as one number (see `WinFit`).
                if let c = d["content"], let p = d["painting"] {
                    let rest = WinFit.rest(stored: fitRest, content: c, painting: p)
                    if rest != fitRest { fitRest = rest }
                }
            }

            // Coin counter the coins fly into
            VStack {
                HStack {
                    Spacer()
                    HStack(spacing: 6) {
                        CoinIcon(size: 26)
                            .flightTarget(in: "win")
                        // Review 8: the HUD number format (12.3K), not "12 345".
                        CompactCountingText(value: shownCoins, font: Theme.display(19), color: Theme.textOnDark)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.black.opacity(0.45)))
                    .overlay(Capsule().strokeBorder(Theme.gold, lineWidth: 1.5))
                    .shadow(color: Theme.goldLight.opacity(counterBump ? 0.9 : 0), radius: 10)
                    .overlay(SparkBurst(trigger: coinLand, count: 12, color: Theme.goldLight, speed: 110))
                    .scaleEffect(counterBump ? 1.2 : 1)
                    .padding(.trailing, 16)
                }
                Spacer()
            }
            .padding(.top, 8)
            .allowsHitTesting(false)

            if let start = flightStart, !reduceMotion {
                FlyingSprites(count: flightCount,
                              from: coinTileCenter ?? CGPoint(x: geo.size.width / 2, y: geo.size.height * 0.6),
                              to: counterIconCenter ?? CGPoint(x: geo.size.width - 80, y: 26),
                              start: start,
                              sprite: .coin,
                              size: 30)
            }
        }
        .coordinateSpace(name: "win")
        .onPreferenceChange(WinCoinTileKey.self) { p in
            if let p { coinTileCenter = p }
        }
        .onPreferenceChange(FlightTargetKey.self) { p in
            if let p { counterIconCenter = p }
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
            raysOn = true
            runTimeline()
            if canDouble && ads.rewardedReady { ads.rewardedOfferShown(.doubleReward) }
            if quickWin {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.4) { goNext() }
            }
        }
        // The slow ray spin is the only repeating animation here: it goes with the screen.
        .onDisappear { raysOn = false; sunTurn = false }
        .overlay {
            if showSurprise {
                SurpriseChestView(onClose: { showSurprise = false })
                    .transition(.opacity)
            }
        }
    }

    // MARK: Fit to screen

    /// Room kept above the content for the coin counter (top right).
    private static let topReserve: CGFloat = 40
    /// Gap under the buttons, above the bottom safe area.
    private static let bottomMargin: CGFloat = 16

    /// The painting's image height: the default share of the screen, or less when the content would not fit
    /// (the rest of the content keeps its size; the painting goes down to 56 pt before anything is scaled).
    private func paintingMaxHeight(screenHeight: CGFloat, compact: Bool, available: CGFloat) -> CGFloat {
        WinFit.paintingMaxHeight(preferred: screenHeight * (compact ? 0.15 : 0.2), available: available, rest: fitRest)
    }

    /// Scale for the content stack so it fits the height left above the buttons (1 when it fits).
    private func fitScale(available: CGFloat) -> CGFloat {
        WinFit.scale(available: available, content: contentHeight)
    }

    /// Banner with stars + the fragment card (painting, fragment bar, rewards, extra rows).
    private func winContent(size: CGSize, compact: Bool, available: CGFloat) -> some View {
        // Build 76 (owner): the reward row touched the panel's wooden frame. The card has a fixed width and
        // the content sits inside the frame (WinCardMetrics: measured from ui_panel_small) with a margin;
        // the reward tiles share the content width evenly.
        let card = WinCardMetrics(screenWidth: size.width, compact: compact)
        return VStack(spacing: compact ? 8 : 12) {
            // The banner, its stars and the title are laid out as fractions of this width, so they scale together.
            header(width: min(size.width - 40, compact ? 290 : 330))

            VStack(spacing: compact ? 8 : 11) {
                paintingPreview(maxWidth: min(card.contentWidth * 0.72, 260),
                                // Review 8: a little smaller so the bigger reward tiles fit without scrolling.
                                maxHeight: paintingMaxHeight(screenHeight: size.height, compact: compact, available: available))
                    .background(GeometryReader { g in
                        Color.clear.preference(key: WinFitHeightKey.self, value: ["painting": g.size.height])
                    })
                fragmentProgress
                rewards(card)
                if !quickWin {
                    // Only when it has a row: an empty one still took a VStack gap at the bottom of the card.
                    if WinMetaRows.hasRows(controller: controller, bridge: bridge) {
                        WinMetaRows(controller: controller, bridge: bridge, visible: step >= 5, card: card)
                    }
                    eventProgress
                }
            }
            .frame(width: card.contentWidth)
            .fixedSize(horizontal: false, vertical: true)
            // The card hugs its content vertically.
            .winCardPanel(card)
            .overlay(SparkBurst(trigger: cardBurst, count: 46, speed: 300, confetti: true))
            // The restored fragment card slides up after the stars.
            .offset(y: cardIn || reduceMotion ? 0 : size.height * 0.6)
            .opacity(cardIn ? 1 : 0)
        }
    }

    // MARK: Backdrop, curtains, header

    /// Opaque-enough dark velvet: the level HUD, the squad and the booster bar do not show through.
    private var backdrop: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: "#2A1230"), Color(hex: "#160A18"), Color(hex: "#0E070F")],
                           startPoint: .top, endPoint: .bottom)
                .opacity(0.97)
            RadialGradient(colors: [Color(hex: "#FFB347").opacity(stars > 0 ? 0.28 : 0.1), .clear],
                           center: UnitPoint(x: 0.5, y: 0.22), startRadius: 0, endRadius: 420)
        }
        .ignoresSafeArea()
    }

    private var hasCurtains: Bool { UIKitArt.has("win_curtains_left") && UIKitArt.has("win_curtains_right") }

    /// Theatre curtains (art `win_curtains_left` / `_right`, optional): closed at the start, they slide out and
    /// stay as a narrow frame at the screen edges. Each half is drawn at the full screen height (safe areas
    /// included, so the gold rod sits at the very top) at its own aspect (~1:1.9), anchored to its screen edge;
    /// closed, the halves overlap in the middle.
    private func curtains(size: CGSize, insets: EdgeInsets) -> some View {
        let fullH = size.height + insets.top + insets.bottom
        let aspect = UIKitArt.pixelSize("win_curtains_left").map { $0.width / max(1, $0.height) } ?? 0.5
        let w = max(size.width / 2 + 2, fullH * aspect)
        let fullW = size.width + insets.leading + insets.trailing
        let keep = size.width * 0.13
        // Fixed widths, not maxWidth: .infinity: a flexible frame grows to its child's width, and a half is wider
        // than the screen on tall phones (w = fullH * 0.53 ~ 450 pt on a 393 pt screen). That made the whole
        // win ZStack wider than the screen, so the card and the coin counter were centred in the wider box and
        // cut off on the right (device report).
        return ZStack {
            curtainImage("win_curtains_left")
                .frame(width: w, height: fullH, alignment: .leading)
                .clipped()
                .offset(x: curtainsOpen ? -(w - keep) : 0)
                .frame(width: fullW, alignment: .leading)
            curtainImage("win_curtains_right")
                .frame(width: w, height: fullH, alignment: .trailing)
                .clipped()
                .offset(x: curtainsOpen ? w - keep : 0)
                .frame(width: fullW, alignment: .trailing)
        }
        .frame(width: fullW)
        .frame(maxHeight: .infinity)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder private func curtainImage(_ name: String) -> some View {
        if let ui = UIKitArt.image(name) {
            Image(uiImage: ui).resizable().interpolation(.medium).scaledToFill()
                .clipped()
        }
    }

    /// Banner art with stars in its sockets, or the code-drawn title + stars; golden rays behind either.
    @ViewBuilder private func header(width w: CGFloat) -> some View {
        if UIKitArt.has("ui_win_banner") {
            winBanner(width: w)
        } else {
            VStack(spacing: 6) {
                Text(title)
                    .font(Theme.heading(32))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(Theme.goldLight)
                    .shadow(color: Theme.accentDark, radius: 0, x: 0, y: 3)
                    .offset(y: titleIn || reduceMotion ? 0 : -120)
                    .opacity(titleIn ? 1 : 0)
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { i in
                        let on = step > i
                        PaintedGlyph(systemName: "star.fill")
                            .font(.system(size: i == 1 ? 64 : 50, weight: .heavy))
                            .foregroundColor(i < stars ? Theme.coin : Theme.inkSoft.opacity(0.6))
                            .shadow(color: i < stars ? Theme.coinDark : .clear, radius: 0, x: 0, y: 3)
                            .scaleEffect(on ? 1 : (reduceMotion ? 1 : 2.2))
                            .rotationEffect(.degrees(on || reduceMotion ? 0 : -30))
                            .opacity(on ? 1 : 0)
                            .background(RingFlash(trigger: landed[i], color: Theme.goldLight).frame(width: 90, height: 90))
                            .overlay(SparkBurst(trigger: landed[i], count: 10, color: Theme.goldLight, speed: 150))
                            .offset(y: i == 1 ? -10 : 0)
                    }
                }
                .frame(height: 80)
            }
            .frame(width: w)
            .background(sunRays(size: w * 1.15).allowsHitTesting(false))
        }
    }

    /// Review 11: a still soft golden halo (SoftGlow, as everywhere else) instead of the rotating full-size
    /// ui_sunburst rays: cheaper on the GPU and no "cheap rays" look.
    @ViewBuilder private func sunRays(size: CGFloat) -> some View {
        if raysOn && stars > 0 {
            SoftGlow(color: Color(hex: "#FFC94A"))
                .frame(width: size, height: size)
                .opacity(titleIn ? 0.9 : 0)
        }
    }

    // MARK: Fragment progress

    /// Campaign paintings have 4 fragments: "Fragment 3/4" with 4 segments. Review 8: the segments count the
    /// fragments done (the first `done` segments are lit, the newest one lights up after the rewards), so the
    /// label and the bar always agree (was: label "1/4" with the 3rd segment lit when earlier fragments were
    /// not done yet).
    @ViewBuilder private var fragmentProgress: some View {
        if controller.launch.context.isCampaign {
            let total = 4
            let current = max(0, min(total - 1, controller.launch.level.fragment))
            let doneBefore = Set(Economy.shared.fragmentsDone(paintingId: controller.launch.painting.id))
                .subtracting([current]).filter { $0 >= 0 && $0 < total }.count
            // Segment index of the fragment restored now (= fragments done before it).
            let newIndex = min(total - 1, doneBefore)
            VStack(spacing: 5) {
                Text(LF("game.fragment", min(total, doneBefore + 1), total))
                    .font(Theme.display(15))
                    .foregroundColor(Theme.inkSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                HStack(spacing: 5) {
                    ForEach(0..<total, id: \.self) { i in
                        let isNew = i == newIndex
                        let filled = i < newIndex || (isNew && fragLit)
                        Capsule()
                            .fill(Color(hex: "#5A3A2A").opacity(0.35))
                            .overlay(
                                Capsule()
                                    .fill(isNew ? AnyShapeStyle(LinearGradient(colors: [Color(hex: "#FFF1B8"), Theme.coin, Theme.accent],
                                                                               startPoint: .top, endPoint: .bottom))
                                                : AnyShapeStyle(Theme.goldGradient))
                                    .scaleEffect(x: filled ? 1 : 0.001, y: 1, anchor: .leading)
                            )
                            .overlay(Capsule().strokeBorder(Theme.goldDark.opacity(0.6), lineWidth: 1))
                            .frame(height: 14)
                            .shadow(color: isNew && fragLit ? Theme.goldLight.opacity(0.9) : .clear, radius: 6)
                            .scaleEffect(isNew && fragPop ? 1.12 : 1)
                            .overlay(isNew ? SparkBurst(trigger: fragLit ? 1 : 0, count: 14, color: Theme.goldLight, speed: 130) : nil)
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
                .frame(maxWidth: 220)
            }
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: Timeline

    private func at(_ t: Double, _ f: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + t) {
            if !skipped {
                ExitWatch.shared.crumb("win step \(step)/\(rewardShown)")
                f()
            }
        }
    }

    /// Reward chips present on this screen, in order (coins, museum stars, event tokens). Round 14: the level
    /// chest "n/10" left this row for the strip above "Next" (`WinChestStrip`).
    private var rewardSlots: [Int] {
        guard let r = bridge.winResult else { return [] }
        var s = [0]
        if Museum.shared.isUnlocked && r.museumStarsGained > 0 { s.append(1) }
        if r.reward.eventTokens > 0 { s.append(2) }
        return s
    }

    private func slotShown(_ id: Int) -> Bool {
        guard let k = rewardSlots.firstIndex(of: id) else { return false }
        return reduceMotion || rewardShown > k
    }

    /// Tap on the backdrop: jump to the end state (the coins are already credited).
    private func skipToEnd() {
        guard !skipped, !settled else { return }
        skipped = true
        flightStart = nil
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { finalState() }
    }

    private func finalState() {
        titleIn = true
        curtainsOpen = true
        cardIn = true
        buttonsIn = true
        fragLit = true
        fragWipe = 1
        fragPop = false
        rewardShown = 4
        if let r = bridge.winResult { rewardCoins = Double(bridge.doubled ? r.levelCoins * 2 : r.levelCoins) }
        shownCoins = Double(economy.coins)
        starsFly = true
        step = 7
        settled = true
    }

    /// The win screen timeline: curtains -> stars one by one -> the fragment card slides up -> rewards pop one
    /// after another (coins fly into the counter) -> the fragment segment lights up -> extra rows -> buttons.
    private func runTimeline() {
        let total = flyingCoinTotal
        // Snapshot mode (contact-sheet screenshots): the end state at once.
        if SnapshotMode.isActive {
            finalState()
            return
        }
        shownCoins = Double(max(0, economy.coins - total))
        let b: Double = hasCurtains && !reduceMotion ? 0.45 : 0
        if hasCurtains {
            SoundEngine.shared.play(.whoosh, volume: 0.6)
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.8)) { curtainsOpen = true }
        }
        at(b * 0.6) { withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { titleIn = true } }
        // Stars
        for i in 0..<3 {
            at(b + 0.35 + 0.3 * Double(i)) {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.5)) { step = max(step, i + 1) }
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
        // The fragment card slides up.
        let tCard = b + 1.3
        at(tCard) {
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.72)) { cardIn = true }
            SoundEngine.shared.play(.whoosh, volume: 0.45)
            if stars >= 3 && !reduceMotion { at(0.3) { cardBurst += 1 } }
            // The restored fragment wipes clean on the whole painting.
            at(reduceMotion ? 0.1 : 0.35) {
                withAnimation(reduceMotion ? .easeOut(duration: 0.25) : .easeInOut(duration: 0.8)) { fragWipe = 1 }
                if !reduceMotion { SoundEngine.shared.play(.sparkle, volume: 0.4) }
            }
        }
        // Rewards, one after another.
        let slots = rewardSlots
        let tRewards = tCard + 0.45
        let gap = 0.24
        for (k, id) in slots.enumerated() {
            at(tRewards + gap * Double(k)) {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.5)) { rewardShown = max(rewardShown, k + 1) }
                Haptics.shared.light()
                if id == 0 {
                    startCoins(total: total)
                } else {
                    SoundEngine.shared.play(.sparkle, volume: 0.45)
                }
            }
        }
        if slots.isEmpty { at(tRewards) { startCoins(total: total) } }
        // Fragment segment lights up.
        let tFrag = tRewards + gap * Double(max(1, slots.count)) + 0.15
        at(tFrag) {
            withAnimation(.easeOut(duration: 0.45)) { fragLit = true; step = max(step, 4) }
            withAnimation(.spring(response: 0.2, dampingFraction: 0.45)) { fragPop = true }
            at(0.22) { withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { fragPop = false } }
            if controller.launch.context.isCampaign {
                SoundEngine.shared.play(.sparkle, volume: 0.7)
                Haptics.shared.medium()
            }
        }
        // Combo bonus / chest / streak rows
        at(tFrag + 0.35) {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.65)) { step = max(step, 5) }
            if !reduceMotion { withAnimation(.easeIn(duration: 0.9)) { starsFly = true } }
            if controller.comboBonus > 0 {
                SoundEngine.shared.playComboUp(controller.combo.mult)
                Haptics.shared.light()
            }
        }
        // Bars
        at(tFrag + 0.7) {
            withAnimation(.easeOut(duration: 0.7)) { step = max(step, 6) }
            if !bridge.eventUpdates.isEmpty || bridge.winResult?.chest != nil {
                SoundEngine.shared.play(.sparkle, volume: 0.6)
            }
            if bridge.eventUpdates.contains(where: { $0.after >= $0.goal && $0.before < $0.goal }) {
                at(0.7) { Haptics.shared.medium() }
            }
        }
        // Buttons
        at(tFrag + 0.9) {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { buttonsIn = true }
        }
        at(tFrag + 1.5) {
            step = 7
            settled = true
            flightStart = nil
            shownCoins = Double(economy.coins)
        }
    }

    /// Reward row coins count up from 0 and the coins fly from the painting into the counter.
    private func startCoins(total: Int) {
        ExitWatch.shared.crumb("win coins \(total)")
        if let r = bridge.winResult {
            let target = Double(bridge.doubled ? r.levelCoins * 2 : r.levelCoins)
            if reduceMotion { rewardCoins = target } else { withAnimation(.easeOut(duration: 0.8)) { rewardCoins = target } }
        }
        let n = total > 0 ? max(3, min(12, total / 5)) : 0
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
            coinLand += 1
            at(0.15) { withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { counterBump = false } }
        }
    }

    /// Campaign: the whole painting (audit Dec 11 #1), so the restored fragment shows where it belongs.
    private var wholePainting: (image: CGImage, doneBefore: Set<Int>, current: Int)? {
        guard controller.launch.context.isCampaign, let art = controller.art else { return nil }
        let current = max(0, min(3, controller.launch.level.fragment))
        let done = Set(Economy.shared.fragmentsDone(paintingId: controller.launch.painting.id))
            .subtracting([current]).filter { $0 >= 0 && $0 < 4 }
        return (art.image, done, current)
    }

    /// The restored painting, ~60% of the screen width (height capped for tall paintings), gold frame,
    /// with a light shine sweeping across it. Campaign: the whole painting with the new fragment wiping clean
    /// (was a crop of one quarter, often a flat beige patch of sky).
    private func paintingPreview(maxWidth: CGFloat, maxHeight: CGFloat) -> some View {
        let lv = controller.launch.level
        let pixels = controller.launch.pixels
        let whole = wholePainting
        let ratio: CGFloat = whole.map { CGFloat($0.image.height) / CGFloat(max(1, $0.image.width)) }
            ?? CGFloat(lv.height) / CGFloat(max(1, lv.width))
        let w = min(maxWidth, maxHeight / max(0.01, ratio))
        // Otherwise the decoded board piece (prepared once at level start); cropping in body made a new CGImage on
        // every re-render of this screen, so the JPEG was decoded again during the coin flight.
        return Group {
            if let whole {
                WinWholePainting(image: whole.image, doneBefore: whole.doneBefore, current: whole.current, wipe: fragWipe)
            } else if let crop = controller.artPiece?.image ?? Self.cropped(controller.art) {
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

    @ViewBuilder private func rewards(_ card: WinCardMetrics) -> some View {
        if let r = bridge.winResult {
            // The reward row (coins count-up, stars, keys, chest n/10): the chips pop in one after another
            // once the card is up; the coins fly from the first one.
            rewardChips(r, card: card)
            if session.coinsCollected > 0 {
                Text(LF("win.crumbs", session.coinsCollected))
                    .font(Theme.font(13, .bold))
                    .foregroundColor(Theme.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .opacity(slotShown(0) ? 1 : 0)
            }
            if controller.comboBonus > 0 {
                HStack(spacing: 6) {
                    PaintedGlyph(systemName: "bolt.fill")
                        .font(.system(size: 15, weight: .heavy))
                    Text(LF("win.combo_bonus", controller.comboBonus))
                        .font(Theme.font(16, .heavy))
                        .foregroundColor(Theme.accentDark)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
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
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    RewardRow(reward: chest, iconSize: 18)
                }
                .opacity(step >= 5 ? 1 : 0)
            }
            if r.firstTryStreak >= 3 {
                HStack(spacing: 6) {
                    SymbolArt("flame.fill", art: nil, size: 16, color: Theme.accent, weight: .heavy)
                    Text(LF("win.streak", r.firstTryStreak))
                        .font(Theme.font(14, .bold))
                        .foregroundColor(Theme.accentDark)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.8)
                        .fixedSize(horizontal: false, vertical: true)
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

    private func showsChestProgress(_ r: LevelWinResult) -> Bool {
        controller.launch.context.isCampaign && r.isFirstCompletion && r.chest == nil && !r.isTryOn && !r.isReplayNoGain
    }

    /// One uncluttered row of painted reward tiles (review 8: the old inline row read tiny): coins (count up
    /// from 0, the coin flight starts from this tile), museum stars (fly up), event tokens.
    /// Build 76: every tile has the same width, computed from the card's content width, so the row never
    /// reaches the panel frame (4 tiles on an SE are ~64 pt, on a Pro Max ~78 pt, capped at 84 on iPad).
    private func rewardChips(_ r: LevelWinResult, card: WinCardMetrics) -> some View {
        let museumStars = Museum.shared.isUnlocked ? r.museumStarsGained : 0
        let tokens = r.reward.eventTokens
        let count = 1 + (museumStars > 0 ? 1 : 0) + (tokens > 0 ? 1 : 0)
        let t = card.tileWidth(count: count)
        let icon = t * 0.5
        let font = Theme.display(min(24, t * 0.32))
        return HStack(spacing: card.tileGap) {
            WinFitTile(width: t, highlight: true) {
                CoinIcon(size: icon)
                    .overlay(SparkBurst(trigger: slotShown(0) ? 1 : 0, count: 12, color: Theme.goldLight, speed: 120))
            } value: {
                HStack(spacing: 0) {
                    Text("+").font(font).foregroundColor(Theme.ink)
                    CountingText(value: rewardCoins, font: font, color: Theme.ink)
                }
                .environment(\.layoutDirection, .leftToRight)   // "+120", not "120+", in RTL too
            }
            .background(GeometryReader { g in
                Color.clear.preference(key: WinCoinTileKey.self,
                                       value: CGPoint(x: g.frame(in: .named("win")).midX, y: g.frame(in: .named("win")).minY + 24))
            })
            .modifier(ChipPop(on: slotShown(0)))
            if museumStars > 0 {
                WinFitTile(width: t) {
                    KitStar(kind: .gold, size: icon * 0.95)
                        .overlay {
                            // Earned stars fly up toward the top of the screen.
                            ForEach(0..<min(3, museumStars), id: \.self) { i in
                                KitStar(kind: .gold, size: icon * 0.72)
                                    .offset(x: CGFloat(i - 1) * 14 * (starsFly ? 1 : 0), y: starsFly ? -300 - CGFloat(i) * 30 : 0)
                                    .scaleEffect(starsFly ? 0.6 : 1)
                                    .opacity(starsFly ? 0 : (slotShown(1) ? 1 : 0))
                                    .allowsHitTesting(false)
                            }
                        }
                } value: {
                    Text("+\(museumStars)")
                        .font(font)
                        .foregroundColor(Theme.ink)
                        .environment(\.layoutDirection, .leftToRight)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(LF("win.museum_stars", museumStars)))
                .modifier(ChipPop(on: slotShown(1)))
            }
            if tokens > 0 {
                WinFitTile(width: t) {
                    EventTokenIcon(size: icon * 0.9)
                } value: {
                    Text("+\(tokens)")
                        .font(font)
                        .foregroundColor(Theme.ink)
                        .environment(\.layoutDirection, .leftToRight)
                }
                .modifier(ChipPop(on: slotShown(2)))
            }
        }
        .fixedSize()
        .frame(width: card.contentWidth)
    }

    @ViewBuilder private var eventProgress: some View {
        let updates = bridge.eventUpdates
        if !updates.isEmpty {
            VStack(spacing: 8) {
                ForEach(updates) { u in
                    HStack(spacing: 8) {
                        PaintedGlyph(systemName: u.type.symbolName)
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
                PrimaryButton(L("win.double"), systemImage: "play.rectangle.fill", art: "it_icon_ad_clapper", kind: .blue, fullWidth: true) {
                    bridge.doubleReward()
                }
                .opacity(step >= 3 ? 1 : 0)
            }
            if case .daily = controller.launch.context {
                PrimaryButton(L("common.share"), kind: .gold, fullWidth: true) {
                    ShareRenderer.shareDaily(moves: session.moves, par: session.par, sequence: session.shareSpeciesSequence)
                }
            }
            // Round 3: less than 3 stars -> free "Where did I lose a move?" and "Replay for 3 stars" (campaign).
            if stars < 3 && !session.history.isEmpty && controller.launch.context != .tutorial && !quickWin
                && controller.launch.tryOn == nil {
                HStack(spacing: 10) {
                    PrimaryButton(L("win.where_lost"), systemImage: "magnifyingglass", art: "it_boost_magnifier", kind: .secondary,
                                  fullWidth: true, fontSize: 15) {
                        controller.showWhereLost()
                    }
                    if controller.launch.context == .campaign {
                        PrimaryButton(L("win.replay_3"), kind: .secondary,
                                      fullWidth: true, fontSize: 15, trailingArt: "ui_star_gold") {
                            controller.replayForStars()
                        }
                    }
                }
                .opacity(step >= 3 ? 1 : 0)
            }
            if surprise.pending > 0 && !quickWin {
                PrimaryButton(L("surprise.button"), systemImage: "gift.fill", art: "it_icon_gift", kind: .primary, fullWidth: true) {
                    showSurprise = true
                }
                .juiceWobble(step >= 3, angle: 3, period: 1.6)
                .opacity(step >= 3 ? 1 : 0)
            }
            // Round 14 (p. 25): how close the next level chest is, right where the eye goes before "Next":
            // "7/10" on a bar and "3 more levels to the chest!". A still strip (the only pulse here stays "Next");
            // it is part of the measured buttons block, so the fit-to-screen logic above keeps working.
            if let r = bridge.winResult, showsChestProgress(r),
               let chest = WinChestStrip.progress(level: r.level, every: chestEvery) {
                WinChestStrip(done: chest.done, every: chestEvery, left: chest.left)
            }
            // Review 9 / build 76: plain "Next", no arrow (owner: the arrow looked cheap). No button on this screen
            // shows an arrow: share and replay are text only, the others use painted art.
            PrimaryButton(L("common.next"), kind: .green, fullWidth: true, fontSize: 24) {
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
    /// Card metrics: the gift tiles share the content width like the reward row.
    var card: WinCardMetrics? = nil

    /// Whether `body` shows any row (the win card leaves the view out otherwise).
    @MainActor static func hasRows(controller: GameController, bridge: GameSessionBridge) -> Bool {
        guard let r = bridge.winResult else { return false }
        return (r.blestkiGained > 0 && FeatureGate.shared.isRevealed(.collections))
            || (r.piggyGemsAdded > 0 && GemPiggyCard.isShown)
            || !r.boosterGifts.isEmpty
            || (r.isTryOn && controller.launch.tryOn != nil)
    }

    var body: some View {
        if let r = bridge.winResult {
            VStack(spacing: 6) {
                // Review 9: gifts as painted reward tiles (bow badge), like the reward row above, instead of
                // "Gift: Net x2" text lines.
                let blestki = r.blestkiGained > 0 && FeatureGate.shared.isRevealed(.collections)
                // Paid gem piggy bank: "+2" on the piggy (only where the shop card is shown too).
                let piggy = r.piggyGemsAdded > 0 && GemPiggyCard.isShown
                if blestki || piggy || !r.boosterGifts.isEmpty {
                    let n = (blestki ? 1 : 0) + (piggy ? 1 : 0) + r.boosterGifts.count
                    let t = card?.tileWidth(count: n) ?? 72
                    HStack(spacing: card?.tileGap ?? 8) {
                        if blestki {
                            WinFitGiftTile(width: t, art: BlestkiIcon.artName, symbol: "sparkles", value: "+\(r.blestkiGained)",
                                           a11y: LF("win.blestki", r.blestkiGained))
                        }
                        if piggy {
                            WinFitGiftTile(width: t, art: GemPiggyCard.art, symbol: "diamond.fill",
                                           value: "+\(r.piggyGemsAdded)", a11y: LF("win.piggy", r.piggyGemsAdded))
                        }
                        ForEach(Array(r.boosterGifts.enumerated()), id: \.offset) { _, b in
                            WinFitGiftTile(width: t, art: b.artName, symbol: b.symbolName, value: "x2",
                                           a11y: LF("win.booster_gift", b.displayName))
                        }
                    }
                    .fixedSize()
                    .padding(.top, 6)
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

/// Win screen fit math (pure; WinFitTests). The screen measures its own content and sizes the painting from that
/// measurement, so these rules have to settle whatever the measurements do.
/// Round 14: they did not. The content and painting heights were stored with separate 0.5 pt thresholds, and
/// heights are snapped to device pixels: on a 393x852 phone the content moved 2/3 pt per pass (over its
/// threshold) and the painting 1/3 pt (under its own), so the stored pair never matched, the painting's height
/// alternated between two values and the screen was laid out again without end (the screenshot test never came
/// back from its first layout: 28 700 body evaluations in 150 s, three review rounds without `win__ru.jpg`).
/// Now the painting's room comes from one number taken from one pass, replaced only by a real change, and the
/// room is a whole number of points.
enum WinFit {
    /// The painting view adds a 6 pt frame on each side around the image.
    static let paintingFrame: CGFloat = 12
    static let minPainting: CGFloat = 56
    /// Pixel snapping moves "content minus painting" by a fraction of a point from pass to pass; a real change
    /// (a row appears, another text size) is larger.
    static let restTolerance: CGFloat = 2

    /// Height of everything in the content but the painting: the stored value after a pass measured `content`
    /// and `painting` (`stored` < 0 = nothing measured yet).
    static func rest(stored: CGFloat, content: CGFloat, painting: CGFloat) -> CGFloat {
        let measured = content - painting
        return abs(measured - stored) > restTolerance ? measured : stored
    }

    /// The painting's image height: `preferred`, or less when the content would not fit into `available`
    /// (the rest of the content keeps its size; the painting goes down to 56 pt before anything is scaled).
    static func paintingMaxHeight(preferred: CGFloat, available: CGFloat, rest: CGFloat) -> CGFloat {
        guard rest > 0 else { return preferred }
        return max(minPainting, min(preferred, (available - rest - paintingFrame).rounded(.down)))
    }

    /// Scale for the content stack so it fits `available` (1 when it fits). A miss of under half a percent
    /// (a pixel or two, left over by `restTolerance`) goes into the gap above the buttons instead of a 0.998
    /// scale that only softens the text.
    static func scale(available: CGFloat, content: CGFloat) -> CGFloat {
        guard content > 0, available > 0 else { return 1 }
        let s = available / content
        return s >= 0.995 ? 1 : max(0.5, s)
    }
}

/// Win screen fit: natural heights of its parts ("content", "painting", "buttons").
private struct WinFitHeightKey: PreferenceKey {
    static let defaultValue: [String: CGFloat] = [:]
    static func reduce(value: inout [String: CGFloat], nextValue: () -> [String: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

/// A reward chip popping in (scale from small with a bounce, rising a little).
private struct ChipPop: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        content
            .scaleEffect(on ? 1 : 0.2)
            .offset(y: on ? 0 : 18)
            .opacity(on ? 1 : 0)
    }
}

/// Fan of thin rays from the centre (win screen fallback when `ui_sunburst` is missing).
struct SunRayFan: Shape {
    var rays: Int = 14

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        let w = Double.pi / Double(max(1, rays)) * 0.5
        for i in 0..<rays {
            let a = Double(i) / Double(rays) * 2 * .pi
            p.move(to: c)
            p.addLine(to: CGPoint(x: c.x + r * CGFloat(cos(a - w)), y: c.y + r * CGFloat(sin(a - w))))
            p.addLine(to: CGPoint(x: c.x + r * CGFloat(cos(a + w)), y: c.y + r * CGFloat(sin(a + w))))
            p.closeSubpath()
        }
        return p
    }
}
