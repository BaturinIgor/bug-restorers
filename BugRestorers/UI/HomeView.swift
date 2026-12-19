//
//  HomeView.swift
//  UI
//
//  Home shell (v2, doc 09 7.1): top bar (from level 3), the tab content and the bottom tab bar with
//  5 tabs (TF49 order: Shop, Collections, Museum = home in the centre and biggest, Events, Rating) that appear
//  by FeatureGate and "fly in" the first time. The level map ("Path") is no longer home: `LevelMapScreen` opens it from the museum's Play button.
//  The map itself (MapView below) is the round-3 winding path of level nodes; boss nodes get a dark red ring.
//

import SwiftUI

struct HomeView: View {
    @ObservedObject private var router = AppRouter.shared
    @ObservedObject private var economy = Economy.shared
    @ObservedObject private var gate = FeatureGate.shared
    @ObservedObject private var badges = Badges.shared
    @ObservedObject private var album = Album.shared
    /// "Admire the hall" (HallAdmire.swift): the top bar and the tab bar step aside on the museum tab.
    @ObservedObject private var admire = HallAdmire.shared
    @State private var flying: Set<HomeTab> = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var visibleTabs: [HomeTab] {
        HomeTab.allCases.filter { t in t.feature.map { gate.isRevealed($0) } ?? true }
    }

    var body: some View {
        VStack(spacing: 0) {
            if gate.isRevealed(.topBar) {
                TopBar(onCoinsTap: { router.openShop(source: "topbar") },
                       onLivesTap: { router.push(.livesEmpty(nil)) },
                       onSettingsTap: { router.push(.settings) },
                       onGemsTap: { router.openShop(source: "topbar_gems") },
                       onVIPTap: { router.openShop(source: "vip") })
                    // Admire mode: kept in the layout (the hall does not jump) but slid up and faded out.
                    .offset(y: admiring ? -60 : 0)
                    .opacity(admiring ? 0 : 1)
                    .allowsHitTesting(!admiring)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            // The tab content gets exactly the space left above the bar: a room background that wants to be
            // taller than the screen is clipped instead of pushing the tab bar (and its labels) off screen.
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(
                    ZStack {
                        switch router.homeTab {
                        case .museum: MuseumView()
                        case .collections: CollectionsView()
                        case .events: EventsView()
                        case .shop: ShopView(source: "tab", onClose: nil)
                        case .rating: RatingView()
                        }
                    }
                    // The raised Museum tab button overhangs the content by ~24 pt: reserve that strip on every
                    // tab except the museum hall (Igor: it covered "Restore purchases", "Hide photo"...).
                    // A safe-area inset, so backgrounds that ignore the safe area still run under the bar.
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        if router.homeTab != .museum && visibleTabs.count > 1 {
                            Color.clear.frame(height: 24).allowsHitTesting(false)
                        }
                    }
                )
                // Clipped at the sides and the bottom; on the museum tab open at the top so the painted hall runs on
                // under the top bar and the status bar (review round 8: black band above the HUD). Drawn below the
                // top bar (zIndex) so the counters stay on top.
                .clipShape(OpenTopClip(open: router.homeTab == .museum))
                .zIndex(-1)

            if visibleTabs.count > 1 && !admiring {
                tabBar
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onAppear {
            Analytics.screen("home")
            announceTabs()
            router.homeAutoPopups()
        }
        .onChange(of: economy.maxLevel) { _ in announceTabs() }
        .onChange(of: router.homeTab) { tab in
            if tab != .museum { admire.reset() }
            switch tab {
            case .museum: Analytics.screen("home")
            case .collections:
                Analytics.screen("collection")
                Analytics.log(.collectionOpen(tab: router.collectionsSegment.rawValue))
                badges.markVisited(.collections)
            case .events:
                Analytics.screen("events")
                badges.markVisited(.events)
            case .shop:
                Analytics.screen("shop")
                Analytics.log(.shopOpen(source: "tab"))
                badges.markVisited(.shop)
            case .rating:
                Analytics.screen("rating")
            }
        }
    }

    private var admiring: Bool { admire.active && router.homeTab == .museum }

    /// Newly revealed tabs fly into the bar from below (doc 10: "вкладка влетает в нижнюю панель").
    private func announceTabs() {
        let fresh = gate.newlyRevealed()
        for t in HomeTab.allCases {
            guard let f = t.feature, fresh.contains(f) else { continue }
            gate.markAnnounced(f)
            if reduceMotion || SnapshotMode.isActive { continue }
            flying.insert(t)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                withAnimation(.spring(response: 0.55, dampingFraction: 0.6)) { _ = flying.remove(t) }
                SoundEngine.shared.play(.whoosh, volume: 0.5)
                Haptics.shared.light()
            }
        }
    }

    private func badge(for tab: HomeTab) -> BadgeValue {
        // At most 3 red badges on the home screen at once (HomeBadgeBudget), claimable ones first;
        // the other tabs keep theirs.
        let budget = router.homeTab == .museum ? HomeBadgeBudget.visible() : nil
        func gated(_ slot: HomeBadgeSlot, _ p: BadgePlace) -> BadgeValue {
            if let budget, !budget.contains(slot) { return .none }
            return badges.badge(p)
        }
        switch tab {
        case .museum: return .none
        case .collections: return gated(.tabCollections, .collections)
        case .events: return gated(.tabEvents, .events)
        case .shop: return gated(.tabShop, .shop)
        case .rating: return .none
        }
    }

    private var tabBar: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(visibleTabs) { tab in
                tabButton(tab)
                    .offset(y: flying.contains(tab) ? 120 : 0)
                    .opacity(flying.contains(tab) ? 0 : 1)
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 6)
        .padding(.bottom, 4)
        .background(
            Group {
                if UIKitArt.has("ui_tabbar_bg") {
                    // Wooden shelf from the UI kit (prompt 21x); caps keep the rounded ends.
                    SlicedArt(name: "ui_tabbar_bg", caps: EdgeInsets(top: 60, leading: 80, bottom: 60, trailing: 80), scale: 2.2)
                        .padding(.horizontal, -4)
                        .background(Color(hex: "#3B2416").ignoresSafeArea(edges: .bottom).padding(.top, 40))
                } else {
                    Theme.backgroundDeep
                        .overlay(Rectangle().fill(Theme.goldFrameGradient).frame(height: 2), alignment: .top)
                        .ignoresSafeArea(edges: .bottom)
                }
            }
        )
    }

    private func tabButton(_ tab: HomeTab) -> some View {
        let selected = router.homeTab == tab
        let big = tab == .museum
        // Museum (home): a larger socket raised above the shelf, under the thumb in the middle.
        let socket: CGFloat = big ? 70 : 50
        let icon: CGFloat = big ? (selected ? 56 : 50) : (selected ? 40 : 32)
        let hasSocket = UIKitArt.has("ui_tab_socket")
        return Button {
            SoundEngine.shared.play(.click)
            Haptics.shared.selection()
            withAnimation(.easeInOut(duration: 0.2)) { router.homeTab = tab }
        } label: {
            VStack(spacing: 2) {
                if UIKitArt.has(tab.kitIcon) || hasSocket {
                    ZStack {
                        if big {
                            // Warm halo behind the big socket (static).
                            Circle()
                                .fill(RadialGradient(colors: [Theme.goldLight.opacity(selected ? 0.75 : 0.4), .clear],
                                                     center: .center, startRadius: 0, endRadius: socket * 0.7))
                                .frame(width: socket * 1.4, height: socket * 1.4)
                        }
                        KitImage(name: "ui_tab_socket")
                            .frame(width: socket, height: socket)
                        if UIKitArt.has(tab.kitIcon) {
                            KitImage(name: tab.kitIcon)
                                .frame(width: icon, height: icon)
                                .saturation(selected ? 1 : 0.55)
                        } else {
                            // No painted icon (art missing): gold SF Symbol in the socket.
                            PaintedGlyph(systemName: tab.symbol)
                                .font(.system(size: icon * 0.62, weight: .heavy))
                                .foregroundStyle(LinearGradient(colors: [Theme.goldLight, Theme.gold], startPoint: .top, endPoint: .bottom))
                                .shadow(color: .black.opacity(0.5), radius: 0, x: 0, y: 1.5)
                                .saturation(selected ? 1 : 0.55)
                        }
                    }
                    .frame(width: socket, height: socket)
                    .scaleEffect(selected ? 1.08 : 1)
                    .shadow(color: selected ? Theme.goldLight.opacity(0.7) : .clear, radius: 6)
                    .padding(.top, big ? -22 : 0)
                } else {
                    PaintedGlyph(systemName: tab.symbol)
                        .font(.system(size: big ? (selected ? 34 : 30) : (selected ? 24 : 20), weight: .bold))
                        .padding(.top, big ? -10 : 0)
                }
                // Short label under the icon: always one line, shrinks instead of truncating (5 tabs on a 375 pt
                // iPhone SE in every language).
                Text(tab.title)
                    .font(Theme.font(big ? 12 : 11, .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.45)
                    .allowsTightening(true)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 1)
                    .foregroundColor(selected ? Theme.goldLight : Theme.cream.opacity(0.85))
                    .shadow(color: .black.opacity(0.6), radius: 0, x: 0, y: 1)
            }
            .foregroundColor(selected ? Theme.ink : Theme.textOnDarkSoft)
            .frame(maxWidth: .infinity, minHeight: 44)
            // The big centre Museum button is a little wider than the other four.
            .frame(minWidth: big ? 78 : 0)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(selected && !UIKitArt.has(tab.kitIcon) && !hasSocket ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.clear))
                    .padding(.horizontal, 3)
            )
            .overlay(alignment: .topTrailing) {
                BadgeMark(value: badge(for: tab))
                    .directionalOffset(x: -6, y: big ? -18 : -4)
            }
        }
        .buttonStyle(.plain)
        // Update 1.1: the events / shop tab hops when it is the home screen's most important claimable button.
        .menuHop(!selected && tabHops(tab))
        .accessibilityLabel(Text(tab.title))
    }

    private func tabHops(_ tab: HomeTab) -> Bool {
        switch tab {
        case .events: return badges.hopPlace() == .events
        case .shop: return badges.hopPlace() == .shop
        default: return false
        }
    }
}

/// Badge for a `BadgeValue`: a number for claimable things, a dot otherwise (doc 09 7.3).
struct BadgeMark: View {
    let value: BadgeValue

    var body: some View {
        switch value {
        case .none:
            EmptyView()
        case .dot:
            Circle()
                .fill(Theme.red)
                .frame(width: 12, height: 12)
                .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.5))
        case .count(let n):
            Badge(count: n)
        }
    }
}

/// "Path" (level map) opened from the museum's Play button: the round-3 map with a back header.
struct LevelMapScreen: View {
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: L("map.title"), onBack: onClose)
            MapView()
        }
        .museumBackground()
        .onAppear { Analytics.screen("level_map") }
    }
}

// MARK: - Map

struct MapRow: Identifiable, Equatable {
    enum Kind: Equatable {
        case level(Int)
        case painting(Int)   // painting index (levels 4p+1...4p+4)
    }
    let kind: Kind
    let index: Int           // ascending position from the bottom

    var id: String {
        switch kind {
        case .level(let n): return "L\(n)"
        case .painting(let p): return "P\(p)"
        }
    }

    var height: CGFloat {
        switch kind {
        case .level: return 96
        case .painting: return 170
        }
    }

    static func x(_ index: Int) -> CGFloat { 0.5 + 0.28 * CGFloat(sin(Double(index) * 0.85)) }

    /// All rows, bottom (level 1) first.
    static func build(levelCount: Int) -> [MapRow] {
        var rows: [MapRow] = []
        var i = 0
        var n = 1
        while n <= levelCount {
            rows.append(MapRow(kind: .level(n), index: i))
            i += 1
            if n % 4 == 0 {
                rows.append(MapRow(kind: .painting(n / 4 - 1), index: i))
                i += 1
            }
            n += 1
        }
        return rows
    }
}

struct MapView: View {
    @ObservedObject private var economy = Economy.shared
    @ObservedObject private var daily = DailySystems.shared
    @ObservedObject private var wheel = LuckyWheel.shared
    @ObservedObject private var events = LiveEvents.shared
    @ObservedObject private var store = SaveStore.shared
    private var router: AppRouter { AppRouter.shared }

    private let rows: [MapRow]
    private let levelCount: Int

    init() {
        let count = max(1, LevelStore.shared.count)
        levelCount = count
        rows = MapRow.build(levelCount: count).reversed()
    }

    private var currentLevel: Int { min(economy.maxLevel, levelCount) }

    // Game feel (docs/08-game-feel.md 6): after a win the path draws itself from the previous node to the new
    // one (2 x 400 ms), then the node pops open with sparks.
    @State private var unlockLevel = 0
    @State private var pathOut: CGFloat = 1
    @State private var pathIn: CGFloat = 1
    @State private var unlockPop = 0
    @State private var drawingPath = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let seenKey = "juice.map.seenMaxLevel"

    private func drawProgress(_ row: MapRow) -> (out: CGFloat?, into: CGFloat?) {
        guard unlockLevel > 0, case .level(let n) = row.kind else { return (nil, nil) }
        if n == unlockLevel - 1 && drawingPath { return (pathOut, nil) }
        if n == unlockLevel { return (nil, pathIn) }
        return (nil, nil)
    }

    private func animateUnlock() {
        let seen = UserDefaults.standard.integer(forKey: MapView.seenKey)
        let now = economy.maxLevel
        UserDefaults.standard.set(now, forKey: MapView.seenKey)
        guard seen > 0, now > seen, now <= levelCount else { return }
        unlockLevel = now
        if reduceMotion {
            unlockPop += 1
            return
        }
        pathOut = 0
        pathIn = 0
        drawingPath = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            withAnimation(.easeIn(duration: 0.4)) { pathOut = 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                withAnimation(.easeOut(duration: 0.4)) { pathIn = 1 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    drawingPath = false
                    unlockPop += 1
                    SoundEngine.shared.play(.sparkle)
                    Haptics.shared.light()
                }
            }
        }
    }

    var body: some View {
        ZStack {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        comingSoon
                        ForEach(rows) { row in
                            let draw = drawProgress(row)
                            MapRowView(row: row, rowCount: rows.count, maxLevel: economy.maxLevel,
                                       stars: economy.stars(forLevel: levelNumber(row)),
                                       drawOut: draw.out, drawIn: draw.into,
                                       unlockPop: levelNumber(row) == unlockLevel ? unlockPop : 0)
                                .frame(height: row.height)
                                .id(row.id)
                        }
                        Color.clear.frame(height: 110)
                    }
                }
                .onAppear {
                    DispatchQueue.main.async {
                        proxy.scrollTo("L\(currentLevel)", anchor: .center)
                    }
                    animateUnlock()
                }
            }

            VStack {
                Spacer()
                playButton
                    .padding(.bottom, 10)
            }
        }
    }

    private func levelNumber(_ row: MapRow) -> Int {
        if case .level(let n) = row.kind { return n }
        return 0
    }

    private var comingSoon: some View {
        VStack(spacing: 6) {
            PaintedGlyph(systemName: "hammer.fill")
                .font(.system(size: 26, weight: .bold))
            Text(L("map.coming_soon"))
                .font(Theme.font(15, .bold))
                .foregroundColor(Theme.textOnDarkSoft)
        }
        .padding(.vertical, 30)
    }

    /// First-try streak >= 3: flames lick around the play button and a "Streak N" tag sits on it.
    private var playButton: some View {
        let streak = store.state.firstTryStreak
        return Group {
            if economy.maxLevel <= levelCount {
                PrimaryButton(LF("map.play", currentLevel), systemImage: "play.fill", kind: .green, fontSize: 24) {
                    router.playCampaign(currentLevel)
                }
                .background(
                    Group {
                        if streak >= 3 {
                            StreakFlames()
                                .frame(width: 300, height: 90)
                                .offset(y: -22)
                        }
                    }
                )
                .overlay(alignment: .top) {
                    if streak >= 3 {
                        HStack(spacing: 4) {
                            PaintedGlyph(systemName: "flame.fill")
                            Text(LF("map.streak", streak))
                        }
                        .font(Theme.font(12, .heavy))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Theme.accentDark))
                        .overlay(Capsule().strokeBorder(Theme.goldLight, lineWidth: 1.2))
                        .offset(y: -14)
                        .fixedSize()
                    }
                }
            } else {
                PrimaryButton(L("map.all_done"), systemImage: "checkmark.seal.fill", kind: .gold) {}
                    .disabled(true)
            }
        }
        .shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 4)
    }

    private var leftButtons: some View {
        VStack(spacing: 12) {
            SideButton(symbol: "gift.fill", title: L("home.daily_reward"),
                       badge: daily.canClaimDailyReward ? 1 : 0, wobble: daily.canClaimDailyReward) { router.push(.dailyReward) }
            if wheel.isUnlocked {
                SideButton(symbol: "circle.circle", title: L("home.wheel"), badge: wheel.freeSpinAvailable ? 1 : 0,
                           wobble: wheel.freeSpinAvailable) { router.push(.luckyWheel) }
            }
            SideButton(symbol: "checklist", title: L("home.tasks"), badge: daily.unclaimedDoneTasks) {
                router.push(.dailyTasks)
            }
            SideButton(symbol: "play.tv.fill", title: L("home.ad_ladder"), badge: daily.claimableLadderSteps.count) {
                router.push(.adLadder)
            }
            SideButton(symbol: "calendar", title: L("home.daily_puzzle"),
                       badge: daily.todayPuzzleResult == nil && economy.maxLevel > 10 ? 1 : 0) {
                router.push(.dailyPuzzle)
            }
        }
    }

    private var rightButtons: some View {
        VStack(spacing: 12) {
            Button {
                SoundEngine.shared.play(.click)
                router.push(.profile)
            } label: {
                ProceduralAvatar(params: RaceBots.playerAvatar(playerId: store.state.playerId,
                                                               name: store.state.settings.playerName),
                                 size: 50)
            }
            .buttonStyle(.plain)
            ForEach(events.activeEvents.filter { $0.kind != nil && $0.kind != .double }.prefix(3)) { e in
                let kind = e.kind ?? .race
                SideButton(symbol: kind.symbolName, title: TimeFormat.short(Int(events.timeLeft(e))),
                           badge: events.progress(for: e).seen ? 0 : 1, tint: kind.accent, badgeArt: EventArt.medallionName(e)) {
                    events.markSeen(e)
                    router.push(.event(e.id))
                }
            }
        }
    }
}

/// Round icon button with a caption and a badge (map sides).
struct SideButton: View {
    let symbol: String
    let title: String
    var badge: Int = 0
    var tint: Color = Theme.gold
    /// Wobble +-8 deg every 2.4 s (something to collect).
    var wobble: Bool = false
    /// Full round badge art (e.g. icon_event_winter) drawn instead of the tinted circle + symbol.
    var badgeArt: String? = nil
    let action: () -> Void

    /// Painted icons for the side buttons (art 106-107).
    static let art: [String: String] = [
        "calendar": "it_icon_calendar", "gift.fill": "it_icon_gift", "flag.checkered": "it_icon_trophy",
        "crown.fill": "it_icon_crown", "ticket.fill": "it_icon_crown", "trophy.fill": "it_icon_trophy",
        "key.fill": "it_icon_key", "play.rectangle.fill": "it_icon_ad_clapper", "film": "it_icon_ad_clapper",
        "sparkles": "it_sparkle", "shippingbox.fill": "ui_chest_wood",
        // Event kinds without their own icon art (the SF symbol in ink read as a black blob on the
        // purple/teal event circle, e.g. the stamp event's "seal.fill").
        "seal.fill": "it_icon_gift", "puzzlepiece.fill": "it_icon_gift", "photo.artframe": "it_frame_gold",
        "rectangle.on.rectangle.angled": "ev_double", "square.grid.3x3.fill": "ev_double",
        "paintbrush.fill": "it_icon_gift", "dice.fill": "it_icon_gift"
    ]

    var body: some View {
        Button {
            SoundEngine.shared.play(.click)
            Haptics.shared.tap()
            action()
        } label: {
            VStack(spacing: 2) {
                if let badgeArt, UIKitArt.has(badgeArt) {
                    KitImage(name: badgeArt)
                        .frame(width: 54, height: 54)
                        .shadow(color: .black.opacity(0.35), radius: 2, y: 2)
                        .overlay(alignment: .topTrailing) { Badge(count: badge).directionalOffset(x: 4, y: -4) }
                        .juiceWobble(wobble)
                } else {
                    // SF fallback in white with a shadow: ink on a dark event tint looked like a black blob.
                    SymbolArt(symbol, art: Self.art[symbol], size: 22, color: .white)
                        .shadow(color: .black.opacity(0.35), radius: 1, y: 1)
                        .frame(width: 50, height: 50)
                        .background(Circle().fill(LinearGradient(colors: [Theme.goldLight, tint], startPoint: .top, endPoint: .bottom)))
                        .background(Circle().fill(Theme.goldDark).offset(y: 3))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.4), lineWidth: 1.5))
                        .overlay(alignment: .topTrailing) { Badge(count: badge).directionalOffset(x: 4, y: -4) }
                        .juiceWobble(wobble)
                }
                Text(title)
                    .font(Theme.font(12, .heavy))
                    .monospacedDigit()
                    .foregroundColor(Theme.textOnDark)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: 64)
                    .shadow(color: .black, radius: 1)
            }
        }
        .buttonStyle(.plain)
    }
}

/// Path segment through a row: from the top edge, through the node, to the bottom edge.
struct MapPathSegment: Shape {
    let xTop: CGFloat?
    let xMid: CGFloat
    let xBottom: CGFloat?

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let mid = CGPoint(x: rect.width * xMid, y: rect.midY)
        if let xTop {
            p.move(to: CGPoint(x: rect.width * (xTop + xMid) / 2, y: 0))
            p.addQuadCurve(to: mid, control: CGPoint(x: mid.x, y: 0))
        } else {
            p.move(to: mid)
        }
        if let xBottom {
            p.addQuadCurve(to: CGPoint(x: rect.width * (xBottom + xMid) / 2, y: rect.height),
                           control: CGPoint(x: mid.x, y: rect.height))
        }
        return p
    }
}

struct MapRowView: View {
    let row: MapRow
    let rowCount: Int
    let maxLevel: Int
    let stars: Int
    /// Path drawing after a win: share of the segment from the node up (`drawOut`) and from below into
    /// the node (`drawIn`) drawn in gold; nil = as usual.
    var drawOut: CGFloat? = nil
    var drawIn: CGFloat? = nil
    var unlockPop = 0

    var body: some View {
        GeometryReader { geo in
            let x = MapRow.x(row.index)
            let xAbove: CGFloat? = row.index + 1 < rowCount ? MapRow.x(row.index + 1) : nil
            let xBelow: CGFloat? = row.index > 0 ? MapRow.x(row.index - 1) : nil
            ZStack {
                MapPathSegment(xTop: xAbove, xMid: x, xBottom: xBelow)
                    .stroke(Color.black.opacity(0.35), style: StrokeStyle(lineWidth: 16, lineCap: .round))
                MapPathSegment(xTop: xAbove, xMid: x, xBottom: xBelow)
                    .stroke(reached && drawOut == nil ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.cream.opacity(0.18)),
                            style: StrokeStyle(lineWidth: 10, lineCap: .round, dash: [2, 14]))
                if let drawOut {
                    // gold growing from the node up to the top edge (path runs top -> mid -> bottom)
                    MapPathSegment(xTop: xAbove, xMid: x, xBottom: xBelow)
                        .trim(from: 0.5 - 0.5 * drawOut, to: 0.5)
                        .stroke(Theme.goldGradient, style: StrokeStyle(lineWidth: 10, lineCap: .round, dash: [2, 14]))
                }
                if let drawIn {
                    MapPathSegment(xTop: xAbove, xMid: x, xBottom: xBelow)
                        .trim(from: 1 - 0.5 * drawIn, to: 1)
                        .stroke(Theme.goldGradient, style: StrokeStyle(lineWidth: 10, lineCap: .round, dash: [2, 14]))
                }

                content
                    .position(x: geo.size.width * x, y: geo.size.height / 2)
            }
        }
    }

    private var reached: Bool {
        switch row.kind {
        case .level(let n): return n < maxLevel
        case .painting(let p): return (p + 1) * 4 < maxLevel
        }
    }

    @ViewBuilder private var content: some View {
        switch row.kind {
        case .level(let n):
            LevelNode(level: n, maxLevel: maxLevel, stars: stars, unlockPop: unlockPop)
        case .painting(let p):
            MapPaintingNode(index: p)
        }
    }
}

struct LevelNode: View {
    let level: Int
    let maxLevel: Int
    let stars: Int
    var unlockPop = 0
    @State private var pulse = false
    @State private var pop: CGFloat = 1

    private var def: LevelDef { LevelStore.shared.level(level) }
    private var isCurrent: Bool { level == maxLevel }
    private var isLocked: Bool { level > maxLevel }

    var body: some View {
        let difficulty = def.isBoss ? 2 : def.difficulty
        let ring = def.isBoss ? Theme.redDark : (def.hardnessColor ?? Theme.goldDark)
        let size: CGFloat = isCurrent ? 74 : 62
        Button {
            guard !isLocked else {
                Haptics.shared.warning()
                AppRouter.shared.showToast(L("map.locked"))
                return
            }
            SoundEngine.shared.play(.click)
            Haptics.shared.tap()
            AppRouter.shared.playCampaign(level)
        } label: {
            ZStack {
                Circle()
                    .fill(isLocked
                          ? AnyShapeStyle(LinearGradient(colors: [Theme.inkSoft, Theme.ink], startPoint: .top, endPoint: .bottom))
                          : (isCurrent ? AnyShapeStyle(LinearGradient(colors: [ButtonKind.primary.top, Theme.accent], startPoint: .top, endPoint: .bottom))
                                       : AnyShapeStyle(Theme.goldGradient)))
                    .background(Circle().fill(Theme.backgroundDeep).offset(y: 4))
                    .overlay(Circle().strokeBorder(ring, lineWidth: difficulty > 0 ? 5 : 3))
                    .overlay(Circle().inset(by: 6).strokeBorder(Color.white.opacity(0.3), lineWidth: 1.5))
                if isLocked {
                    PaintedGlyph(systemName: "lock.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(Theme.textOnDarkSoft)
                } else {
                    Text("\(level)")
                        .font(Theme.display(isCurrent ? 28 : 22))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundColor(isCurrent ? .white : Theme.ink)
                        .shadow(color: .black.opacity(0.25), radius: 0, x: 0, y: 1.5)
                }
            }
            .frame(width: size, height: size)
            .background(Group { if isCurrent { HaloRing().frame(width: size, height: size) } })
            .scaleEffect(isCurrent && pulse ? 1.07 : 1)
            .scaleEffect(pop)
            .overlay(SparkBurst(trigger: unlockPop, count: 14, color: Theme.goldLight, speed: 150))
            .overlay(alignment: .bottom) {
                if stars > 0 {
                    HStack(spacing: 0) {
                        ForEach(0..<3, id: \.self) { i in
                            PaintedGlyph(systemName: "star.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(i < stars ? Theme.coin : Theme.inkSoft)
                                .shadow(color: .black.opacity(0.4), radius: 0, x: 0, y: 1)
                        }
                    }
                    .offset(y: 14)
                }
            }
            .overlay(alignment: .top) {
                if difficulty > 0 {
                    HStack(spacing: 2) {
                        SymbolArt(def.isBoss ? "crown.fill" : (difficulty == 2 ? "flame.fill" : "bolt.fill"),
                                  art: def.isBoss ? "it_icon_crown" : (difficulty == 2 ? "ui_diff_very_hard" : "ui_diff_hard"),
                                  size: 12, color: .white, weight: .heavy)
                        Text(def.isBoss ? L("level.boss") : (difficulty == 2 ? L("level.very_hard") : L("level.hard")))
                    }
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(ring))
                    .offset(y: -12)
                    .fixedSize()
                }
            }
            .overlay(alignment: .topTrailing) {
                if isCurrent {
                    SquadBugView(species: .ant)
                        .frame(width: 34, height: 34)
                        .directionalRotation(degrees: 20)
                        .directionalOffset(x: 18, y: -16)
                }
            }
        }
        .buttonStyle(.plain)
        .decorLoop(enabled: isCurrent, start: {
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulse = true }
        }, stop: { pulse = false })
        .onChange(of: unlockPop) { _ in
            // unlock: 0.5 -> 1.15 -> 1
            pop = 0.5
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.45)) { pop = 1 }
            }
        }
    }
}

struct MapPaintingNode: View {
    let index: Int
    @ObservedObject private var economy = Economy.shared

    var body: some View {
        let levelDef = LevelStore.shared.level(index * 4 + 1)
        let painting = PaintingStore.shared.painting(id: levelDef.paintingId)
        let done = Set(economy.fragmentsDone(paintingId: painting.id))
        Button {
            guard !done.isEmpty else {
                AppRouter.shared.showToast(L("map.painting_hidden"))
                return
            }
            SoundEngine.shared.play(.click)
            AppRouter.shared.push(.paintingDetail(painting.id))
        } label: {
            VStack(spacing: 4) {
                PaintingThumb(painting: painting, revealed: done)
                    .frame(width: 104, height: 104)
                    .padding(6)
                    .background(Theme.goldFrameGradient)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .shadow(color: .black.opacity(0.45), radius: 6, x: 0, y: 4)
                Text(done.count == 4 ? painting.localizedTitle : LF("map.painting_progress", done.count, 4))
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(Theme.textOnDark)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)   // a long title shrinks inside the 150 pt plate, never "…"
                    .allowsTightening(true)
                    .frame(maxWidth: 150)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.black.opacity(0.45)))
            }
        }
        .buttonStyle(.plain)
    }
}

/// Ring expanding from the current node every 1.6 s (1 -> 1.8, fading). Hidden with Reduce Motion; ticks at most
/// 20 fps and only while on screen with the app active (review round 8).
struct HaloRing: View {
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.decorFPSScale) private var decorFPSScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false

    var body: some View {
        if !reduceMotion {
            TimelineView(.animation(minimumInterval: 1.0 / (20 * decorFPSScale), paused: !onScreen || scenePhase != .active || decorPaused)) { tl in
                let k = (tl.date.timeIntervalSinceReferenceDate / 1.6).truncatingRemainder(dividingBy: 1)
                Circle()
                    .strokeBorder(Theme.goldLight, lineWidth: 3)
                    .scaleEffect(1 + 0.8 * k)
                    .opacity(0.7 * (1 - k))
            }
            .allowsHitTesting(false)
            .onAppear { onScreen = true }
            .onDisappear { onScreen = false }
        }
    }
}
