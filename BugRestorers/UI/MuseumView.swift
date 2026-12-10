//
//  MuseumView.swift
//  UI
//
//  «Мой музей» — the home screen (doc 09 1.2, 7.1; doc 10 2.2, 2.5 Б/Ж/З).
//  Five primary elements, no more: "Play · N" (bottom centre; red frame on a boss, "Path" arrow to the map,
//  "In 1 level: a new bug" line), "Task ★N" (above Play on the left, pulses when affordable), the event slot
//  (left middle, the most urgent event only), "Today" (right middle) and the offer slot (right, only with an
//  active offer). Everything else is the room itself: rooms swipe horizontally; the lobby has the
//  "New restoration" wall (1.6x frame with the last completed painting), the golden doors of the Golden Hall
//  (teaser from level 18), the parcel crate, the cash desk (from level 20) and the "Dream" pedestal.
//  The museum never opens windows by itself: a ready task pulses; the first two tasks get a hand pointer.
//

import SwiftUI

struct MuseumView: View {
    @ObservedObject private var museum = Museum.shared
    @ObservedObject private var economy = Economy.shared
    @ObservedObject private var gate = FeatureGate.shared
    @ObservedObject private var badges = Badges.shared
    @ObservedObject private var events = LiveEvents.shared
    @ObservedObject private var director = OnboardingDirector.shared
    @ObservedObject private var store = StoreService.shared
    private var router: AppRouter { AppRouter.shared }

    @State private var page: String = ""
    @State private var exclaimAt: Date?
    @State private var lastTasksDone = -1
    @State private var hallList = false

    private var tasksDoneTotal: Int { museum.rooms.reduce(0) { $0 + $1.tasksDone } }

    var body: some View {
        ZStack {
            rooms
            controls
        }
        .onAppear {
            if page.isEmpty { page = museum.currentRoom?.id ?? museum.roomDefs.first?.id ?? "" }
            lastTasksDone = tasksDoneTotal
            Analytics.screen("home")
            checkRoomDone()
        }
        .onChange(of: tasksDoneTotal) { n in
            // A task was performed: a newcomer enters with "!" and the sparkle (doc 09 1.2).
            if lastTasksDone >= 0 && n > lastTasksDone {
                exclaimAt = Date()
                SoundEngine.shared.play(.sparkle)
                if n == 1 { director.logMoment("first_visitor", level: economy.maxLevel) }
            }
            lastTasksDone = n
        }
        .onChange(of: museum.lastRoomDone) { _ in checkRoomDone() }
        .sheet(isPresented: $hallList) {
            HallListSheet(current: page) { id in
                withAnimation(.easeInOut(duration: 0.35)) { page = id }
                hallList = false
            }
        }
    }

    private func checkRoomDone() {
        guard let id = museum.lastRoomDone else { return }
        museum.lastRoomDone = nil
        router.enqueue(.roomOpened(id))
    }

    // MARK: Rooms

    private var rooms: some View {
        TabView(selection: $page) {
            ForEach(museum.roomDefs, id: \.id) { def in
                MuseumRoomPage(def: def, exclaimAt: exclaimAt)
                    .tag(def.id)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
    }

    // MARK: Controls (the five primary elements)

    private var controls: some View {
        VStack(spacing: 0) {
            // Museum Fame badge (level + progress ring) right next to the hall title, so it reads as part of
            // the museum header instead of a stray star in the corner.
            HStack(spacing: 8) {
                FameBadge()
                roomTitle
            }
            .padding(.top, 6)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            Spacer()
            HStack(alignment: .center) {
                VStack(spacing: 14) { eventSlot }
                Spacer()
                VStack(spacing: 14) {
                    offerSlot
                    todaySlot
                }
            }
            .padding(.horizontal, 10)
            Spacer()
            HStack(alignment: .center, spacing: 8) {
                taskButton
                if museum.isUnlocked, museum.currentTask != nil, !museum.introTaskPending {
                    // star balance sits next to the task in the layout (no overlap with Play)
                    HStack(spacing: 3) {
                        KitStar(kind: .gold, size: 16)
                        Text("\(museum.stars)").monospacedDigit()
                    }
                    .font(Theme.font(14, .heavy))
                    .foregroundColor(.white)
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .background(Capsule().fill(Color.black.opacity(0.5)))
                    .accessibilityLabel(Text(LF("museum.stars_balance", museum.stars)))
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            MuseumPlayButton()
                .padding(.bottom, 18)
                .padding(.top, 12)
        }
    }

    /// Hall name: tap opens the list of all halls (Igor, Dec 9: swiping through 30+ halls is tiring).
    private var roomTitle: some View {
        let def = museum.roomDefs.first { $0.id == page }
        return Button {
            SoundEngine.shared.play(.click)
            Haptics.shared.tap()
            hallList = true
        } label: {
            HStack(spacing: 6) {
                Text(def.map { museum.roomTitle($0.id) } ?? L("museum.title"))
                    .font(Theme.font(18, .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                // Hall progress ("Lobby 9/12"): restored tasks of this hall, same count as the hall list.
                if let def, museum.isRoomOpen(def.id) {
                    let total = max(1, def.taskCosts.count)
                    let st = museum.state(def.id)
                    Text("\(st.completed ? total : min(st.tasksDone, total))/\(total)")
                        .font(Theme.font(14, .heavy))
                        .monospacedDigit()
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.black.opacity(0.35)))
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: 13, weight: .heavy))
            }
            .foregroundColor(Theme.goldLight)
            .shadow(color: .black.opacity(0.6), radius: 2)
            .padding(.horizontal, 16)
            .frame(height: 36)
            .frame(maxWidth: 280)
            .background(Capsule().fill(Color.black.opacity(0.35)))
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text(L("museum.halls")))
    }

    private func homeBadge(_ p: BadgePlace) -> BadgeValue {
        guard badges.homeBadges().contains(p) else { return .none }
        // At most 3 red badges on home (HomeBadgeBudget): claimable ones first.
        switch p {
        case .today: if !HomeBadgeBudget.allows(.today) { return .none }
        case .museumTask: if !HomeBadgeBudget.allows(.museumTask) { return .none }
        default: break
        }
        return badges.badge(p)
    }

    // 2. "Task ★N"
    @ViewBuilder private var taskButton: some View {
        if museum.isUnlocked, let task = museum.currentTask, !museum.introTaskPending {
            let can = museum.canPerform(task)
            Button {
                SoundEngine.shared.play(.click)
                Haptics.shared.tap()
                router.push(.museumTask(task.id))
                badges.markVisited(.museumTask)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "hammer.fill")
                    Text(L("museum.task"))
                    Image(systemName: "star.fill").foregroundColor(Theme.coin)
                    Text("\(task.stars)").monospacedDigit()
                }
                .font(Theme.font(16, .heavy))
            }
            .buttonStyle(BulgeButtonStyle(kind: can ? .gold : .secondary, fontSize: 16))
            .juicePulse(can, amount: 0.06, period: 1.0)
            .overlay(alignment: .topTrailing) { BadgeMark(value: homeBadge(.museumTask)).offset(x: 6, y: -6) }
            .overlay(alignment: .trailing) {
                // Hand pointer for the first two tasks (the only hint on screen, doc 10 1.1).
                if can && tasksDoneTotal < 2 { HandPointer().offset(x: 44, y: 10) }
            }
            .accessibilityLabel(Text(LF("museum.task_a11y", Museum.shared.taskTitle(task), task.stars)))
        }
    }

    // 3. Event slot: one icon, the most urgent active event (tutorial race > race > pass > masterpiece > others).
    @ViewBuilder private var eventSlot: some View {
        if gate.isRevealed(.events) {
            if let race = events.tutorialRaceStartsAt, events.tutorialRace == nil || events.tutorialRaceReady {
                SideButton(symbol: "flag.checkered", title: events.tutorialRaceReady ? L("race.ready_short") : TimeFormat.short(Int(max(0, race.timeIntervalSinceNow))),
                           badge: events.tutorialRaceReady && HomeBadgeBudget.allows(.eventSlot) ? 1 : 0,
                           tint: Theme.red, wobble: events.tutorialRaceReady) {
                    if events.tutorialRaceReady { events.startTutorialRace() }
                    router.homeTab = .events
                }
            } else if let e = urgentEvent {
                let kind = e.kind ?? .race
                SideButton(symbol: kind.symbolName, title: TimeFormat.short(Int(events.timeLeft(e))),
                           badge: events.progress(for: e).seen || !HomeBadgeBudget.allows(.eventSlot) ? 0 : 1,
                           tint: kind.accent, badgeArt: EventArt.iconName(e)) {
                    events.markSeen(e)
                    router.push(.event(e.id))
                }
            }
        }
    }

    private var urgentEvent: LiveEventDef? {
        let order: [LiveEventType] = [.race, .pass, .dig, .board, .merge, .special, .puzzleEvent, .stamp]
        let list = events.activeEvents.filter { $0.kind != nil && $0.kind != .double }
        return list.min { a, b in
            (order.firstIndex(of: a.kind ?? .stamp) ?? 9) < (order.firstIndex(of: b.kind ?? .stamp) ?? 9)
        }
    }

    // 4. "Today"
    @ViewBuilder private var todaySlot: some View {
        // Not on a locked hall: the button sat on top of the "Levels 49-52" slot under the scaffolding.
        if gate.isRevealed(.today), page.isEmpty || museum.isRoomOpen(page) {
            let b = homeBadge(.today)
            SideButton(symbol: "calendar", title: L("today.title"), badge: 0, tint: Theme.gold,
                       wobble: b != .none) {
                badges.markVisited(.today)
                router.push(.today)
            }
            .overlay(alignment: .topTrailing) { BadgeMark(value: b).offset(x: -4, y: -2) }
        }
    }

    // 5. Offer slot: only with an active personal offer (never in session 1).
    @ViewBuilder private var offerSlot: some View {
        if !director.isFirstSession, let offer = activeOffer {
            SideButton(symbol: "gift.fill", title: L("home.offer"), tint: Theme.accent, wobble: true) {
                router.push(.offer(offer))
            }
        }
    }

    private var activeOffer: OfferDef? {
        for t in [OfferTrigger.starter, .seasonEnd, .collectorMonthly] {
            if let o = store.offer(for: t) { return o }
        }
        return nil
    }
}

// MARK: - Play button

/// "Play · N": red frame and "Hard restoration" on a boss, the "Path" arrow (level map), and the
/// "In 1 level: a new bug" line with the silhouette of the next species (doc 10 2.2, 19th level).
struct MuseumPlayButton: View {
    @ObservedObject private var economy = Economy.shared
    @ObservedObject private var store = SaveStore.shared
    @ObservedObject private var director = OnboardingDirector.shared
    private var router: AppRouter { AppRouter.shared }

    private var level: Int { min(economy.maxLevel, max(1, LevelStore.shared.count)) }

    var body: some View {
        let boss = economy.isBossLevel(level)
        let hard = !boss && economy.isHardLevel(level)
        VStack(spacing: 4) {
            if let hint = director.nextBugHint, hint.level == level + 1, let sp = Species(rawValue: hint.species) {
                HStack(spacing: 6) {
                    BugShape(species: sp, art: CardArt(shell: "#1A1210", shell2: "#1A1210", pattern: "none",
                                                       eyes: "round", accessory: "none", glow: false))
                        .frame(width: 22, height: 22)
                        .opacity(0.8)
                    Text(L("museum.next_bug"))
                        .font(Theme.font(12, .heavy))
                        .foregroundColor(Theme.goldLight)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.black.opacity(0.45)))
            }
            HStack(spacing: 8) {
                if economy.maxLevel <= LevelStore.shared.count {
                    Button {
                        SoundEngine.shared.play(.click)
                        Haptics.shared.tap()
                        router.playCampaign(level)
                    } label: {
                        HStack(spacing: 10) {
                            DifficultyBadge(kind: boss ? .veryHard : (hard ? .hard : .normal))
                            VStack(spacing: 0) {
                                Text(LF("museum.play", level))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                                Text(L(boss ? "level.difficulty.very_hard" : (hard ? "level.difficulty.hard" : "level.difficulty.normal")))
                                    .font(Theme.font(12, .heavy))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                                    .opacity(0.9)
                            }
                        }
                        .frame(minWidth: 210)
                    }
                    .buttonStyle(PlayPlaqueStyle(boss: boss))
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.cornerRadius + 3, style: .continuous)
                            .strokeBorder(UIKitArt.has("ui_play_plaque") ? Color.clear
                                          : (boss ? Theme.redDark : (hard ? Theme.hardLabel : Color.clear)), lineWidth: 4)
                            .padding(-3)
                            .allowsHitTesting(false)
                    )
                    .overlay(alignment: .bottom) {
                        // win streak: a labelled chip instead of the unclear flames (Igor, Dec 9)
                        if store.state.firstTryStreak >= 3 {
                            HStack(spacing: 3) {
                                let st = store.state.firstTryStreak
                                let icon = st >= 10 ? "ui_streak_3" : st >= 6 ? "ui_streak_2" : "ui_streak_1"
                                if UIKitArt.has(icon) {
                                    KitImage(name: icon).frame(width: 18, height: 22)
                                } else {
                                    Image(systemName: "flame.fill")
                                }
                                Text(LF("win.streak", st)).lineLimit(1).fixedSize()
                            }
                            .font(Theme.font(11, .heavy))
                            .foregroundColor(.white)
                            .padding(.horizontal, 8)
                            .frame(height: 22)
                            .background(Capsule().fill(Theme.accent))
                            .overlay(Capsule().strokeBorder(Theme.goldLight, lineWidth: 1.5))
                            .offset(y: 14)
                            .allowsHitTesting(false)
                        }
                    }
                    .accessibilityLabel(Text(LF("museum.play", level)))
                } else {
                    PrimaryButton(L("map.all_done"), systemImage: "checkmark.seal.fill", kind: .gold) {}
                        .disabled(true)
                }
            }
        }
        .shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 4)
    }
}

/// Animated hand pointer (one hint at a time). Static with Reduce Motion.
struct HandPointer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tap = false

    var body: some View {
        Image(systemName: "hand.point.up.left.fill")
            .font(.system(size: 34, weight: .bold))
            .foregroundColor(Theme.cream)
            .shadow(color: .black.opacity(0.6), radius: 3, x: 0, y: 2)
            .rotationEffect(.degrees(-20))
            .offset(x: tap ? -6 : 0, y: tap ? -6 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { tap = true }
            }
    }
}

// MARK: - Room page

struct MuseumRoomPage: View {
    let def: MuseumRoomDef
    var exclaimAt: Date?
    @ObservedObject private var museum = Museum.shared
    @ObservedObject private var showcase = Showcase.shared
    @ObservedObject private var economy = Economy.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isLobby: Bool { def.id == museum.roomDefs.first?.id }
    private var open: Bool { museum.isRoomOpen(def.id) }

    /// Paintings of the room's level range (4 levels each), completed or not.
    private var slots: [(painting: Painting, firstLevel: Int, done: Bool)] {
        let hung = Set(museum.paintings(inRoom: def.id))
        var out: [(Painting, Int, Bool)] = []
        var lv = def.levels.lowerBound
        while lv <= def.levels.upperBound && out.count < 12 {
            if (lv - 1) % 4 == 0 {
                let ld = LevelStore.shared.level(lv)
                let p = PaintingStore.shared.painting(id: ld.paintingId)
                out.append((p, lv, hung.contains(p.id) || economy.isPaintingComplete(p.id)))
            }
            lv += 1
        }
        return out
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                stage
                if !open {
                    // Scaffold bars under the slots, so they never cut through the "Levels 21-24" labels.
                    ScaffoldingOverlay(startsAtLevel: nil)
                }
                if isLobby {
                    // Lobby: the visitors walk *behind* the props, so a bug or its heart bubble never covers
                    // the "Piggy bank" label or the "Dream?" chip (screenshots: "Piggy♥k", "Копи♥").
                    visitors
                    LobbyProps(size: geo.size)
                } else {
                    wall(size: geo.size)
                    visitors
                }
                if !open {
                    ScaffoldingPlaque(startsAtLevel: def.levels.lowerBound)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .zIndex(2)
                }
            }
        }
    }

    private var visitors: some View {
        VisitorsLayer(count: open ? museum.visitorsCount(roomId: def.id) : 0,
                      stops: stops, goldStops: goldStops, benchStop: benchStop,
                      // Walk lane above the bottom controls (Task / stars / Play sit at ~0.77-1.0):
                      // bugs and heart bubbles used to walk over the Task button.
                      exclaimAt: exclaimAt, royal: royalVisitors, floorY: 0.68)
    }

    /// Painted hall (art 113-143): the dusty room turns into the restored one task by task.
    /// The code-drawn decor is only the fallback when the art is missing.
    @ViewBuilder private var stage: some View {
        if let dusty = UIKitArt.image("hall_\(def.id)_dusty"), let clean = UIKitArt.image("hall_\(def.id)_restored") {
            let total = max(1, museum.tasks(roomId: def.id).count)
            let st = museum.state(def.id)
            let progress = st.completed ? 1.0 : min(1, Double(st.tasksDone) / Double(total))
            GeometryReader { g in
                ZStack {
                    Image(uiImage: dusty).resizable().interpolation(.medium).scaledToFill()
                    Image(uiImage: clean).resizable().interpolation(.medium).scaledToFill()
                        .opacity(progress)
                        .animation(.easeInOut(duration: 1.2), value: progress)
                }
                .frame(width: g.size.width, height: g.size.height)
                .clipped()
                .overlay(LinearGradient(colors: [Color.black.opacity(0.35), .clear, .clear, Color.black.opacity(0.45)],
                                        startPoint: .top, endPoint: .bottom))
            }
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        } else {
            decorStage
        }
    }

    // Decor of done tasks: the chosen variant's template + params, drawn in task order.
    private var decorStage: some View {
        let tasks = museum.tasks(roomId: def.id)
        let decor: [(DecorOption, Int, Bool)] = tasks.enumerated().compactMap { i, t in
            guard let v = museum.chosenVariant(t), let opt = museum.options(for: t).first(where: { $0.variant == v }) else { return nil }
            return (opt, i, v == .premium)
        }
        return TimelineView(.animation(minimumInterval: 1.0 / 10, paused: reduceMotion || !decor.contains(where: { $0.2 }))) { tl in
            Canvas { ctx, size in
                let t = tl.date.timeIntervalSinceReferenceDate
                // Bare room: dusty walls and floor.
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                    Gradient(colors: [Theme.backgroundLift, Theme.background]), startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height * 0.72)))
                ctx.fill(Path(CGRect(x: 0, y: size.height * 0.72, width: size.width, height: size.height * 0.28)),
                         with: .color(Theme.backgroundDeep))
                // Walls first, then floors, then the rest (so a floor never covers a bench).
                let order: (DecorPainter.Kind) -> Int = { k in k == .wall ? 0 : (k == .floor ? 1 : (k == .rug ? 2 : 3)) }
                for (opt, slot, premium) in decor.sorted(by: { order(DecorPainter.kind($0.0.template)) < order(DecorPainter.kind($1.0.template)) }) {
                    DecorPainter.draw(ctx, size: size, template: opt.template, params: opt.params, slot: slot, t: t, premium: premium)
                }
            }
        }
        .ignoresSafeArea(edges: .top)
    }

    private func wall(size: CGSize) -> some View {
        let cols = 4
        let frame = min(64, (size.width - 40) / CGFloat(cols) - 18)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: cols), spacing: 14) {
            ForEach(Array(slots.enumerated()), id: \.offset) { _, slot in
                if slot.done {
                    Button {
                        SoundEngine.shared.play(.click)
                        AppRouter.shared.push(.paintingDetail(slot.painting.id))
                    } label: {
                        MuseumFrame(painting: slot.painting, tier: museum.frameTier(paintingId: slot.painting.id),
                                    legendaryFrame: showcase.frame(for: slot.painting.id), size: frame)
                    }
                    .buttonStyle(.plain)
                } else {
                    FrameSilhouette(firstLevel: slot.firstLevel, size: frame)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, UIKitArt.has("hall_\(def.id)_dusty") ? max(60, size.height * 0.2) : 56)
    }

    private var stops: [CGFloat] { [0.12, 0.3, 0.5, 0.7, 0.88] }
    private var goldStops: Set<Int> {
        var s = Set<Int>()
        for (i, slot) in slots.prefix(5).enumerated() where slot.done && museum.frameTier(paintingId: slot.painting.id) == .gold {
            s.insert(i)
        }
        if isLobby, let id = museum.featuredPaintingId, museum.frameTier(paintingId: id) == .gold { s.insert(2) }
        return s
    }
    private var benchStop: Int? {
        let tasks = museum.tasks(roomId: def.id)
        let hasBench = tasks.contains { t in
            museum.chosenVariant(t) != nil && DecorPainter.kind(t.template) == .seating
        }
        return hasBench ? 1 : nil
    }
    private var royalVisitors: Bool {
        SkinCatalog.sets.contains { SkinCatalog.setBonus($0.id).visitorsCostume }
    }
}

/// Empty frame silhouette "Levels 41-44".
struct FrameSilhouette: View {
    let firstLevel: Int
    var size: CGFloat = 64

    var body: some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(Color.black.opacity(0.28))
            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(Theme.goldLight.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [5, 4])))
            .frame(width: size * 1.16, height: size * 1.16)
            .overlay(
                Text(LF("museum.frame_levels", firstLevel, firstLevel + 3))
                    .font(Theme.font(10, .heavy))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.6), radius: 1.5)
                    .minimumScaleFactor(0.7)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.black.opacity(0.55)))
                    .padding(3)
            )
    }
}

// MARK: - Lobby

/// The lobby's special props: "New restoration" wall, golden doors, parcel, cash desk, Dream pedestal.
struct LobbyProps: View {
    let size: CGSize
    @ObservedObject private var museum = Museum.shared
    @ObservedObject private var gate = FeatureGate.shared
    @ObservedObject private var golden = GoldenHall.shared
    @ObservedObject private var parcel = Parcel.shared
    @ObservedObject private var showcase = Showcase.shared
    @ObservedObject private var economy = Economy.shared
    private var router: AppRouter { AppRouter.shared }

    @State private var floatIn = false
    @State private var hung = false
    @State private var stampBurst = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            if gate.isRevealed(.goldenHallTeaser) || golden.isTeaserVisible {
                goldenDoors
                    .position(x: size.width * 0.5, y: size.height * 0.2)
            }
            featuredWall
                .position(x: size.width * 0.5, y: size.height * 0.42)
            dreamPedestal
                .position(x: size.width * 0.82, y: size.height * 0.68)
            if museum.cashUnlocked {
                cashDesk.position(x: size.width * 0.13, y: size.height * 0.6)
            }
            parcelCrate
                .position(x: size.width * 0.36, y: size.height * 0.7)
        }
        .frame(width: size.width, height: size.height)
    }

    // "New restoration": the 1.6x frame with the last completed painting; empty with a hand before the
    // intro task (tap -> the painting floats in from the bottom in 600 ms, spotlight, stamp, success).
    @ViewBuilder private var featuredWall: some View {
        let frame = min(150, size.width * 0.38)
        if museum.introTaskPending {
            Button {
                performIntro()
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(Theme.goldFrameGradient, lineWidth: 8)
                        .frame(width: frame * 1.16, height: frame * 1.16)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.35)))
                    if hung, let id = museum.featuredPaintingId ?? PaintingStore.shared.paintings.first?.id {
                        PaintingThumb(painting: PaintingStore.shared.painting(id: id))
                            .frame(width: frame, height: frame)
                            .offset(y: floatIn ? 0 : size.height * 0.6)
                    } else {
                        HandPointer().offset(x: 20, y: 30)
                    }
                }
                .overlay(SparkBurst(trigger: stampBurst, count: 18, color: Theme.goldLight, speed: 170))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L("museum.intro_a11y")))
        } else if let id = museum.featuredPaintingId {
            let p = PaintingStore.shared.painting(id: id)
            VStack(spacing: 4) {
                Button {
                    router.push(.paintingDetail(id))
                } label: {
                    MuseumFrame(painting: p, tier: museum.frameTier(paintingId: id),
                                legendaryFrame: showcase.frame(for: id), size: frame)
                        .background(Spotlight().frame(width: frame * 2, height: frame * 2.2).offset(y: -frame * 0.3))
                }
                .buttonStyle(.plain)
                Text(L("museum.new_restoration"))
                    .font(Theme.font(11, .heavy))
                    .foregroundColor(Theme.goldLight)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.black.opacity(0.5)))
            }
        }
    }

    private func performIntro() {
        guard !hung else { return }
        hung = true
        floatIn = false
        withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) { floatIn = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            SoundEngine.shared.play(.stamp)
            Haptics.shared.success()
            stampBurst += 1
            museum.performIntro()
        }
    }

    // Golden doors: soft glint once every 6 s, counter "N/12".
    private var goldenDoors: some View {
        Button {
            SoundEngine.shared.play(.click)
            router.push(golden.isUnlocked ? .goldenHall : .goldenDoors)
        } label: {
            VStack(spacing: 3) {
                HStack(spacing: 2) {
                    ForEach(0..<2, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Theme.goldGradient)
                            .frame(width: 26, height: 52)
                            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Theme.goldDark, lineWidth: 2))
                    }
                }
                .juiceGlint(true, period: 6, opacity: 0.7)
                // Arched top + knobs so the doors never read as a pause button; padlock while locked.
                .overlay(alignment: .top) {
                    Capsule()
                        .fill(Theme.goldGradient)
                        .overlay(Capsule().strokeBorder(Theme.goldDark, lineWidth: 2))
                        .frame(width: 56, height: 16)
                        .offset(y: -8)
                }
                .overlay {
                    HStack(spacing: 8) {
                        Circle().fill(Theme.goldDark).frame(width: 4, height: 4)
                        Circle().fill(Theme.goldDark).frame(width: 4, height: 4)
                    }
                    .offset(y: 6)
                }
                .overlay {
                    if !golden.isUnlocked {
                        SymbolArt("lock.fill", art: "it_icon_lock", size: 18, color: Theme.ink, weight: .heavy)
                            .offset(y: 10)
                    }
                }
                Text(golden.isUnlocked ? L("golden.title_short") : "\(golden.progress.have)/\(golden.progress.need)")
                    .font(Theme.font(11, .heavy))
                    .foregroundColor(Theme.goldLight)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.black.opacity(0.55)))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L("golden.title")))
    }

    // Parcel for the museum: crate with a ribbon and a timer; ready -> wobble, tap to claim.
    @ViewBuilder private var parcelCrate: some View {
        switch parcel.state {
        case .none, .claimed:
            EmptyView()
        case .waiting(let readyAt):
            VStack(spacing: 2) {
                crate(ready: false)
                TimerLabel(until: readyAt, font: Theme.font(11, .heavy), color: Theme.goldLight, systemImage: nil)
            }
            .onTapGesture { router.showToast(L("onb.toast.parcel")) }
        case .ready:
            Button {
                guard let r = parcel.claim() else { return }
                SoundEngine.shared.play(.packOpen)
                Haptics.shared.success()
                router.showToast(LF("parcel.claimed", r.coins))
                if r.packs.values.reduce(0, +) > 0 { router.push(.packOpen) }
            } label: {
                crate(ready: true)
            }
            .buttonStyle(.plain)
            .juiceWobble(true)
        }
    }

    private func crate(ready: Bool) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4).fill(Theme.goldDark).frame(width: 44, height: 34)
            Rectangle().fill(Theme.red).frame(width: 6, height: 34)
            Rectangle().fill(Theme.red).frame(width: 44, height: 6)
            Image(systemName: "seal.fill").font(.system(size: 12)).foregroundColor(Theme.red).offset(y: -18)
        }
        .overlay(alignment: .topTrailing) { if ready { Badge(count: 1).offset(x: 8, y: -8) } }
        .accessibilityLabel(Text(L("parcel.title")))
    }

    // Cash desk: 1 coin per visitor per hour, <= 30 a day (from level 20).
    private var cashDesk: some View {
        Button {
            let n = museum.collectCash()
            guard n > 0 else {
                // Nothing to collect: explain what the "0/30" pile is (visitors pay hourly, capped per day).
                router.showToast(LF("museum.cash_tip", museum.cashCap))
                return
            }
            SoundEngine.shared.play(.coin)
            Haptics.shared.light()
            router.showToast(LF("museum.cash_collected", n))
        } label: {
            VStack(spacing: 2) {
                // Painted coin stack; without the PNG a small pile of drawn coins (never a "$" glyph).
                if UIKitArt.has("it_coins_stack") {
                    KitImage(name: "it_coins_stack")
                        .frame(width: 38, height: 38)
                        .shadow(color: .black.opacity(0.3), radius: 1.5, y: 1.5)
                } else {
                    ZStack {
                        CoinIcon(size: 20).offset(x: -7, y: 5)
                        CoinIcon(size: 20).offset(x: 7, y: 5)
                        CoinIcon(size: 20).offset(y: -5)
                    }
                    .frame(width: 38, height: 38)
                }
                // Named, so the pile explains itself ("Piggy bank" over "12/150").
                Text(L("museum.cash_pile"))
                    .font(Theme.font(10, .heavy))
                    .foregroundColor(Theme.goldLight)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: 76)
                HStack(spacing: 2) {
                    CoinIcon(size: 12)
                    Text("\(museum.cash)/\(museum.cashCap)").monospacedDigit()
                }
                .font(Theme.font(11, .heavy))
                .foregroundColor(Theme.textOnDark)
                .lineLimit(1)
                .fixedSize()
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.35)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L("museum.cash")))
        .accessibilityHint(Text(LF("museum.cash_tip", museum.cashCap)))
    }

    // "Dream" pedestal: the dream item plays its idle; empty plaque "Dream?" after the first try-on.
    @ViewBuilder private var dreamPedestal: some View {
        if let dream = showcase.dream, let skin = SkinCatalog.skin(dream.id) {
            Button {
                router.push(.showcaseItem(dream.id))
            } label: {
                VStack(spacing: 0) {
                    SkinBugView(skin: skin, species: Species(rawValue: skin.species) ?? .ant, idle: true)
                        .frame(width: 54, height: 54)
                    PedestalShape(pedestalId: showcase.pedestalId)
                        .frame(width: 48, height: 40)
                    if let eta = showcase.etaDays(dream) {
                        Text(LF("showcase.eta_days", eta))
                            .font(Theme.font(10, .heavy))
                            .foregroundColor(Theme.goldLight)
                    }
                }
            }
            .buttonStyle(.plain)
        } else if gate.isRevealed(.skins) || economy.maxLevel >= 8 {
            Button {
                // The empty "Dream?" plaque explains itself: pick a dream outfit, it waits here with a countdown.
                router.showToast(L("museum.dream_tip"))
                if gate.isRevealed(.skins) {
                    router.collectionsSegment = .outfits
                    router.homeTab = .collections
                }
            } label: {
                VStack(spacing: 2) {
                    // A clear tappable chip (sparkles + "Dream?"), not a bare plaque.
                    HStack(spacing: 3) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11, weight: .heavy))
                        Text(L("museum.dream_plaque"))
                            .font(Theme.font(11, .heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .foregroundColor(Theme.ink)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .frame(maxWidth: 96)
                    .background(Capsule().fill(Theme.goldGradient))
                    .overlay(Capsule().strokeBorder(Theme.goldDark, lineWidth: 1.2))
                    .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                    PedestalShape(pedestalId: nil)
                        .frame(width: 48, height: 40)
                }
            }
            .buttonStyle(.plain)
        }
    }
}

/// A spotlight cone from above (featured wall, reveal scenes).
struct Spotlight: View {
    var body: some View {
        Canvas { ctx, size in
            var p = Path()
            p.move(to: CGPoint(x: size.width * 0.42, y: 0))
            p.addLine(to: CGPoint(x: size.width * 0.58, y: 0))
            p.addLine(to: CGPoint(x: size.width, y: size.height))
            p.addLine(to: CGPoint(x: 0, y: size.height))
            p.closeSubpath()
            ctx.fill(p, with: .linearGradient(Gradient(colors: [Theme.goldLight.opacity(0.35), .clear]),
                                              startPoint: CGPoint(x: size.width / 2, y: 0),
                                              endPoint: CGPoint(x: size.width / 2, y: size.height)))
        }
        .allowsHitTesting(false)
    }
}

/// Pedestals (doc 10 4.4.7): malachite, music box, crystal cube, cloud, throne; plain marble by default.
struct PedestalShape: View {
    let pedestalId: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15, paused: reduceMotion)) { tl in
            Canvas { ctx, size in
                let t = reduceMotion ? 0 : tl.date.timeIntervalSinceReferenceDate
                let id = pedestalId ?? ""
                let colors: [Color] = []   // cosmetics carry no palette: per-id colours below
                let body = CGRect(x: size.width * 0.2, y: size.height * 0.2, width: size.width * 0.6, height: size.height * 0.8)
                if id.contains("cloud") {
                    let bob = CGFloat(sin(t * 2 * .pi / 3)) * 2
                    for (dx, r) in [(-0.22, 0.28), (0.0, 0.34), (0.22, 0.28)] {
                        let c = CGPoint(x: size.width * (0.5 + CGFloat(dx)), y: size.height * 0.6 + bob)
                        ctx.fill(Path(ellipseIn: CGRect(x: c.x - size.width * CGFloat(r), y: c.y - size.height * 0.3,
                                                        width: size.width * CGFloat(r) * 2, height: size.height * 0.6)),
                                 with: .color(Theme.cream))
                    }
                    return
                }
                let main = colors.first ?? (id.contains("malachite") ? Theme.green : (id.contains("crystal") ? Theme.blue.opacity(0.5) : Theme.creamDark))
                ctx.fill(Path(body), with: .linearGradient(Gradient(colors: [main, main.opacity(0.7)]),
                                                           startPoint: CGPoint(x: body.minX, y: 0), endPoint: CGPoint(x: body.maxX, y: 0)))
                if id.contains("malachite") {
                    for k in 0..<4 {
                        var wave = Path()
                        let y = body.minY + body.height * CGFloat(k + 1) / 5
                        wave.move(to: CGPoint(x: body.minX, y: y))
                        wave.addQuadCurve(to: CGPoint(x: body.maxX, y: y), control: CGPoint(x: body.midX, y: y - 5))
                        ctx.stroke(wave, with: .color(colors.count > 1 ? colors[1] : Theme.green.opacity(0.6)), lineWidth: 1.5)
                    }
                }
                if id.contains("crystal") {
                    for k in 0..<3 {
                        let a = t * 0.6 + Double(k) * 2.1
                        var ray = Path()
                        ray.move(to: CGPoint(x: body.midX, y: body.midY))
                        ray.addLine(to: CGPoint(x: body.midX + CGFloat(cos(a)) * body.width * 0.45, y: body.midY + CGFloat(sin(a)) * body.height * 0.4))
                        ctx.stroke(ray, with: .color(Color.white.opacity(0.6)), lineWidth: 1.5)
                    }
                }
                if id.contains("throne") {
                    ctx.fill(Path(CGRect(x: body.minX, y: 0, width: body.width, height: body.height * 0.4)), with: .color(Theme.red))
                }
                if id.contains("musicbox") {
                    ctx.fill(Path(CGRect(x: body.minX - 2, y: body.minY, width: body.width + 4, height: 5)), with: .color(Theme.goldLight))
                }
                // capital
                ctx.fill(Path(CGRect(x: size.width * 0.12, y: size.height * 0.16, width: size.width * 0.76, height: 6)),
                         with: .color(Theme.gold))
                ctx.fill(Path(CGRect(x: size.width * 0.12, y: size.height - 6, width: size.width * 0.76, height: 6)),
                         with: .color(Theme.goldDark))
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Task sheet

/// "Task ★N": pay stars, then pick the finish (2 free, Luxury for coins, Premium for gems from level 25).
/// Owned variants can be switched later for free.
struct MuseumTaskSheet: View {
    let taskId: String
    let onClose: () -> Void
    @ObservedObject private var museum = Museum.shared
    @ObservedObject private var economy = Economy.shared
    @State private var performedVariant: DecorVariant?
    @State private var burst = 0

    private var task: MuseumTask? {
        for def in museum.roomDefs {
            if let t = museum.tasks(roomId: def.id).first(where: { $0.id == taskId }) { return t }
        }
        return nil
    }

    var body: some View {
        Popup(title: task.map { Museum.shared.taskTitle($0) } ?? L("museum.task"), onClose: onClose) {
            if let t = task {
                content(t)
            }
        }
        .onAppear { Analytics.screen("museum_task") }
    }

    private func content(_ t: MuseumTask) -> some View {
        let owned = museum.ownedVariants(t)
        let done = !owned.isEmpty
        return VStack(spacing: 12) {
            if !done {
                HStack(spacing: 6) {
                    Image(systemName: "star.fill").foregroundColor(Theme.coin)
                    Text(LF("museum.task_cost", t.stars, museum.stars))
                        .font(Theme.font(15, .heavy))
                        .foregroundColor(Theme.ink)
                }
                if !museum.canPerform(t) {
                    Text(L("museum.need_stars"))
                        .font(Theme.captionFont)
                        .foregroundColor(Theme.inkSoft)
                        .multilineTextAlignment(.center)
                }
            } else {
                Text(L("museum.switch_hint"))
                    .font(Theme.captionFont)
                    .foregroundColor(Theme.inkSoft)
            }
            ForEach(museum.options(for: t).filter { $0.variant != .premium || (t.hasPremium && museum.premiumUnlocked) },
                    id: \.variant) { opt in
                optionRow(t, opt, owned: owned.contains(opt.variant), chosen: museum.chosenVariant(t) == opt.variant)
            }
        }
        .overlay(SparkBurst(trigger: burst, count: 16, confetti: true))
    }

    private func optionRow(_ t: MuseumTask, _ opt: DecorOption, owned: Bool, chosen: Bool) -> some View {
        HStack(spacing: 10) {
            Group {
                if UIKitArt.has(Self.variantArt(opt.variant)) {
                    // No per-variant decor art: show what the task places (bench, lamp, rug...) in the
                    // variant's own colours inside the tier frame, not an empty frame on a dark square.
                    ZStack {
                        LinearGradient(colors: [Theme.creamDark, Theme.cream], startPoint: .top, endPoint: .bottom)
                        Image(systemName: DecorPainter.symbol(DecorPainter.kind(opt.template)))
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(DecorPainter.color(opt.params, "color", Theme.goldDark),
                                             DecorPainter.color(opt.params, "color2", Theme.accentDark))
                            .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                        KitImage(name: Self.variantArt(opt.variant)).padding(2)
                    }
                } else {
                    Canvas { ctx, size in
                        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.backgroundLift))
                        DecorPainter.draw(ctx, size: size, template: opt.template, params: opt.params, slot: 0, t: 0,
                                          premium: opt.variant == .premium)
                    }
                }
            }
            .frame(width: 64, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(chosen ? Theme.green : Theme.goldDark, lineWidth: chosen ? 3 : 1.5))
            VStack(alignment: .leading, spacing: 2) {
                Text(L("decor.\(opt.variant.rawValue)"))
                    .font(Theme.font(15, .heavy))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if opt.variant == .premium {
                    Text(L("decor.premium_note")).font(Theme.captionFont).foregroundColor(Theme.inkSoft)
                }
            }
            Spacer(minLength: 4)
            actionButton(t, opt.variant, owned: owned, chosen: chosen)
                .fixedSize()
                .layoutPriority(1)
        }
    }

    /// Quality tier of a decor variant shown with the kit frames (art 108-112).
    static func variantArt(_ v: DecorVariant) -> String {
        switch v {
        case .free1: return "it_frame_wood"
        case .free2: return "it_frame_bronze"
        case .luxury: return "it_frame_gold"
        case .premium: return "it_frame_rainbow"
        }
    }

    @ViewBuilder
    private func actionButton(_ t: MuseumTask, _ v: DecorVariant, owned: Bool, chosen: Bool) -> some View {
        if chosen {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 26)).foregroundColor(Theme.green)
        } else if owned {
            Button(L("decor.choose")) { _ = museum.choose(v, for: t) }
                .buttonStyle(BulgeButtonStyle(kind: .secondary, fontSize: 14))
        } else {
            Button {
                pay(t, v)
            } label: {
                switch v {
                case .free1, .free2:
                    Text(L("common.free")).lineLimit(1).minimumScaleFactor(0.6)
                case .luxury:
                    HStack(spacing: 3) { CoinIcon(size: 16); Text("\(museum.luxuryPrice())") }
                case .premium:
                    HStack(spacing: 3) { GemIcon(size: 16); Text("\(museum.premiumPrice())") }
                }
            }
            .buttonStyle(BulgeButtonStyle(kind: v == .premium ? .blue : (v == .luxury ? .primary : .green), fontSize: 14))
            .disabled(museum.ownedVariants(t).isEmpty && !museum.canPerform(t))
        }
    }

    private func pay(_ t: MuseumTask, _ v: DecorVariant) {
        let first = museum.ownedVariants(t).isEmpty
        let ok = first ? museum.perform(t, variant: v) : museum.buyVariant(v, for: t)
        if ok {
            SoundEngine.shared.play(.stamp)
            Haptics.shared.success()
            burst += 1
            if first {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { onClose() }
            }
        } else {
            Haptics.shared.warning()
            if v == .premium { GemsFeedback.notEnoughGems(openShop: true) }
            else if v == .luxury { AppRouter.shared.showToast(L("common.not_enough_coins")) }
            else { AppRouter.shared.showToast(L("museum.need_stars")) }
        }
    }
}


// MARK: - Difficulty badge (green / yellow / red, Homescapes-like)

struct DifficultyBadge: View {
    enum Kind { case normal, hard, veryHard }
    let kind: Kind

    var body: some View {
        let (color, symbol): (Color, String) = {
            switch kind {
            case .normal: return (Theme.green, "leaf.fill")
            case .hard: return (Color(hex: "#F2A516"), "flame.fill")
            case .veryHard: return (Theme.red, "flame.fill")
            }
        }()
        let art = kind == .normal ? "ui_diff_normal" : kind == .hard ? "ui_diff_hard" : "ui_diff_very_hard"
        ZStack {
            if UIKitArt.has(art) {
                KitImage(name: art)
            } else {
                Circle().fill(color)
                Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 2)
                HStack(spacing: -4) {
                    Image(systemName: symbol)
                    if kind == .veryHard { Image(systemName: symbol) }
                }
                .font(.system(size: kind == .veryHard ? 12 : 15, weight: .heavy))
                .foregroundColor(.white)
            }
        }
        .frame(width: 40, height: 40)
        .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
    }
}

// MARK: - Hall list (tap on the hall name)

struct HallListSheet: View {
    let current: String
    let onPick: (String) -> Void
    @ObservedObject private var museum = Museum.shared

    var body: some View {
        VStack(spacing: 0) {
            Text(L("museum.halls"))
                .font(Theme.display(20))
                .foregroundColor(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(height: 52)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(museum.roomDefs, id: \.id) { def in
                            row(def).id(def.id)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
                .onAppear { proxy.scrollTo(current, anchor: .center) }
            }
        }
        .background(Theme.cream.ignoresSafeArea())
        .presentationDetents([.medium, .large])
    }

    private func row(_ def: MuseumRoomDef) -> some View {
        let open = museum.isRoomOpen(def.id)
        let st = museum.state(def.id)
        let total = max(1, def.taskCosts.count)
        return Button {
            guard open else { Haptics.shared.warning(); return }
            SoundEngine.shared.play(.click)
            onPick(def.id)
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10).fill(open ? Theme.gold : Color.black.opacity(0.15))
                    Image(systemName: open ? (st.completed ? "checkmark.seal.fill" : "building.columns.fill") : "lock.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(.white)
                }
                .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 4) {
                    Text(museum.roomTitle(def.id))
                        .font(Theme.font(16, .heavy))
                        .foregroundColor(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(open ? LF("museum.hall_progress", min(st.tasksDone, total), total)
                              : LF("museum.hall_opens_at", def.levels.lowerBound))
                        .font(Theme.font(12, .bold))
                        .foregroundColor(Theme.inkSoft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Spacer(minLength: 4)
                if def.id == current {
                    Image(systemName: "eye.fill").foregroundColor(Theme.accent)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 68)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(open ? 0.9 : 0.5)))
        }
        .buttonStyle(.plain)
    }
}
