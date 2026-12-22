//
//  MuseumView.swift
//  UI
//
//  «Мой музей» — the home screen (doc 09 1.2, 7.1; doc 10 2.2, 2.5 Б/Ж/З).
//  Home v3 (owner review, Dec 10): one illustrated hall (bg_home), two rails of equal med_* medallions,
//  the painting being restored in frame_home_big, one task panel above Play, no walking visitors.
//  (Older notes below describe the v2 layout.)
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
    @ObservedObject private var fame = MuseumFame.shared
    @ObservedObject private var showcase = Showcase.shared
    @ObservedObject private var golden = GoldenHall.shared
    @ObservedObject private var parcel = Parcel.shared
    /// "Admire the hall" mode (HallAdmire.swift): the chrome fades out, the hall stays.
    @ObservedObject private var admire = HallAdmire.shared
    private var router: AppRouter { AppRouter.shared }

    @State private var page: String = ""
    @State private var fameOpen = false
    @State private var exclaimAt: Date?
    @State private var lastTasksDone = -1
    @State private var hallList = false
    /// Top of the task panel in the home coordinate space: the hall's painting wall sits right above it.
    @State private var panelTop: CGFloat = 0
    /// Hall patch growing now (restamped when it starts playing), passed to the hall backdrop.
    @State private var reveal: MuseumReveal?
    /// "Hall open!" scene held back until the last patch's reveal has played.
    @State private var deferredRoomDone: String?
    /// "Hooray! <object>" banner of the patch being revealed (names what the stars bought).
    @State private var restored: MuseumRestoredInfo?
    /// Size of the home area (the hall photo is rendered at it).
    @State private var hallSize: CGSize = .zero

    private var tasksDoneTotal: Int { museum.rooms.reduce(0) { $0 + $1.tasksDone } }

    var body: some View {
        ZStack {
            // One calm illustrated hall behind everything (every hall, the lobby too, paints its own art over it).
            MuseumBackground(scene: "bg_home")
            rooms
            controls
                .opacity(admire.active ? 0 : 1)
                .allowsHitTesting(!admire.active)
            if let restored, !admire.active {
                MuseumRestoredBanner(info: restored)
                    .id(restored.stamp)
                    .padding(.horizontal, 24)
                    // Over the task panel, clear of the hall's centre where the patch grows.
                    .padding(.bottom, 130)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .transition(.opacity)
                    .zIndex(3)
            }
            if admire.active {
                HallAdmireOverlay(onPhoto: takeHallPhoto)
                    .transition(.opacity)
                    .zIndex(4)
            }
        }
        .background(GeometryReader { g in
            Color.clear
                .onAppear { hallSize = g.size }
                .onChange(of: g.size) { v in hallSize = v }
        })
        .coordinateSpace(name: "home")
        .onPreferenceChange(HomePanelTopKey.self) { v in
            if abs(v - panelTop) > 1 { panelTop = v }
        }
        .onAppear {
            if page.isEmpty { page = museum.currentRoom?.id ?? museum.roomDefs.first?.id ?? "" }
            lastTasksDone = tasksDoneTotal
            Analytics.screen("home")
            checkRoomDone()
            if let r = museum.lastRevealed { scheduleReveal(r) }
            badges.setHomeMovers(todayShown: todayShown, restoreReady: restoreReady)
        }
        .onDisappear {
            admire.reset()
            badges.setHomeMovers(todayShown: false, restoreReady: false)
        }
        .onChange(of: todayShown) { v in badges.setHomeMovers(todayShown: v, restoreReady: restoreReady) }
        .onChange(of: restoreReady) { v in badges.setHomeMovers(todayShown: todayShown, restoreReady: v) }
        .onChange(of: tasksDoneTotal) { n in
            // A task was performed: a newcomer enters with "!" and the sparkle (doc 09 1.2).
            if lastTasksDone >= 0 && n > lastTasksDone {
                exclaimAt = Date()
                // With a hall reveal pending the sparkle plays with the reveal, once the task screen is gone.
                if museum.lastRevealed == nil { SoundEngine.shared.play(.sparkle) }
                if n == 1 { director.logMoment("first_visitor", level: economy.maxLevel) }
            }
            lastTasksDone = n
        }
        .onChange(of: museum.lastRoomDone) { _ in checkRoomDone() }
        .onChange(of: museum.lastRevealed) { r in
            if let r { scheduleReveal(r) }
        }
        .sheet(isPresented: $hallList) {
            HallListSheet(current: page) { id in
                withAnimation(.spring(response: 0.45, dampingFraction: 0.88)) { page = id }
                hallList = false
            }
        }
    }

    /// "Take a photo" in admire mode: the current hall without the chrome, shared as an image.
    private func takeHallPhoto() {
        let def = museum.roomDefs.first { $0.id == page }
        let wallBottom: CGFloat? = panelTop > 0 ? panelTop : nil
        let hall = ZStack {
            MuseumBackground(scene: "bg_home")
            if let def {
                MuseumRoomPage(def: def, part: .backdrop)
                MuseumRoomPage(def: def, part: .content, wallBottom: wallBottom)
            }
        }
        HallPhoto.share(hallId: def?.id ?? page, hall, size: hallSize)
    }

    private func checkRoomDone() {
        guard let id = museum.lastRoomDone else { return }
        museum.lastRoomDone = nil
        // The last task of a hall: let its patch grow first, then the "Hall open!" scene.
        if museum.lastRevealed?.roomId == id || reveal?.roomId == id {
            deferredRoomDone = id
            return
        }
        router.enqueue(.roomOpened(id))
    }

    // MARK: Reveal (owner: "what changes when I buy something for stars?")

    /// Pages to the task's hall under the closing task screen, then plays the reveal once the screen is gone.
    private func scheduleReveal(_ r: MuseumReveal, attempt: Int = 0) {
        if page != r.roomId, museum.roomDefs.contains(where: { $0.id == r.roomId }) {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                page = r.roomId
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (attempt == 0 ? 0.95 : 0.3)) {
            guard museum.lastRevealed == r else { return }
            if !router.overlays.isEmpty && attempt < 12 {
                scheduleReveal(r, attempt: attempt + 1)
                return
            }
            playReveal(r)
        }
    }

    private func playReveal(_ r: MuseumReveal) {
        if let cur = reveal, cur.roomId == r.roomId, cur.index == r.index { return }   // scheduled twice
        if page != r.roomId, museum.roomDefs.contains(where: { $0.id == r.roomId }) { page = r.roomId }
        let playing = MuseumReveal(roomId: r.roomId, index: r.index, total: r.total, at: Date())
        reveal = playing
        // Un-hide the patch only after the stage has set it to radius 0 (no one-frame flash of the full patch).
        DispatchQueue.main.async {
            if museum.lastRevealed == r { museum.lastRevealed = nil }
        }
        SoundEngine.shared.play(.sparkle)
        Haptics.shared.success()
        let st = museum.state(r.roomId)
        let total = max(1, r.total)
        let done = st.completed ? total : min(st.tasksDone, total)
        let progress = "\(museum.roomTitle(r.roomId)): \(LF("museum.hall_progress", done, total))"
        if let task = museum.tasks(roomId: r.roomId).first(where: { $0.index == r.index }) {
            // Name the restored object in a big ribbon banner instead of a plain toast.
            let info = MuseumRestoredInfo(title: museum.taskTitle(task), template: task.template, progress: progress, stamp: Date())
            withAnimation(.easeOut(duration: 0.2)) { restored = info }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) {
                if restored == info { withAnimation(.easeIn(duration: 0.3)) { restored = nil } }
            }
        } else {
            router.showToast(progress)
        }
        let held = deferredRoomDone
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            if reveal == playing { reveal = nil }
            if let id = held ?? deferredRoomDone {
                deferredRoomDone = nil
                router.enqueue(.roomOpened(id))
            }
        }
    }

    // MARK: Rooms

    /// Own pager instead of a paged TabView (build 49: the UIPageViewController did not clip its pages, so the
    /// next hall's "Levels 21-24" slots and its scaffolding plate bled over the medallion rail and the frame).
    /// Only the current page and its two neighbours exist; each is clipped to its own width, and a swipe
    /// follows the finger, then settles with a spring (no snap).
    private var rooms: some View {
        // Own view with its own drag state: a drag tick re-renders only the pager, not the whole home
        // (Igor: the hall swipe stuttered while every finger move rebuilt the panels, rails and HUD).
        HallPager(page: $page, exclaimAt: exclaimAt, reveal: reveal, panelTop: panelTop)
    }

    // MARK: Controls (home v3: two equal medallion rails, the framed painting, one task panel, Play)

    private var controls: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                roomTitle
                HallAdmireButton(hall: page)
            }
            .padding(.top, 6)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            // Rails top-aligned on one grid: every slot is the same medallion size and spacing.
            HStack(alignment: .top, spacing: 0) {
                // TopFitColumn (CompactFit.swift): on the SE the rails were taller than the row and pushed the
                // hall title under the top bar (review round 12); they now shrink from the top instead.
                TopFitColumn {
                    VStack(spacing: HomeLayout.railSpacing) {
                        todaySlot
                        eventSlot
                        fameSlot
                        dreamSlot
                    }
                }
                .frame(width: HomeLayout.railWidth)
                ZStack {
                    if isLobbyPage {
                        HomeFeaturedFrame()
                            .padding(.horizontal, 4)
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                TopFitColumn {
                    VStack(spacing: HomeLayout.railSpacing) {
                        offerSlot
                        piggySlot
                        parcelSlot
                        goldenSlot
                        GreenhouseSlot()   // «Теплица» (GreenhouseParts.swift)
                    }
                }
                .frame(width: HomeLayout.railWidth)
            }
            .padding(.horizontal, 6)
            .padding(.top, 6)
            .frame(maxHeight: .infinity, alignment: .top)
            .animation(.easeInOut(duration: 0.25), value: isLobbyPage)
            taskPanel
                .background(GeometryReader { g in
                    Color.clear.preference(key: HomePanelTopKey.self, value: g.frame(in: .named("home")).minY)
                })
                .padding(.horizontal, 14)
                .padding(.top, 8)
            MuseumPlayButton(showsHint: false)
                // Clears the raised Museum tab socket (−22 pt + halo) and the streak chip under the plaque.
                .padding(.bottom, 44)
                .padding(.top, 10)
        }
        .sheet(isPresented: $fameOpen) { FameView().coversRewardFlight() }
    }

    private var isLobbyPage: Bool {
        let lobby = museum.roomDefs.first?.id
        return page.isEmpty || page == lobby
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
                KitArrow(direction: .down, size: 16)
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

    /// The Today medallion is on screen (`todaySlot`'s condition).
    private var todayShown: Bool { gate.isRevealed(.today) && (page.isEmpty || museum.isRoomOpen(page)) }

    /// The task panel's restore button is ready (`taskPanel`'s `can`): it pulses, so no menu button hops
    /// (`Badges.hopPlace`).
    private var restoreReady: Bool {
        guard museum.isUnlocked, !museum.introTaskPending, let task = museum.currentTask else { return false }
        return museum.canPerform(task)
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

    // The single task / progress panel above Play: "Task ★N" + star balance, and the "new bug soon" line.
    @ViewBuilder private var taskPanel: some View {
        let task: MuseumTask? = (museum.isUnlocked && !museum.introTaskPending) ? museum.currentTask : nil
        let hint = nextBugHint
        if task != nil || hint != nil {
            VStack(spacing: 4) {
                if let task {
                    let can = museum.canPerform(task)
                    Button {
                        SoundEngine.shared.play(.click)
                        Haptics.shared.tap()
                        router.push(.museumTask(task.id))
                        badges.markVisited(.museumTask)
                    } label: {
                        HStack(spacing: 8) {
                            // Review round 8: name what the stars buy (painted item + the task's own title), not
                            // just "Task ★10".
                            HStack(spacing: 6) {
                                MuseumTaskThumb(template: task.template, size: 30)
                                Text(Museum.shared.taskTitle(task))
                                    .font(Theme.font(14, .heavy))
                                    .lineLimit(2)
                                    .minimumScaleFactor(0.7)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                HStack(spacing: 2) {
                                    KitStar(kind: .gold, size: 16)
                                    Text("\(task.stars)").monospacedDigit()
                                }
                                .font(Theme.font(15, .heavy))
                                .fixedSize()
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.black.opacity(can ? 0.12 : 0.25)))
                            }
                            .foregroundColor(can ? Theme.ink : .white)
                            .padding(.leading, 6)
                            .padding(.trailing, 8)
                            .frame(minHeight: 40)
                            .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(can ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.white.opacity(0.18))))
                            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(Theme.goldDark.opacity(can ? 1 : 0.5), lineWidth: 1.2))
                            .juicePulse(can, amount: 0.04, period: 1.0)
                            Spacer(minLength: 4)
                            HStack(spacing: 3) {
                                KitStar(kind: .gold, size: 16)
                                Text("\(museum.stars)").monospacedDigit()
                            }
                            .font(Theme.font(15, .heavy))
                            .foregroundColor(.white)
                            .fixedSize()
                            .accessibilityLabel(Text(LF("museum.stars_balance", museum.stars)))
                            KitArrow(direction: .right, size: 15)
                                .foregroundColor(Theme.goldLight)
                        }
                    }
                    .buttonStyle(.plain)
                    .overlay(alignment: .trailing) {
                        // Hand pointer for the first two tasks (the only hint on screen, doc 10 1.1).
                        if can && tasksDoneTotal < 2 { HandPointer().offset(x: -40, y: 18).allowsHitTesting(false) }
                    }
                    .accessibilityLabel(Text(LF("museum.task_a11y", Museum.shared.taskTitle(task), task.stars)))
                }
                if let hint, let sp = Species(rawValue: hint.species) {
                    HStack(spacing: 6) {
                        BugShape(species: sp, art: CardArt(shell: "#1A1210", shell2: "#1A1210", pattern: "none",
                                                           eyes: "round", accessory: "none", glow: false))
                            .frame(width: 16, height: 16)
                            .opacity(0.8)
                        Text(L("museum.next_bug"))
                            .font(Theme.font(12, .heavy))
                            .foregroundColor(Theme.goldLight)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: 360)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black.opacity(0.55)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 1.5))
            .overlay(alignment: .topTrailing) { BadgeMark(value: homeBadge(.museumTask)).offset(x: 6, y: -6) }
        }
    }

    private var nextBugHint: (level: Int, species: String)? {
        let level = min(economy.maxLevel, max(1, LevelStore.shared.count))
        guard let h = director.nextBugHint, h.level == level + 1 else { return nil }
        return (h.level, h.species)
    }

    // Event slot: one medallion, the most urgent active event (tutorial race > race > pass > masterpiece > others).
    @ViewBuilder private var eventSlot: some View {
        if gate.isRevealed(.events) {
            if let race = events.tutorialRaceStartsAt, events.tutorialRace == nil || events.tutorialRaceReady {
                HomeMedallion(art: EventArt.medallionName(LiveEventType.race) ?? "med_events", symbol: "flag.checkered",
                              caption: events.tutorialRaceReady ? L("race.ready_short") : LiveEventType.race.title,
                              timerBadgeUntil: events.tutorialRaceReady ? nil : race,
                              badge: events.tutorialRaceReady && HomeBadgeBudget.allows(.eventSlot) ? .count(1) : .none,
                              wobble: events.tutorialRaceReady && badges.hopPlace() == nil) {
                    if events.tutorialRaceReady { events.startTutorialRace() }
                    router.homeTab = .events
                }
            } else if let e = urgentEvent {
                let kind = e.kind ?? .race
                // Review round 9: the caption names the event, the time left is a badge on the rim.
                HomeMedallion(art: EventArt.medallionName(e) ?? "med_events", symbol: kind.symbolName, caption: kind.shortTitle,
                              // Ticks in its own leaf timeline (was frozen between the 30 s LiveEvents refreshes,
                              // so "12:34" in the last hour stood still); local clock + trusted time left.
                              timerBadgeUntil: events.displayEnd(e),
                              badge: events.progress(for: e).seen || !HomeBadgeBudget.allows(.eventSlot) ? .none : .count(1)) {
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

    // "Today"
    @ViewBuilder private var todaySlot: some View {
        // Not on a locked hall: the button sat on top of the "Levels 49-52" slot under the scaffolding.
        if gate.isRevealed(.today), page.isEmpty || museum.isRoomOpen(page) {
            let b = homeBadge(.today)
            // Update 1.1: hops (instead of wobbling) when it is the home screen's most important claimable button.
            let hop = badges.hopPlace() == .today
            HomeMedallion(art: "med_today", symbol: "calendar", caption: L("today.title"), badge: b,
                          wobble: b != .none && badges.hopPlace() == nil, hop: hop) {
                badges.markVisited(.today)
                router.push(.today)
            }
        }
    }

    // Museum Fame: level number as the caption, "!" when a reward waits.
    @ViewBuilder private var fameSlot: some View {
        if museum.isUnlocked {
            HomeMedallion(art: "med_fame", symbol: "star.circle.fill", caption: L("home.short.fame"),
                          badge: fame.hasClaimable && HomeBadgeBudget.allows(.fame) ? .count(1) : .none,
                          counter: LF("gh.locked_short", fame.level)) {
                fameOpen = true
                Analytics.log(name: "fame_open", params: ["fame_level": fame.level])
                Analytics.screen("fame")
            }
            .accessibilityLabel(Text(LF("fame.badge_a11y", fame.level)))
        }
    }

    // "Dream": the dream outfit with its ETA, or the "Dream?" invitation.
    @ViewBuilder private var dreamSlot: some View {
        if let dream = showcase.dream, SkinCatalog.skin(dream.id) != nil {
            HomeMedallion(art: "med_dream", symbol: "sparkles",
                          caption: showcase.etaDays(dream).map { LF("showcase.eta_days", $0) } ?? L("home.short.dream")) {
                router.push(.showcaseItem(dream.id))
            }
        } else if gate.isRevealed(.skins) || economy.maxLevel >= 8 {
            HomeMedallion(art: "med_dream", symbol: "sparkles", caption: L("home.short.dream")) {
                router.showToast(L("museum.dream_tip"))
                if gate.isRevealed(.skins) {
                    router.collectionsSegment = .outfits
                    router.homeTab = .collections
                }
            }
        }
    }

    // Offer slot: only with an active personal offer (never in session 1).
    @ViewBuilder private var offerSlot: some View {
        if !director.isFirstSession, let offer = activeOffer {
            HomeMedallion(art: "med_shop", symbol: "gift.fill", caption: L("home.offer"), wobble: badges.hopPlace() == nil) {
                router.push(.offer(offer))
            }
        }
    }

    // Cash desk ("Piggy bank"): 1 coin per visitor per hour, capped per day (from level 20).
    @ViewBuilder private var piggySlot: some View {
        if museum.cashUnlocked {
            HomeMedallion(art: "med_piggy", symbol: "banknote.fill", caption: L("museum.cash"),
                          badge: museum.cash >= museum.cashCap && museum.cashCap > 0 ? .dot : .none,
                          counter: "\(museum.cash)/\(museum.cashCap)") {
                let n = museum.collectCash()
                guard n > 0 else {
                    router.showToast(LF("museum.cash_tip", museum.cashCap))
                    return
                }
                SoundEngine.shared.play(.coin)
                Haptics.shared.light()
                router.showToast(LF("museum.cash_collected", n))
            }
            .accessibilityLabel(Text(L("museum.cash")))
            .accessibilityHint(Text(LF("museum.cash_tip", museum.cashCap)))
        }
    }

    // Parcel for the museum: timer while waiting, wobble + badge when ready.
    @ViewBuilder private var parcelSlot: some View {
        switch parcel.state {
        case .none, .claimed:
            EmptyView()
        case .waiting(let readyAt):
            HomeMedallion(art: "med_chest", symbol: "shippingbox.fill", caption: nil, timerUntil: readyAt) {
                router.showToast(L("onb.toast.parcel"))
            }
            .accessibilityLabel(Text(L("parcel.title")))
        case .ready:
            HomeMedallion(art: "med_chest", symbol: "shippingbox.fill", caption: L("home.short.parcel"), badge: .count(1),
                          wobble: badges.hopPlace() == nil) {
                guard let r = parcel.claim() else { return }
                SoundEngine.shared.play(.packOpen)
                Haptics.shared.success()
                router.showToast(LF("parcel.claimed", r.coins))
                if r.packs.values.reduce(0, +) > 0 { router.push(.packOpen) }
            }
            .accessibilityLabel(Text(L("parcel.title")))
        }
    }

    // Golden Hall: progress "N/12" while locked, its name once open.
    @ViewBuilder private var goldenSlot: some View {
        if gate.isRevealed(.goldenHallTeaser) || golden.isTeaserVisible {
            HomeMedallion(art: "med_album", symbol: "building.columns.fill",
                          caption: L("golden.title_short"),
                          counter: golden.isUnlocked ? nil : "\(golden.progress.have)/\(golden.progress.need)") {
                router.push(golden.isUnlocked ? .goldenHall : .goldenDoors)
            }
            .accessibilityLabel(Text(L("golden.title")))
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

    /// The "new bug soon" line; home shows it inside the task panel instead.
    var showsHint: Bool = true

    private var level: Int { min(economy.maxLevel, max(1, LevelStore.shared.count)) }

    var body: some View {
        let boss = economy.isBossLevel(level)
        // One tier for home and the level-start popup (GameCore/LevelDifficulty.swift; round 12 the two disagreed).
        let tier = LevelDifficulty.of(level: level)
        let hard = tier == .hard
        VStack(spacing: 4) {
            if showsHint, let hint = director.nextBugHint, hint.level == level + 1, let sp = Species(rawValue: hint.species) {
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
                            DifficultyBadge(kind: tier == .veryHard ? .veryHard : (hard ? .hard : .normal))
                            VStack(spacing: 0) {
                                Text(LF("museum.play", level))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                                Text(L(tier == .veryHard ? (tier.longKey ?? tier.shortKey) : tier.shortKey))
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
                                          : (boss ? Theme.redDark : (tier == .veryHard ? Theme.veryHardLabel
                                             : (hard ? Theme.hardLabel : Color.clear))), lineWidth: 4)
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
                                    PaintedGlyph(systemName: "flame.fill")
                                }
                                Text(LF("win.streak", st)).lineLimit(1).fixedSize()
                            }
                            .font(Theme.font(12, .heavy))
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
        // One flattened layer under one shadow (build 103 lag on home): without it the radius-8 shadow was drawn
        // for every piece of the plaque (sliced art, labels, badge, streak chip) and recomposited on every frame
        // the hall behind it animates.
        .compositingGroup()
        .shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 4)
    }
}

/// Animated hand pointer (one hint at a time). Static with Reduce Motion.
struct HandPointer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tap = false

    var body: some View {
        PaintedGlyph(systemName: "hand.point.up.left.fill")
            .font(.system(size: 34, weight: .bold))
            .shadow(color: .black.opacity(0.6), radius: 3, x: 0, y: 2)
            .rotationEffect(.degrees(-20))
            .offset(x: tap ? -6 : 0, y: tap ? -6 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .decorLoop(start: {
                withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { tap = true }
            }, stop: { tap = false })
    }
}

// MARK: - Room page

struct MuseumRoomPage: View {
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.decorFPSScale) private var decorFPSScale
    enum Part { case all, backdrop, content }
    let def: MuseumRoomDef
    var exclaimAt: Date?
    var part: Part = .all
    /// Height (page coordinates) where the task panel starts; the painting wall is bottom-aligned just above it.
    var wallBottom: CGFloat? = nil
    /// Hall patch growing now (home plays it after a task); only this hall's reveal animates.
    var reveal: MuseumReveal? = nil
    @ObservedObject private var museum = Museum.shared
    @ObservedObject private var showcase = Showcase.shared
    @ObservedObject private var economy = Economy.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isLobby: Bool { def.id == museum.roomDefs.first?.id }
    private var open: Bool { museum.isRoomOpen(def.id) }
    private var hasHallArt: Bool { UIKitArt.has("hall_\(def.id)_dusty") && UIKitArt.has("hall_\(def.id)_restored") }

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
                // The lobby is the home hall: its painted hall (hall_lobby_*) restores patch by patch like every
                // other hall, with the framed painting in the home controls; bg_home stays behind as the backdrop
                // and only shows through when the lobby has no hall art.
                if part != .content && !(isLobby && UIKitArt.has("bg_home") && !hasHallArt) {
                    stage
                }
                if part != .backdrop && !open {
                    // Scaffold bars under the slots, so they never cut through the "Levels 21-24" labels.
                    ScaffoldingOverlay(startsAtLevel: nil)
                }
                // No visitors walking over home any more (owner feedback: "bugs just run around").
                if part != .backdrop && !isLobby {
                    wall(size: geo.size)
                }
                if part != .backdrop && !open {
                    ScaffoldingPlaque(startsAtLevel: def.levels.lowerBound)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .zIndex(2)
                }
            }
        }
    }

    /// Painted hall (art 113-143): the dusty room turns into the restored one patch by patch, one patch per
    /// task (HallRevealStage; was a global 1/8 cross-fade nobody could see). The code-drawn decor is only the
    /// fallback when the art is missing.
    @ViewBuilder private var stage: some View {
        if let dusty = UIKitArt.image("hall_\(def.id)_dusty"), let clean = UIKitArt.image("hall_\(def.id)_restored") {
            let total = max(1, museum.tasks(roomId: def.id).count)
            let st = museum.state(def.id)
            let pending = museum.lastRevealed.flatMap { $0.roomId == def.id ? $0.index : nil }
            let stageReveal: MuseumReveal? = reveal?.roomId == def.id ? reveal : nil
            let objectArt: String? = stageReveal.flatMap { (r: MuseumReveal) -> String? in
                museum.tasks(roomId: def.id).first(where: { $0.index == r.index })
                    .flatMap { DecorPainter.artName(template: $0.template) }
            }
            GeometryReader { g in
                // Review round 8: the stage reaches up to the screen top (under the top bar and the status bar,
                // the home clips are open at the top), so there is no black band above the HUD.
                let over = min(240, max(0, g.frame(in: .global).minY))
                HallRevealStage(dusty: dusty, clean: clean, total: total, done: min(max(0, st.tasksDone), total),
                                completed: st.completed, hiddenIndex: pending,
                                reveal: stageReveal, objectArt: objectArt, paid: museum.paidDecor(roomId: def.id))
                .frame(width: g.size.width, height: g.size.height + over)
                .clipped()
                .overlay(LinearGradient(colors: [Color.black.opacity(0.45), .clear, .clear, Color.black.opacity(0.45)],
                                        startPoint: .top, endPoint: .bottom))
                .offset(y: -over)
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
        return TimelineView(.animation(minimumInterval: 1.0 / (10 * decorFPSScale), paused: reduceMotion || !decor.contains(where: { $0.2 }) || decorPaused || scenePhase != .active)) { tl in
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
        // 3 columns between the two medallion rails.
        let cols = 3
        let side = HomeLayout.railWidth + 12
        // Clamped: a zero-width first layout pass made this negative (invalid frame size).
        let frame = max(24, min(64, (size.width - side * 2) / CGFloat(cols) - 18))
        let low = (wallBottom ?? 0) > 260
        // Round 14: one glint per screen, on the first gold / legendary frame of the wall.
        let glintAt = slots.firstIndex { $0.done && (museum.frameTier(paintingId: $0.painting.id) == .gold
                                                      || showcase.frame(for: $0.painting.id) != nil) }
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: cols), spacing: 14) {
            ForEach(Array(slots.enumerated()), id: \.offset) { index, slot in
                if slot.done {
                    Button {
                        SoundEngine.shared.play(.click)
                        AppRouter.shared.push(.paintingDetail(slot.painting.id))
                    } label: {
                        MuseumFrame(painting: slot.painting, tier: museum.frameTier(paintingId: slot.painting.id),
                                    legendaryFrame: showcase.frame(for: slot.painting.id), size: frame,
                                    glint: index == glintAt)
                    }
                    .buttonStyle(.plain)
                } else {
                    FrameSilhouette(firstLevel: slot.firstLevel, size: frame)
                }
            }
        }
        .padding(.horizontal, side)
        // Owner (build 66): the paintings hung too high; they now sit right above the task panel.
        .padding(.top, low ? 0 : 60)
        .padding(.bottom, 14)
        .frame(width: size.width, height: low ? (wallBottom ?? size.height) : size.height,
               alignment: low ? Alignment.bottom : Alignment.top)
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

/// A painting still to come "Levels 41-44": a gilded frame under a tied cloth (audit Dec 11 #1: was a black square).
struct FrameSilhouette: View {
    let firstLevel: Int
    var size: CGFloat = 64

    var body: some View {
        DrapedFrameSlot(side: size * 1.16)
            .overlay(alignment: .bottom) {
                Text(LF("museum.frame_levels", firstLevel, firstLevel + 3))
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.6), radius: 1.5)
                    .minimumScaleFactor(0.7)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.black.opacity(0.55)))
                    .padding(3)
            }
    }
}

// MARK: - Home layout

/// Shared metrics of the home screen: one medallion size, one spacing, so both rails line up on a grid.
struct HomePanelTopKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

enum HomeLayout {
    /// iPhone SE class (667 pt tall): smaller medallions so a five-slot rail fits without being scaled under
    /// the 12 pt text minimum (review round 12: TopFitColumn squeezed captions to ~8 pt).
    static let compact: Bool = UIScreen.main.bounds.height < 700
    static let medallion: CGFloat = compact ? 40 : 52
    static let railWidth: CGFloat = 68
    static let railSpacing: CGFloat = compact ? 3 : 6
    /// Caption / rim-badge font: slightly larger on compact, so the rail's worst shrink (0.9) stays >= 12 pt.
    static let captionSize: CGFloat = compact ? 13.5 : 12
}

/// Round gold-rimmed medallion button (UIArt med_*): same size everywhere, a badge on the rim and one short
/// caption under it (shrinks, never wraps, so long labels in any language stay inside the rail).
struct HomeMedallion: View {
    let art: String
    /// SF symbol on a gold disc when the medallion PNG is missing.
    let symbol: String
    var caption: String?
    var timerUntil: Date? = nil
    /// Time left ("4d 08h") as a small badge on the medallion's lower rim, so the caption can name the event.
    var timerBadge: String? = nil
    /// Same badge, counting down by itself (a 1 s leaf timeline, so the home body is not re-rendered for it).
    var timerBadgeUntil: Date? = nil
    var badge: BadgeValue = .none
    var wobble: Bool = false
    /// Update 1.1: a small bounce every ~4 s (the most important claimable button only, `Badges.hopPlace`).
    var hop: Bool = false
    /// Short counter ("12/50", "9/12") drawn as a gold badge on the medallion's top-right rim, inside the rail,
    /// so it never lies on the caption of the medallion above (review round 12).
    var counter: String? = nil
    let action: () -> Void

    var body: some View {
        Button {
            SoundEngine.shared.play(.click)
            Haptics.shared.tap()
            action()
        } label: {
            VStack(spacing: 1) {
                Group {
                    if UIKitArt.has(art) {
                        KitImage(name: art)
                    } else {
                        PaintedGlyph(systemName: symbol)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Circle().fill(Theme.goldGradient))
                            .overlay(Circle().strokeBorder(Theme.goldDark, lineWidth: 2))
                    }
                }
                .frame(width: HomeLayout.medallion, height: HomeLayout.medallion)
                .shadow(color: .black.opacity(0.35), radius: 2, y: 2)
                .overlay(alignment: .topTrailing) {
                    if let rim = rimCounter {
                        // Counters ("4/12", "120/500") sit on the medallion's top-right rim like a badge, inside the
                        // medallion's own height (no overhang onto the slot above).
                        Text(rim)
                            .font(Theme.display(HomeLayout.captionSize))
                            .monospacedDigit()
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 5)
                            .frame(height: 18)
                            .background(Capsule().fill(Theme.goldDark))
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.9), lineWidth: 1.2))
                            .offset(x: 8, y: 0)
                    } else {
                        BadgeMark(value: badge).offset(x: 3, y: 0)
                    }
                }
                .overlay(alignment: .topLeading) {
                    if rimCounter != nil {
                        BadgeMark(value: badge).offset(x: -3, y: 0)
                    }
                }
                .overlay(alignment: .bottom) {
                    if hasTimerBadge {
                        HStack(spacing: 2) {
                            if UIKitArt.has("ui_badge_clock") {
                                KitImage(name: "ui_badge_clock").frame(width: 13, height: 13)
                            }
                            // Compact form ("4д", "37ч", "12:34") on a fixed width (widest form laid out hidden):
                            // "4д 00ч" did not fit the 68 pt rail and ended in "4д 0…" (review round 10).
                            let tpl = TimeFormat.compactTemplates
                            ZStack {
                                Text(tpl[0]).hidden().accessibilityHidden(true)
                                Text(tpl[1]).hidden().accessibilityHidden(true)
                                Text(tpl[2]).hidden().accessibilityHidden(true)
                                if let until = timerBadgeUntil {
                                    TimelineView(.periodic(from: .now, by: 1)) { tl in
                                        Text(TimeFormat.compact(Int(max(0, until.timeIntervalSince(tl.date)))))
                                    }
                                } else {
                                    Text(timerBadge ?? "")
                                }
                            }
                            .font(Theme.display(HomeLayout.captionSize))
                            .monospacedDigit()
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .fixedSize()
                        }
                        .padding(.horizontal, 5)
                        .frame(height: 18)
                        .background(Capsule().fill(Color(hex: "#7E1C14")))
                        .overlay(Capsule().strokeBorder(Theme.goldLight.opacity(0.9), lineWidth: 1.2))
                        .frame(maxWidth: HomeLayout.railWidth)
                        .fixedSize(horizontal: false, vertical: true)
                        .offset(y: 7)
                    }
                }
                .juiceWobble(wobble && !hop)
                .menuHop(hop)
                if !isCounter, timerUntil != nil || !(caption ?? "").isEmpty {
                    captionView
                    // Review round 8/12: 12 pt minimum; captions are short words, a longer one takes two lines,
                    // never "…" and never scaled under 12 pt.
                    .font(Theme.font(HomeLayout.captionSize, .heavy))
                    .foregroundColor(Theme.goldLight)
                    // An event name ("Laboratorio del restauratore") may take a third line rather than "…".
                    .lineLimit(hasTimerBadge ? 3 : 2)
                    .minimumScaleFactor(0.95)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    // The pill hugs its text (centred under the medallion).
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.black.opacity(0.55)))
                    .frame(maxWidth: HomeLayout.railWidth)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, hasTimerBadge ? 8 : 0)
                }
            }
            .frame(width: HomeLayout.railWidth)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var hasTimerBadge: Bool { timerBadge != nil || timerBadgeUntil != nil }

    /// The rim counter: the explicit `counter`, or a caption that is a pure counter.
    private var rimCounter: String? {
        if let counter, !counter.isEmpty { return counter }
        return isCounter ? caption : nil
    }

    /// A pure counter caption ("4/12"): digits and separators only, no timer.
    private var isCounter: Bool {
        guard timerUntil == nil, let c = caption, !c.isEmpty else { return false }
        return c.allSatisfy { $0.isNumber || "/ ×x+".contains($0) } && c.contains(where: { $0.isNumber })
    }

    @ViewBuilder private var captionView: some View {
        if let timerUntil {
            TimerLabel(until: timerUntil, font: Theme.font(12, .heavy), color: Theme.goldLight, systemImage: nil)
        } else {
            Text(caption ?? "")
        }
    }
}

/// The painting being restored, in the big gold frame (UIArt frame_home_big; the opening measured from its
/// alpha channel: 17.6-82.3 % x, 20.6-79.3 % y). Before the intro task the frame is empty with a hand: a tap
/// floats the first painting in, stamp + sparks, then `performIntro()`.
struct HomeFeaturedFrame: View {
    @ObservedObject private var museum = Museum.shared
    @ObservedObject private var economy = Economy.shared
    private var router: AppRouter { AppRouter.shared }

    @State private var floatIn = false
    @State private var hung = false
    @State private var stampBurst = 0

    private static let aspect: CGFloat = 870.0 / 739.0
    private static let opening = CGRect(x: 0.17, y: 0.195, width: 0.66, height: 0.605)

    /// Painting of the current level (with its cleaned fragments); after the last level, the last completed one.
    private var current: (painting: Painting, revealed: Set<Int>, complete: Bool)? {
        let count = LevelStore.shared.count
        if count > 0, economy.maxLevel <= count {
            let p = PaintingStore.shared.painting(id: LevelStore.shared.level(economy.maxLevel).paintingId)
            let done = economy.isPaintingComplete(p.id)
            return (p, done ? Set(0..<4) : Set(economy.fragmentsDone(paintingId: p.id)), done)
        }
        if let id = museum.featuredPaintingId {
            return (PaintingStore.shared.painting(id: id), Set(0..<4), true)
        }
        return nil
    }

    var body: some View {
        GeometryReader { geo in
            let w = min(geo.size.width, geo.size.height * Self.aspect)
            let h = w / Self.aspect
            content(width: w, height: h)
                .frame(width: w, height: h)
                .position(x: geo.size.width / 2, y: min(geo.size.height / 2, h / 2 + geo.size.height * 0.08))
        }
    }

    @ViewBuilder private func content(width w: CGFloat, height h: CGFloat) -> some View {
        let o = Self.opening
        let inner = CGSize(width: w * o.width, height: h * o.height)
        let innerCenter = CGPoint(x: w * (o.midX), y: h * (o.midY))
        if museum.introTaskPending {
            Button {
                performIntro()
            } label: {
                ZStack {
                    Rectangle().fill(Color.black.opacity(0.4))
                        .frame(width: inner.width, height: inner.height)
                        .position(innerCenter)
                    if hung, let id = museum.featuredPaintingId ?? PaintingStore.shared.paintings.first?.id {
                        paintingView(PaintingStore.shared.painting(id: id), revealed: Set(0..<4), size: inner)
                            .position(innerCenter)
                            .offset(y: floatIn ? 0 : h * 1.2)
                    }
                    frameArt
                    if !hung { HandPointer().position(x: innerCenter.x + 20, y: innerCenter.y + 20) }
                }
                .overlay(SparkBurst(trigger: stampBurst, count: 18, color: Theme.goldLight, speed: 170))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L("museum.intro_a11y")))
        } else if let cur = current {
            let framed = ZStack {
                paintingView(cur.painting, revealed: cur.revealed, size: inner)
                    .position(innerCenter)
                frameArt
                if !cur.complete {
                    // Restoration progress on its own brass plate under the frame (review round 9: the number sat
                    // on the frame's carved ornament).
                    HomeBrassPlate(text: "\(cur.revealed.count)/4", height: max(22, h * 0.085))
                        .position(x: w * 0.5, y: h + max(11, h * 0.0425) + 2)
                }
            }
            if cur.complete {
                Button {
                    SoundEngine.shared.play(.click)
                    router.push(.paintingDetail(cur.painting.id))
                } label: { framed }
                .buttonStyle(.plain)
            } else {
                framed.allowsHitTesting(false)
            }
        } else {
            frameArt
        }
    }

    /// The painting filling the opening (review round 8: the fitted painting left black bands in the frame); the
    /// fragments still to restore are the same picture in colour under grime and scaffolding (HomeGrimyPainting).
    private func paintingView(_ p: Painting, revealed: Set<Int>, size: CGSize) -> some View {
        HomeGrimyPainting(painting: p, revealed: revealed, size: CGSize(width: max(0, size.width), height: max(0, size.height)),
                          next: nextFragment(of: p))
    }

    /// The fragment of `p` the next level restores (nil when the next level is another painting's).
    private func nextFragment(of p: Painting) -> Int? {
        let count = LevelStore.shared.count
        guard count > 0, economy.maxLevel <= count else { return nil }
        let lv = LevelStore.shared.level(economy.maxLevel)
        return lv.paintingId == p.id ? lv.fragment : nil
    }

    @ViewBuilder private var frameArt: some View {
        if UIKitArt.has("frame_home_big") {
            KitImage(name: "frame_home_big")
                .shadow(color: .black.opacity(0.45), radius: 8, y: 5)
                .allowsHitTesting(false)
        } else {
            Rectangle()
                .strokeBorder(Theme.goldFrameGradient, lineWidth: 10)
                .allowsHitTesting(false)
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

    var body: some View {
        if let art = ShowcaseArt.pedestal(pedestalId) {
            KitImage(name: art).accessibilityHidden(true)
        } else {
            codePedestal
        }
    }

    /// Stand-in for a pedestal without painted art. Round 14 (heat): a still picture; it was a 15 fps timeline
    /// (cloud bob, crystal rays) with no scenePhase / on-screen pause. Painted art (`ShowcaseArt.pedestal`)
    /// replaces it as soon as the PNG is in UIArt.
    private var codePedestal: some View {
        Canvas { ctx, size in
            let t = 0.0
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
        // Owner (build 76): the full task name truncated in the ribbon. The ribbon says "Task"; the full name is
        // the heading inside, on up to 2 lines.
        Popup(title: L("museum.task"), onClose: onClose) {
            if let t = task {
                content(t)
            }
        }
        .onAppear { Analytics.screen("museum_task") }
    }

    /// Small phones (SE): slightly smaller before/after crops so 4 finishes + Play still fit.
    private var compact: Bool { HallPatches.screenSize.height < 700 }

    private func content(_ t: MuseumTask) -> some View {
        let owned = museum.ownedVariants(t)
        let done = !owned.isEmpty
        // Not enough stars yet: the finishes are shown but greyed out and not tappable, and one clear way on: Play.
        let locked = !done && !museum.canPerform(t)
        return VStack(spacing: compact ? 8 : 10) {
            if !done {
                header(t)
                revealPreview(t)
                if locked { starProgress(t) }
            } else {
                Text(L("museum.switch_hint"))
                    .font(Theme.captionFont)
                    .foregroundColor(Theme.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: compact ? 6 : 8) {
                ForEach(museum.options(for: t).filter { $0.variant != .premium || (t.hasPremium && museum.premiumUnlocked) },
                        id: \.variant) { opt in
                    optionRow(t, opt, owned: owned.contains(opt.variant), chosen: museum.chosenVariant(t) == opt.variant,
                              locked: locked)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.creamDark.opacity(0.45)))
            if locked { playButton }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
        .overlay(SparkBurst(trigger: burst, count: 16, confetti: true))
    }

    /// The object the stars buy (painted art) and its full name; the price line while it is affordable.
    private func header(_ t: MuseumTask) -> some View {
        HStack(spacing: 10) {
            MuseumTaskThumb(template: t.template, size: compact ? 44 : 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(museum.taskTitle(t))
                    .font(Theme.heading(compact ? 18 : 20))
                    .foregroundColor(Theme.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
                if museum.canPerform(t) {
                    HStack(spacing: 5) {
                        KitStar(kind: .gold, size: 16)
                        Text(LF("museum.task_cost", t.stars, museum.stars))
                            .font(Theme.font(14, .heavy))
                            .foregroundColor(Theme.inkSoft)
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    /// Stars progress towards the task (1 / 11) as a gold bar, with the hint to play levels.
    private func starProgress(_ t: MuseumTask) -> some View {
        let have = min(museum.stars, t.stars)
        return VStack(spacing: 3) {
            HStack(spacing: 6) {
                KitStar(kind: .gold, size: 26)
                KitProgressBar(value: Double(have) / Double(max(1, t.stars)), fill: .gold, height: 24,
                               label: "\(have) / \(t.stars)")
            }
            Text(L("museum.need_stars"))
                .font(Theme.font(13, .heavy))
                .foregroundColor(Theme.inkSoft)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(LF("museum.task_cost", t.stars, museum.stars)))
    }

    private var playLevel: Int { min(economy.maxLevel, max(1, LevelStore.shared.count)) }

    /// The one primary action while the stars are short: close and start the next level.
    @ViewBuilder private var playButton: some View {
        if economy.maxLevel <= LevelStore.shared.count {
            PrimaryButton(L("common.play"), art: "ic_play", kind: .green, fullWidth: true, fontSize: 22) {
                let level = playLevel
                onClose()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { AppRouter.shared.playCampaign(level) }
            }
            .accessibilityLabel(Text(LF("museum.play", playLevel)))
        }
    }

    /// What the stars buy: that part of the hall now (dusty) -> after the task (restored), with the hall progress.
    @ViewBuilder private func revealPreview(_ t: MuseumTask) -> some View {
        if !t.isIntro, t.index >= 0, HallRevealPreview.hasArt(t.roomId) {
            let total = max(1, museum.tasks(roomId: t.roomId).count)
            let st = museum.state(t.roomId)
            VStack(spacing: 4) {
                HallBeforeAfter(roomId: t.roomId, index: t.index, total: total, side: compact ? 88 : 108)
                Text("\(museum.roomTitle(t.roomId)) · \(LF("museum.hall_progress", min(st.tasksDone, total), total))")
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(Theme.inkSoft)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
        }
    }

    private func optionRow(_ t: MuseumTask, _ opt: DecorOption, owned: Bool, chosen: Bool, locked: Bool = false) -> some View {
        // Build 93 feedback: names broke mid-word («Классик|а», «Премиу|м») and perks cut to «+30 сла…».
        // Now: thumbnail · one-line name · narrow button, perks as a full-width line of chips under the row.
        VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 10) {
            Group {
                if let decorArt = DecorPainter.artName(template: opt.template) {
                    // Painted item icon inside the variant's tier frame (wood / bronze / gold / rainbow).
                    // Frame behind (border only), the item art in front and inset inside the opening, so the
                    // frame lines never cross the bench / lamp (owner, build 49).
                    ZStack {
                        LinearGradient(colors: [Theme.creamDark, Theme.cream], startPoint: .top, endPoint: .bottom)
                        if UIKitArt.has(Self.variantArt(opt.variant)) {
                            KitImage(name: Self.variantArt(opt.variant)).padding(2)
                        }
                        KitImage(name: decorArt)
                            .padding(12)
                            .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                    }
                } else if UIKitArt.has(Self.variantArt(opt.variant)) {
                    // No per-variant decor art: show what the task places (bench, lamp, rug...) in the
                    // variant's own colours inside the tier frame, not an empty frame on a dark square.
                    ZStack {
                        LinearGradient(colors: [Theme.creamDark, Theme.cream], startPoint: .top, endPoint: .bottom)
                        PaintedGlyph(systemName: DecorPainter.symbol(DecorPainter.kind(opt.template)),
                                     art: DecorPainter.iconArt(DecorPainter.kind(opt.template)))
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
            .frame(width: compact ? 56 : 62, height: compact ? 48 : 54)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(chosen ? Theme.green : Theme.goldDark, lineWidth: chosen ? 3 : 1.5))
            VStack(alignment: .leading, spacing: 2) {
                Text(L("decor.\(opt.variant.rawValue)"))
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.ink)
                    .labelLines(L("decor.\(opt.variant.rawValue)"), 2, minScale: 0.6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // One fixed, narrow button column: "Free" used to take half the row and squeeze the names to "Класс…".
            actionButton(t, opt.variant, owned: owned, chosen: chosen)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: compact ? 92 : 104)
                // Greyed and not tappable while the stars are short (owner, build 76).
                .disabled(locked)
                .saturation(locked ? 0 : 1)
                .opacity(locked ? 0.5 : 1)
        }
        if !opt.variant.isFree {
            MuseumDecorPerks(variant: opt.variant)
        }
        }
        .accessibilityElement(children: .contain)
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
            PaintedGlyph(systemName: "checkmark.circle.fill").font(.system(size: 26)).foregroundColor(Theme.green)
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
                    PaintedGlyph(systemName: symbol)
                    if kind == .veryHard { PaintedGlyph(systemName: symbol) }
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
    @State private var pageIndex = 0

    /// Review round 8: a paged grid of painted hall cards (6 per page, page dots) instead of a scrolling list.
    private static let perPage = 6

    private var pages: [[MuseumRoomDef]] {
        let defs = museum.roomDefs
        return stride(from: 0, to: defs.count, by: Self.perPage).map { Array(defs[$0..<min(defs.count, $0 + Self.perPage)]) }
    }

    var body: some View {
        let pages = self.pages
        VStack(spacing: 6) {
            KitRibbon(title: L("museum.halls"), fontSize: 20)
                .padding(.top, 18)
            TabView(selection: $pageIndex) {
                ForEach(Array(pages.enumerated()), id: \.offset) { i, defs in
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(defs, id: \.id) { def in card(def) }
                    }
                    .padding(.horizontal, 16)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: pages.count > 1 ? .always : .never))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
        }
        .background(MuseumBackground(scene: UIKitArt.has("bg_collections") ? "bg_collections" : nil))
        .presentationDetents([.large])
        .onAppear {
            if let i = museum.roomDefs.firstIndex(where: { $0.id == current }) { pageIndex = i / Self.perPage }
        }
    }

    private func card(_ def: MuseumRoomDef) -> some View {
        let open = museum.isRoomOpen(def.id)
        let st = museum.state(def.id)
        let total = max(1, def.taskCosts.count)
        let art = UIKitArt.image("hall_\(def.id)_\(st.completed ? "restored" : "dusty")")
        let isCurrent = def.id == current
        return Button {
            guard open else { Haptics.shared.warning(); return }
            SoundEngine.shared.play(.click)
            onPick(def.id)
        } label: {
            VStack(spacing: 0) {
                ZStack {
                    if let art {
                        Image(uiImage: art).resizable().interpolation(.medium).scaledToFill()
                    } else {
                        LinearGradient(colors: [Theme.backgroundLift, Theme.backgroundDeep], startPoint: .top, endPoint: .bottom)
                    }
                    if !open {
                        Color.black.opacity(0.5)
                        if UIKitArt.has("it_icon_lock") {
                            KitImage(name: "it_icon_lock").frame(width: 34, height: 34)
                        }
                    } else if st.completed, UIKitArt.has("ui_badge_check") {
                        KitImage(name: "ui_badge_check")
                            .frame(width: 28, height: 28)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                            .padding(6)
                    }
                }
                .frame(height: 86)
                .frame(maxWidth: .infinity)
                .clipped()
                VStack(spacing: 2) {
                    // "Postimpressionismus" shrinks on one line instead of breaking mid-word.
                    Text(museum.roomTitle(def.id))
                        .font(Theme.font(14, .heavy))
                        .foregroundColor(Theme.goldLight)
                        .labelLines(museum.roomTitle(def.id))
                        .multilineTextAlignment(.center)
                    Text(open ? "\(st.completed ? total : min(st.tasksDone, total))/\(total)"
                              : LF("museum.hall_opens_at", def.levels.lowerBound))
                        .font(Theme.font(12, .heavy))
                        .monospacedDigit()
                        .foregroundColor(Theme.cream)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(LinearGradient(colors: [Color(hex: "#5A3A22"), Color(hex: "#2E1C10")], startPoint: .top, endPoint: .bottom))
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(isCurrent ? AnyShapeStyle(Theme.goldLight) : AnyShapeStyle(Theme.goldFrameGradient),
                              lineWidth: isCurrent ? 3.5 : 1.5))
            .shadow(color: isCurrent ? Theme.goldLight.opacity(0.6) : .black.opacity(0.35), radius: isCurrent ? 8 : 4, y: 2)
            .saturation(open ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(museum.roomTitle(def.id)))
        .accessibilityValue(Text(open ? LF("museum.hall_progress", min(st.tasksDone, total), total)
                                      : LF("museum.hall_opens_at", def.levels.lowerBound)))
    }
}

/// The hall pager of the museum home: painted halls cross-fade with a light parallax, the wall content slides.
struct HallPager: View {
    @Binding var page: String
    let exclaimAt: Date?
    let reveal: MuseumReveal?
    let panelTop: CGFloat
    @ObservedObject private var museum = Museum.shared
    @Environment(\.decorPaused) private var decorPaused
    /// Horizontal finger offset (0 at rest).
    @State private var dragX: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let defs = museum.roomDefs
            let w = max(1, geo.size.width)
            let idx = defs.firstIndex { $0.id == page } ?? 0
            let wallBottom: CGFloat? = panelTop > 0 ? panelTop - geo.frame(in: .named("home")).minY : nil
            // Build 66 feedback: sliding whole pages showed a hard seam between two hall paintings and the next
            // hall's frames ran over the medallion rails. Now the painted halls cross-fade with a light parallax
            // (no seam), and only the wall content slides, masked to the column between the rails with soft edges.
            let p = min(1, abs(dragX) / w)
            let toward = dragX < 0 ? idx + 1 : idx - 1
            let inset = HomeLayout.railWidth + 6
            ZStack {
                ForEach(Array(defs.enumerated()), id: \.element.id) { i, def in
                    if i == idx || (i == toward && dragX != 0) {
                        MuseumRoomPage(def: def, exclaimAt: exclaimAt, part: .backdrop, reveal: reveal)
                            .frame(width: w * 1.12, height: geo.size.height)
                            .offset(x: (CGFloat(i - idx) * w + dragX) * 0.12)
                            .frame(width: w, height: geo.size.height)
                            // Open at the top: the hall art runs on under the top bar / status bar.
                            .clipShape(OpenTopClip())
                            .opacity(i == idx ? 1 - p : p)
                    }
                }
                ZStack {
                    ForEach(Array(defs.enumerated()), id: \.element.id) { i, def in
                        if abs(i - idx) <= 1 {
                            let off = CGFloat(i - idx) * w + dragX
                            MuseumRoomPage(def: def, exclaimAt: exclaimAt, part: .content, wallBottom: wallBottom)
                                // Heat audit (Dec 11): the neighbour halls stay alive off screen (opacity 0) so a
                                // swipe can slide them in; their decor timelines only run while a finger drags.
                                .environment(\.decorPaused, decorPaused || (i != idx && dragX == 0))
                                .frame(width: w, height: geo.size.height)
                                .offset(x: off)
                                .opacity(max(0, 1 - abs(off) / w * 1.6))
                        }
                    }
                }
                .mask(
                    LinearGradient(stops: [.init(color: .clear, location: 0),
                                           .init(color: .black, location: 0.06),
                                           .init(color: .black, location: 0.94),
                                           .init(color: .clear, location: 1)],
                                   startPoint: .leading, endPoint: .trailing)
                        .padding(.horizontal, inset - 10)
                )
            }
            .frame(width: w, height: geo.size.height)
            .clipShape(OpenTopClip())
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 16)
                    .onChanged { v in
                        guard abs(v.translation.width) > abs(v.translation.height) || dragX != 0 else { return }
                        let dx = v.translation.width
                        // Rubber band past the first / last hall.
                        let atEdge = (idx == 0 && dx > 0) || (idx >= defs.count - 1 && dx < 0)
                        dragX = atEdge ? dx * 0.3 : dx
                    }
                    .onEnded { v in
                        let predicted = v.predictedEndTranslation.width
                        var target = idx
                        if dragX != 0 {
                            if predicted < -w * 0.35 || dragX < -w * 0.5 { target = min(defs.count - 1, idx + 1) }
                            if predicted > w * 0.35 || dragX > w * 0.5 { target = max(0, idx - 1) }
                        }
                        // Keep the visual position continuous while the selected page changes under the finger.
                        let carry = dragX + CGFloat(target - idx) * w
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            if target != idx, defs.indices.contains(target) { page = defs[target].id }
                            dragX = carry
                        }
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { dragX = 0 }
                    }
            )
        }
        .onAppear { prewarmNeighbours() }
        .onChange(of: page) { _ in prewarmNeighbours() }
    }

    /// Decodes the halls on both sides off the main thread, so the first frame of a swipe never waits on a PNG.
    private func prewarmNeighbours() {
        let defs = museum.roomDefs
        guard let idx = defs.firstIndex(where: { $0.id == page }) else { return }
        let ids = [idx - 1, idx + 1].filter { defs.indices.contains($0) }.map { defs[$0].id }
        DispatchQueue.global(qos: .utility).async {
            for id in ids {
                _ = UIKitArt.image("hall_\(id)_dusty")
                _ = UIKitArt.image("hall_\(id)_restored")
            }
        }
    }
}
