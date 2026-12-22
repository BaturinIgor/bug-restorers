//
//  RootView.swift
//  App
//
//  Screen router: splash -> consent -> first levels (no home) -> museum (home). The game is drawn over
//  home; popups and full-screen meta screens are a stack of overlays above everything. A second queue
//  (`queued`) holds screens that must wait until the stack is empty (one beat / popup at a time).
//
//  v2 (docs 09 + 10):
//  - first launch: splash -> (UMP) -> level 1 at once; levels 1-4 chain without home; home (the museum)
//    appears for the first time after the `museumIntro` beat (after level 4 and "Mona Lisa" complete);
//  - after a win: win screen -> (painting complete) -> at most ONE onboarding beat (`beatAfterWin`) or one
//    queued popup (`PopupQueue.nextAfterWin`); before a level: the pre-level scene (`preLevelScene`);
//  - level_start only once `FeatureGate.isRevealed(.levelStartPopup)` (level 30) or on a boss; before that
//    "Play" starts the level at once;
//  - session start: at most one automatic popup (`PopupQueue.sessionStartPopup`), no offers in session 1;
//  - 4 bottom tabs (Museum, Collections, Events, Shop) appear by FeatureGate;
//  - photo challenge links (`onOpenURL`, Universal Links `https://bugrestorers.app/r/#...`).
//

import SwiftUI
import UIKit

enum Route: Equatable {
    case splash, consent, tutorial, home
}

enum HomeTab: String, CaseIterable, Identifiable {
    /// Bar order (TF49): Museum in the centre, the biggest (HomeView.tabBar).
    case shop, collections, museum, events, rating
    var id: String { rawValue }

    // Old tab names (round 3 screens still set them).
    static var map: HomeTab { .museum }
    static var album: HomeTab { .collections }
    static var collection: HomeTab { .collections }

    var symbol: String {
        switch self {
        case .museum: return "building.columns.fill"
        case .collections: return "rectangle.stack.fill"
        case .events: return "flag.checkered"
        case .shop: return "cart.fill"
        case .rating: return "trophy.fill"
        }
    }

    /// UI-kit icon (Resources/UIArt/ic_*.png); SF Symbol fallback.
    var kitIcon: String {
        switch self {
        case .museum: return "ic_museum"
        case .collections: return "ic_album"
        case .events: return "ic_trophy"
        case .shop: return "ic_shop"
        case .rating: return "tab_rating"
        }
    }

    var title: String { L("tab.\(rawValue)") }

    /// Feature that reveals the tab (nil = always visible).
    var feature: Feature? {
        switch self {
        case .museum: return nil
        case .collections: return .collections
        case .events: return .events
        case .shop: return .shop
        case .rating: return .events
        }
    }
}

/// Segments of the Collections tab (doc 09 7.1).
enum CollectionsSegment: String, CaseIterable, Identifiable {
    case album, paintings, outfits, photo
    var id: String { rawValue }
    var title: String { L("coll.seg.\(rawValue)") }
    var feature: Feature {
        switch self {
        case .album, .paintings: return .collections
        case .outfits: return .skins
        case .photo: return .photo
        }
    }
}

/// Popups and full-screen meta screens shown above home / game.
enum Overlay: Identifiable, Equatable {
    case levelStart(LevelStartRequest)
    case livesEmpty(LevelStartRequest?)
    case packOpen
    case paintingComplete(String)
    case paintingDetail(String)
    case albumSet(String)
    case cardDetail(String)
    case starChest
    case event(String)
    case adLadder
    case dailyReward
    case dailyTasks
    case dailyPuzzle
    case shop(String)
    case offer(OfferDef)
    case settings
    case profile
    case achievements
    case luckyWheel
    case leaderboards
    /// SupportView ("Write to us"), optional preset topic.
    case support(SupportTopic?)
    case surpriseChest
    case notificationsAsk
    // v2
    case levelMap
    case today
    case museumTask(String)
    case beat(BeatID)
    case preLevel(PreLevelScene, LevelStartRequest)
    /// Story.swift beat before campaign level n.
    case story(StoryBeat, Int)
    /// MechanicIntroView before the first level of a new mechanic.
    case mechanicIntro(String, Int)
    case roomOpened(String)
    case goldenDoors
    case goldenHall
    case showcaseItem(String)
    case skinReveal(String)
    case photoNew
    case photoDetail(String)
    case photoComplete(String)
    case photoChallenge(String)
    /// Reward reveal after a successful in-app purchase (PurchaseRewardView); packs open after it.
    case purchaseReward(RewardBundle)

    var id: String {
        switch self {
        case .levelStart: return "level_start"
        case .livesEmpty: return "lives_empty"
        case .packOpen: return "pack_open"
        case .paintingComplete(let id): return "painting_complete_\(id)"
        case .paintingDetail(let id): return "painting_detail_\(id)"
        case .albumSet(let id): return "album_set_\(id)"
        case .cardDetail(let id): return "card_detail_\(id)"
        case .starChest: return "star_chest"
        case .event(let id): return "event_\(id)"
        case .adLadder: return "ad_ladder"
        case .dailyReward: return "daily_reward"
        case .dailyTasks: return "daily_tasks"
        case .dailyPuzzle: return "daily_puzzle"
        case .shop: return "shop"
        case .offer(let o): return "offer_\(o.id)"
        case .settings: return "settings"
        case .profile: return "profile"
        case .achievements: return "achievements"
        case .luckyWheel: return "lucky_wheel"
        case .leaderboards: return "leaderboards"
        case .support: return "support"
        case .surpriseChest: return "surprise_chest"
        case .notificationsAsk: return "notifications_ask"
        case .levelMap: return "level_map"
        case .today: return "today"
        case .museumTask(let id): return "museum_task_\(id)"
        case .beat(let b): return "beat_\(b.rawValue)"
        case .preLevel: return "pre_level"
        case .story(let b, _): return "story_\(b.id)"
        case .mechanicIntro(let m, _): return "mechanic_intro_\(m)"
        case .roomOpened(let id): return "room_opened_\(id)"
        case .goldenDoors: return "golden_doors"
        case .goldenHall: return "golden_hall"
        case .showcaseItem(let id): return "showcase_\(id)"
        case .skinReveal(let id): return "skin_reveal_\(id)"
        case .photoNew: return "photo_new"
        case .photoDetail(let id): return "photo_detail_\(id)"
        case .photoComplete(let id): return "photo_complete_\(id)"
        case .photoChallenge: return "photo_challenge"
        case .purchaseReward: return "purchase_reward"
        }
    }
}

@MainActor
final class AppRouter: ObservableObject {
    static let shared = AppRouter()

    @Published var route: Route = .splash
    @Published private(set) var overlays: [Overlay] = []
    @Published private(set) var game: GameLaunch?
    @Published var homeTab: HomeTab = .museum
    @Published var collectionsSegment: CollectionsSegment = .album
    @Published private(set) var toast: String?

    /// Overlays hidden while a game is running (restored when it ends).
    private var suspended: [Overlay] = []
    /// Screens waiting until the overlay stack is empty (at most one shows at a time).
    private var queued: [Overlay] = []
    /// A challenge link opened before the museum was reached.
    private var pendingChallenge: String?
    private var pendingEventLink: String?
    private var toastTask: Task<Void, Never>?
    private var gameCenterStarted = false

    /// Doc 10: the museum (home) is shown for the first time after the `museumIntro` beat.
    private static let homeReachedKey = "onb.home_reached"
    var homeReached: Bool {
        get { UserDefaults.standard.bool(forKey: AppRouter.homeReachedKey) }
        set { UserDefaults.standard.set(newValue, forKey: AppRouter.homeReachedKey) }
    }

    // MARK: Overlays

    func push(_ o: Overlay) {
        guard !overlays.contains(where: { $0.id == o.id }) else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { overlays.append(o) }
    }

    /// Shows `o` now if nothing else is on screen, otherwise after the current stack closes.
    func enqueue(_ o: Overlay) {
        if overlays.isEmpty && game == nil {
            push(o)
        } else if !queued.contains(where: { $0.id == o.id }) {
            queued.append(o)
        }
    }

    func dismiss(_ o: Overlay) {
        withAnimation(.easeOut(duration: 0.2)) { overlays.removeAll { $0.id == o.id } }
        stackDidChange()
    }

    func replace(_ old: Overlay, with new: Overlay) {
        withAnimation(.easeOut(duration: 0.2)) {
            overlays.removeAll { $0.id == old.id }
            if !overlays.contains(where: { $0.id == new.id }) { overlays.append(new) }
        }
    }

    func popAll() {
        withAnimation(.easeOut(duration: 0.2)) { overlays.removeAll() }
        stackDidChange()
    }

    /// Stack became smaller: next queued screen, then the first-session chain / session popups.
    private func stackDidChange() {
        guard overlays.isEmpty, game == nil else { return }
        if !queued.isEmpty {
            let next = queued.removeFirst()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.push(next) }
            return
        }
        switch route {
        case .tutorial: continueFirstLevels()
        case .home: homeAutoPopups()
        default: break
        }
    }

    func openShop(source: String) {
        Analytics.log(.shopOpen(source: source))
        push(.shop(source))
    }

    func showToast(_ text: String) {
        toastTask?.cancel()
        withAnimation(.spring()) { toast = text }
        toastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut) { self?.toast = nil }
        }
    }

    // MARK: Levels

    /// Map / event / photo "Play": level_start where it exists, otherwise the level at once.
    func requestLevel(_ req: LevelStartRequest) {
        if case .campaign(let n) = req {
            playCampaign(n)
        } else {
            push(.levelStart(req))
        }
    }

    /// Museum "Play · N" and the map: pre-level scene first (new species, first hard restoration, try-on),
    /// then level_start (from level 30 or on a boss) or the level at once.
    func playCampaign(_ n: Int) {
        if let beat = Story.beat(beforeLevel: n) {
            push(.story(beat, n))
            return
        }
        if let m = MechanicIntro.mechanic(forLevel: n) {
            push(.mechanicIntro(m, n))
            return
        }
        let director = OnboardingDirector.shared
        if let scene = director.preLevelScene(level: n) {
            push(.preLevel(scene, .campaign(n)))
            return
        }
        proceedCampaign(n)
    }

    /// After a pre-level scene (or none).
    func proceedCampaign(_ n: Int, tryOn: TryOnPlan? = nil) {
        if tryOn == nil && (FeatureGate.shared.isRevealed(.levelStartPopup) || Economy.shared.isBossLevel(n)) {
            push(.levelStart(.campaign(n)))
        } else {
            startLevel(.campaign(n), boosters: [], tryOn: tryOn)
        }
    }

    /// A story beat is done (seen): the next beat, the pre-level scene or the level itself.
    func finishStory(_ n: Int) {
        overlays.removeAll {
            switch $0 {
            case .story, .mechanicIntro: return true
            default: return false
            }
        }
        // Level 0: a beat that follows an event (hall opened, the boss gave up), not a level start.
        guard n > 0 else { stackDidChange(); return }
        playCampaign(n)
    }

    /// A pre-level scene is done: it leaves without reopening the first-session chain, then the level goes on.
    func finishPreLevel(_ n: Int, tryOn: TryOnPlan? = nil) {
        overlays.removeAll {
            if case .preLevel = $0 { return true }
            return false
        }
        proceedCampaign(n, tryOn: tryOn)
    }

    /// A game launch whose assets are being decoded (LevelPrep): the screen is inserted once they are ready.
    /// Further level starts are ignored meanwhile (a double tap on Play must not take two attempts).
    /// Published (villain lag fix): a story beat that goes straight to the level (intro, defeat beat) leaves the
    /// overlay stack empty while LevelPrep decodes, which un-paused every home timeline for that window just to be
    /// covered by the game a moment later; RootView keeps the home decor paused while a launch is pending.
    @Published private(set) var launching = false

    /// Decodes the level's art off the main thread, then runs `show` (which inserts the game screen), so the
    /// first frame of the game is already the final one.
    private func present(_ launch: GameLaunch, _ show: @escaping () -> Void) {
        launching = true
        LevelPrep.prepare(launch) { [weak self] in
            self?.launching = false
            show()
        }
    }

    /// Takes the attempt (lives) and opens the game; nil launch -> lives_empty.
    func startLevel(_ req: LevelStartRequest, boosters: [BoosterID], tryOn: TryOnPlan? = nil) {
        guard !launching else { return }
        guard let launch = GameLauncher.launch(req, preLevel: boosters, tryOn: tryOn) else {
            removeLevelStartScreens()
            push(.livesEmpty(req))
            return
        }
        present(launch) { [weak self] in
            guard let self else { return }
            self.removeLevelStartScreens()
            self.suspended = self.overlays.filter {
                if case .livesEmpty = $0 { return false }
                return true
            }
            withAnimation(.easeInOut(duration: 0.3)) {
                self.overlays.removeAll()
                self.game = launch
            }
        }
    }

    private func removeLevelStartScreens() {
        overlays.removeAll {
            switch $0 {
            case .levelStart, .preLevel: return true
            default: return false
            }
        }
    }

    /// Skin try-on from the showcase / the "Special guest" beat: a free campaign attempt wearing the skin.
    func startTryOn(skinId: String) {
        guard let plan = Showcase.shared.tryOnPlan(skinId) else {
            showToast(L("showcase.tryon_limit"))
            return
        }
        popAll()
        startLevel(.campaign(plan.level), boosters: [], tryOn: plan)
    }

    /// Win screen "Replay for 3 stars" (round 3): the same level again at once as a free attempt. The
    /// painting-complete and pack screens of the win wait in `suspended` until the replay ends.
    func replayForStars(_ req: LevelStartRequest, completedPainting: Painting?) {
        guard !launching else { return }
        guard let launch = GameLauncher.launch(req, freeAttempt: true) else {
            endGame(completedPainting: completedPainting, won: true)
            return
        }
        if let p = completedPainting {
            let o = Overlay.paintingComplete(p.id)
            if !suspended.contains(where: { $0.id == o.id }) { suspended.append(o) }
        }
        present(launch) { [weak self] in
            withAnimation(.easeInOut(duration: 0.3)) { self?.game = launch }
        }
    }

    /// First levels (route .tutorial): the next level at once, no home. Also used by the tutorial backdrop.
    func startTutorial() {
        guard game == nil, overlays.isEmpty else { return }
        continueFirstLevels()
    }

    /// The first-session chain: until the museum is introduced every win leads straight to the next level.
    private func continueFirstLevels() {
        guard route == .tutorial, game == nil, overlays.isEmpty, !launching else { return }
        if homeReached || (SaveStore.shared.state.tutorialDone && !OnboardingDirector.shared.enabled) {
            goHome()
            return
        }
        let n = max(1, min(Economy.shared.maxLevel, LevelStore.shared.count))
        if let scene = OnboardingDirector.shared.preLevelScene(level: n) {
            push(.preLevel(scene, .campaign(n)))
            return
        }
        if let launch = GameLauncher.launch(.campaign(n)) {
            present(launch) { [weak self] in
                withAnimation(.easeInOut(duration: 0.3)) { self?.game = launch }
            }
        } else {
            // No lives during the first levels should not happen; refill one and retry.
            Economy.shared.addLives(1, method: .timer)
            if let launch = GameLauncher.launch(.campaign(n)) {
                present(launch) { [weak self] in self?.game = launch }
            }
        }
    }

    /// The museum becomes home (after the `museumIntro` beat, or at once for returning players).
    func goHome() {
        homeReached = true
        withAnimation(.easeInOut(duration: 0.5)) { route = .home }
        homeTab = .museum
        startGameCenterIfNeeded()
        if let link = pendingChallenge {
            pendingChallenge = nil
            enqueue(.photoChallenge(link))
        }
        takePendingEventLink()
    }

    /// Closes the game. After a win: painting complete, then one beat / popup, then packs.
    func endGame(completedPainting: Painting? = nil, won: Bool = false, completedPhotoId: String? = nil) {
        let finished = game
        withAnimation(.easeInOut(duration: 0.3)) {
            game = nil
            overlays = suspended
        }
        suspended = []
        defer { if route == .home { takePendingEventLink() } }

        var after: [Overlay] = []
        if won, let f = finished {
            if let p = completedPainting { after.append(.paintingComplete(p.id)) }
            if let pid = completedPhotoId { after.append(.photoComplete(pid)) }
            if f.context.isCampaign {
                after.append(contentsOf: afterWinScreens(level: f.level.id))
            }
        } else if let f = finished, f.isBoss, let offer = StoreService.shared.offer(for: .bossFail) {
            // Never over the rescue screen: the game is closed by now.
            after.append(.offer(offer))
        }
        for o in after where !queued.contains(where: { $0.id == o.id }) { queued.append(o) }
        if overlays.isEmpty { stackDidChange() }
    }

    /// At most one beat (scene / toast / system prompt) or one queued popup after a win, then pending packs.
    private func afterWinScreens(level: Int) -> [Overlay] {
        var out: [Overlay] = []
        let director = OnboardingDirector.shared
        if let beat = director.beatAfterWin(level: level) {
            if beat.isSystemPrompt {
                director.markShown(beat.id)
                if beat.id == .att { Task { await ConsentService.shared.requestTrackingIfNeeded() } }
            } else if !beat.isScene {
                director.markShown(beat.id)
                beatToast(beat.id)
            } else {
                out.append(.beat(beat.id))
            }
        } else if let req = PopupQueue.shared.nextAfterWin(), let o = overlay(for: req) {
            PopupQueue.shared.markShown(req)
            out.append(o)
        }
        if out.isEmpty, Economy.shared.totalPendingPacks > 0, FeatureGate.shared.isRevealed(.collections) {
            out.append(.packOpen)
        }
        // VIP paywall after a campaign win from RC `vip_paywall_min_level` (40), max once per cooldown.
        if out.isEmpty, level >= RemoteConfigService.shared.int(.vipPaywallMinLevel) { maybeAutoPaywall() }
        return out
    }

    /// Toast beats (no window, <= 3 s).
    private func beatToast(_ id: BeatID) {
        switch id {
        case .topBar: showToast(L("onb.toast.topbar"))
        case .parcel:
            Parcel.shared.announce()
            showToast(L("onb.toast.parcel"))
        case .nextBug:
            if let hint = OnboardingDirector.shared.nextBugHint {
                let name = Species(rawValue: hint.species)?.displayName ?? hint.species
                showToast(LF("onb.toast.next_bug", name, hint.level))
            }
        case .adLadder: showToast(L("onb.toast.ad_ladder"))
        default: break
        }
    }

    /// Maps a PopupQueue request to a screen.
    func overlay(for r: PopupRequest) -> Overlay? {
        switch r.kind {
        case .dailyReward: return FeatureGate.shared.isRevealed(.today) ? .dailyReward : nil
        case .pack: return Economy.shared.totalPendingPacks > 0 ? .packOpen : nil
        case .museumTaskReady: return nil   // the museum pulses the task button instead (no window)
        case .beat: return r.payload.flatMap { BeatID(rawValue: $0) }.map { .beat($0) }
        case .story: return r.payload.flatMap { Story.eventBeat(id: $0) }.map { .story($0, 0) }
        case .parcel: return nil
        case .offer:
            guard let id = r.payload, let trigger = OfferTrigger(rawValue: id),
                  let offer = StoreService.shared.offer(for: trigger) else { return nil }
            return .offer(offer)
        case .eventEnding: return r.payload.map { .event($0) }
        case .featureUnlock, .boosterGift: return nil   // toasts
        case .unclaimedPurchase: return .shop("unclaimed")
        }
    }

    // MARK: Auto paywall

    /// Time of the last automatic VIP paywall (seconds since 1970).
    private static let autoPaywallTimeKey = "vip_auto_paywall_time"

    private func maybeAutoPaywall(now: Date = Date()) {
        let last = UserDefaults.standard.double(forKey: AppRouter.autoPaywallTimeKey)
        guard !PopupQueue.shared.rescueVisible, StoreService.shared.canAutoShowPaywall,
              StoreService.autoPaywallCooldownOver(last: last > 0 ? Date(timeIntervalSince1970: last) : nil, now: now,
                                                   days: RemoteConfigService.shared.int(.vipPaywallCooldownDays))
        else { return }
        UserDefaults.standard.set(now.timeIntervalSince1970, forKey: AppRouter.autoPaywallTimeKey)
        AppSession.shared.autoOfferShown = true
        openShop(source: "vip_auto")
    }

    // MARK: Launch / home

    func didFinishLaunch() {
        guard route == .splash else { return }
        let state = SaveStore.shared.state
        let next: Route
        if !state.tutorialDone {
            next = .consent
        } else if !homeReached && OnboardingDirector.shared.enabled && state.maxLevel <= 4 {
            next = .tutorial          // the first levels continue (no home before the museum scene)
        } else {
            homeReached = true
            next = .home
        }
        withAnimation(.easeInOut(duration: 0.6)) { route = next }
        if next == .home {
            startGameCenterIfNeeded()
            // A link from an App Store event card wins over the automatic popup of the session start.
            if pendingEventLink != nil { takePendingEventLink() } else { homeAutoPopups() }
            if let link = pendingChallenge {
                pendingChallenge = nil
                enqueue(.photoChallenge(link))
            }
        }
    }

    func consentFinished() {
        withAnimation(.easeInOut(duration: 0.4)) { route = .tutorial }
        startTutorial()
    }

    func startGameCenterIfNeeded() {
        guard !gameCenterStarted, !PerfFlags.enabled else { return }
        gameCenterStarted = true
        GameCenterService.shared.authenticate()
    }

    /// Session start on home: at most one automatic popup (doc 09 7.4); no offers in session 1.
    func homeAutoPopups() {
        guard route == .home, game == nil, overlays.isEmpty, queued.isEmpty else { return }
        var candidates: [PopupRequest] = []
        func add(_ kind: PopupKind, _ id: String, _ payload: String? = nil) {
            candidates.append(PopupRequest(id: id, kind: kind, payload: payload, priority: PopupQueue.priority(kind)))
        }
        if FeatureGate.shared.isRevealed(.today) && DailySystems.shared.shouldAutoShowDailyReward() {
            add(.dailyReward, "daily_reward")
        }
        if !OnboardingDirector.shared.isFirstSession {
            for trigger in [OfferTrigger.starter, .seasonEnd, .lapsedReturn, .eventAlmostDone] where StoreService.shared.offer(for: trigger) != nil {
                add(.offer, "offer_\(trigger.rawValue)", trigger.rawValue)
                break
            }
        }
        guard let pick = PopupQueue.shared.sessionStartPopup(candidates: candidates), let o = overlay(for: pick) else { return }
        PopupQueue.shared.markShown(pick)
        push(o)
    }

    // MARK: Links

    /// Photo challenge links: `https://bugrestorers.app/r/#<payload>` (Universal Link) or the custom scheme.
    func handleURL(_ url: URL) {
        if let key = AppRouter.eventLinkKey(url) {
            openEventLink(key)
            return
        }
        guard PhotoChallenge.from(url: url) != nil else { return }
        if route == .home {
            enqueue(.photoChallenge(url.absoluteString))
        } else {
            pendingChallenge = url.absoluteString
        }
    }

    /// App Store In-App Event links: `bugrestorers://events` (the Events tab) and `bugrestorers://event/<kind or id>`
    /// (that event's screen when it is running, otherwise the Events tab). Returns nil for any other link.
    static func eventLinkKey(_ url: URL) -> String? {
        guard url.scheme?.lowercased() == "bugrestorers" else { return nil }
        let host = (url.host ?? "").lowercased()
        guard host == "event" || host == "events" else { return nil }
        return url.pathComponents.first { $0 != "/" }?.lowercased() ?? ""
    }

    /// Opens what the link asked for, or keeps it for later. A link is never dropped: one that arrives during the
    /// splash, the tutorial or a level waits in `pendingEventLink` and is taken by `takePendingEventLink()` when
    /// home is on screen (round 15 QA: the cold start from an App Store event card lost it).
    func openEventLink(_ key: String) {
        guard route == .home, game == nil else { pendingEventLink = key; return }
        guard FeatureGate.shared.isRevealed(.events) else {
            // Events open later in the game: say when, instead of doing nothing.
            showToast(L("tab.events") + ": " + LF("museum.hall_opens_at", FeatureGate.shared.revealLevel(.events)))
            return
        }
        homeTab = .events
        let active = LiveEvents.shared.activeEvents
        if !key.isEmpty, let e = active.first(where: { $0.id == key }) ?? active.first(where: { $0.kind?.rawValue == key }) {
            enqueue(.event(e.id))
        }
    }

    func takePendingEventLink() {
        guard route == .home, game == nil, let key = pendingEventLink else { return }
        pendingEventLink = nil
        openEventLink(key)
    }
}

// MARK: - Root view

struct RootView: View {
    @ObservedObject private var shop = StoreService.shared
    @ObservedObject private var router = AppRouter.shared
    @ObservedObject private var boot = AppBootstrap.shared
    @ObservedObject private var store = SaveStore.shared
    @ObservedObject private var economy = Economy.shared
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.decorPaused) private var decorPaused

    /// Effective language; reads the saved setting so the root re-renders when Settings changes it.
    private var effectiveLanguage: AppLanguage {
        _ = store.state.settings.language
        return CoreLocale.language
    }

    var body: some View {
        ZStack {
            MuseumBackground()

            switch router.route {
            case .splash:
                SplashView(progress: boot.progress)
                    .transition(.opacity)
            case .consent:
                ConsentView()
                    .transition(.opacity)
            case .tutorial:
                TutorialBackdrop()
            case .home:
                HomeView()
                    .id(store.state.settings.language)
                    // Heat audit (Dec 11): home stays alive under the game and under popups / full-screen
                    // screens (no onDisappear fires), so its museum / glint timelines kept running unseen.
                    .environment(\.decorPaused, decorPaused || router.game != nil || !router.overlays.isEmpty || router.launching)
                    .transition(.opacity)
            }

            if let launch = router.game {
                GameView(launch: launch)
                    .id(launch.id)
                    .environment(\.decorPaused, decorPaused || !router.overlays.isEmpty)
                    .transition(.opacity)
                    .zIndex(5)
            }

            ForEach(Array(router.overlays.enumerated()), id: \.element.id) { index, overlay in
                OverlayHost(overlay: overlay)
                    // only the top overlay animates its decor; the ones under it are covered
                    .environment(\.decorPaused, decorPaused || index < router.overlays.count - 1)
                    // Igor (Dec 11): full-screen pages (dice board etc.) first drew their background only down to
                    // the camera notch, then jumped to full screen. A scale transition is a geometry effect, and
                    // SwiftUI doesn't pass the safe area through it until it ends, so ignoresSafeArea backgrounds
                    // snapped at the end. Fade only; popups keep their own pop-in inside.
                    .transition(.opacity)
                    .zIndex(Double(10 + index))
            }
            if let f = shop.lastFailure {
                VStack {
                    PurchaseFailBanner(failure: f)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(10_000)
            }

            if let toast = router.toast {
                VStack {
                    // above the Play button / tab bar, never over the header (Igor's screenshots, Dec 9)
                    Spacer()
                    ToastView(text: toast)
                        .padding(.bottom, 150)
                        .padding(.horizontal, 20)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(100)
                .allowsHitTesting(false)
            }

            // Update 1.1: rewards flying into the HUD counters, above every screen and popup.
            RewardFlightHost()
                .zIndex(15_000)

            // Tap-to-explain bubbles (UI/InfoTip.swift), above every screen and popup.
            InfoTipHost()
                .zIndex(20_000)
        }
        // In-app language: layout direction + locale for the whole tree (Arabic = RTL).
        .environment(\.layoutDirection, effectiveLanguage.isRightToLeft ? .rightToLeft : .leftToRight)
        .environment(\.locale, Locale(identifier: effectiveLanguage.rawValue))
        .preferredColorScheme(.dark)
        .task {
            let shownAt = Date()
            await boot.launch()
            if PerfFlags.enabled { PerfHooks.afterBoot() }
            // Igor (Dec 10): the splash flashed by too fast; keep the key art up for at least 2.8 s.
            let minSplash = SnapshotMode.isActive ? 0 : 2.8
            let left = minSplash - Date().timeIntervalSince(shownAt)
            if left > 0 { try? await Task.sleep(nanoseconds: UInt64(left * 1_000_000_000)) }
            router.didFinishLaunch()
        }
        .onChange(of: scenePhase) { phase in
            boot.scenePhaseChanged(phase)
        }
        // Round 14: Settings > "Fewer effects" -> Perf (`decorPaused` for the whole tree, LiveJuice flights off).
        // Synced from the save itself, so a cloud restore / "delete my data" is picked up too.
        .onAppear { Perf.shared.lessEffects = store.state.settings.lessEffects }
        .onChange(of: store.state.settings.lessEffects) { on in Perf.shared.lessEffects = on }
        .onOpenURL { url in router.handleURL(url) }
        .onChange(of: economy.lastBoosterOverflow) { result in
            // "Storage full: +50 coins" (cap 9 per booster, doc 09 2.1).
            guard let r = result, r.overflowCoins > 0 else { return }
            router.showToast(LF("booster.overflow_toast", r.overflowCoins))
            economy.lastBoosterOverflow = nil
        }
    }
}

/// Maps an overlay to its view.
struct OverlayHost: View {
    let overlay: Overlay
    private var router: AppRouter { AppRouter.shared }

    var body: some View {
        let close = { router.dismiss(overlay) }
        switch overlay {
        case .levelStart(let req):
            LevelStartPopup(request: req, onClose: close)
        case .livesEmpty(let req):
            LivesEmptyView(retry: req, onClose: close)
        case .packOpen:
            PackOpenView(onClose: close)
        case .paintingComplete(let id):
            PaintingCompleteView(paintingId: id, onClose: close)
                .onAppear { OnboardingDirector.shared.tutorialStep(7, name: "painting_scene") }
        case .paintingDetail(let id):
            PaintingDetailView(paintingId: id, onClose: close)
        case .albumSet(let id):
            AlbumSetView(setId: id, onClose: close)
        case .cardDetail(let id):
            CardDetailView(cardId: id, onClose: close)
        case .starChest:
            StarChestView(onClose: close)
        case .event(let id):
            EventDetailHost(eventId: id, onClose: close)
        case .adLadder:
            AdLadderView(onClose: close)
        case .dailyReward:
            DailyRewardView(onClose: close)
        case .dailyTasks:
            DailyTasksView(onClose: close)
        case .dailyPuzzle:
            DailyPuzzleView(onClose: close)
        case .shop(let source):
            ShopView(source: source, onClose: close)
                .museumBackground()
        case .offer(let offer):
            OfferPopup(offer: offer, onClose: close)
        case .settings:
            SettingsView(onClose: close)
        case .profile:
            ProfileView(onClose: close)
        case .achievements:
            AchievementsView(onClose: close)
        case .luckyWheel:
            LuckyWheelView(onClose: close)
        case .leaderboards:
            LeaderboardView(onClose: close)
        case .support(let topic):
            SupportView(preset: topic, onClose: close)
        case .surpriseChest:
            SurpriseChestView(onClose: close)
        case .notificationsAsk:
            NotificationsAskView(onClose: close)
        default:
            OverlayHostV2(overlay: overlay, onClose: close)
        }
    }
}

/// v2 screens (split from OverlayHost to keep each switch small for the type checker).
struct OverlayHostV2: View {
    let overlay: Overlay
    let onClose: () -> Void

    var body: some View {
        switch overlay {
        case .levelMap:
            LevelMapScreen(onClose: onClose)
        case .today:
            TodayView(onClose: onClose)
        case .museumTask(let id):
            MuseumTaskSheet(taskId: id, onClose: onClose)
        case .beat(let id):
            BeatSceneView(beat: id, onClose: onClose)
        case .preLevel(let scene, let req):
            PreLevelSceneView(scene: scene, request: req, onClose: onClose)
        case .story(let beat, let n):
            StoryDialogView(beat: beat, onDone: { AppRouter.shared.finishStory(n) })
        case .mechanicIntro(let m, let n):
            MechanicIntroView(mechanic: m, onDone: { AppRouter.shared.finishStory(n) })
        case .roomOpened(let id):
            RoomOpenedScene(roomId: id, onClose: onClose)
        case .goldenDoors:
            GoldenDoorsTeaserScene(onClose: onClose)
        case .goldenHall:
            GoldenHallView(onClose: onClose)
        case .showcaseItem(let id):
            ShowcaseItemView(itemId: id, onClose: onClose)
        case .skinReveal(let id):
            SkinRevealView(itemId: id, onClose: onClose)
        case .photoNew:
            PhotoNewView(onClose: onClose)
        case .photoDetail(let id):
            PhotoDetailView(photoId: id, onClose: onClose)
        case .photoComplete(let id):
            PhotoCompleteView(photoId: id, onClose: onClose)
        case .photoChallenge(let link):
            PhotoChallengeView(link: link, onClose: onClose)
        case .purchaseReward(let reward):
            PurchaseRewardView(reward: reward, onClose: onClose)
        default:
            EmptyView()
        }
    }
}

// MARK: - Splash

struct SplashView: View {
    let progress: Double
    @State private var bob = false
    @State private var shown = false
    /// Paces the bar over the minimum splash time (2.8 s) so it fills smoothly instead of jumping.
    @State private var paced: Double = 0

    var body: some View {
        if let bg = UIKitArt.image("splash_bg") {
            keyArt(bg)
        } else {
            legacy
        }
    }

    /// Key art (splash_bg: museum hall, five bugs restoring a painting; its top 30% is left calm for the title),
    /// the title in Yeseva gold, a slim walnut-and-gold loading bar near the bottom. Fades in once; the route
    /// change fades it out into the game.
    private func keyArt(_ bg: UIImage) -> some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            GeometryReader { geo in
                Image(uiImage: bg).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
            }
            .ignoresSafeArea()
            // Darken only the title band and the bar band so the art stays bright in the middle.
            LinearGradient(stops: [.init(color: Color.black.opacity(0.45), location: 0),
                                   .init(color: Color.black.opacity(0), location: 0.3),
                                   .init(color: Color.black.opacity(0), location: 0.75),
                                   .init(color: Color.black.opacity(0.55), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 6) {
                Text(L("app.title"))
                    .font(Theme.heading(46))
                    .foregroundColor(Theme.goldLight)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                    .shadow(color: Color(hex: "#2A140A"), radius: 0, x: 0, y: 3)
                    .shadow(color: Color.black.opacity(0.6), radius: 8, x: 0, y: 2)
                    .padding(.horizontal, 24)
                    .padding(.top, 36)
                Spacer()
                KitProgressBar(value: min(progress, paced), fill: .gold, height: 14)
                    .frame(width: 200)
                Text(L("splash.loading"))
                    .font(Theme.captionFont)
                    .foregroundColor(Color.white.opacity(0.8))
                    .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
                    .padding(.bottom, 28)
            }
            .opacity(shown ? 1 : 0)
        }
        .onAppear {
            Analytics.screen("splash")
            withAnimation(.easeOut(duration: 0.5)) { shown = true }
            withAnimation(.easeInOut(duration: 2.6)) { paced = 1 }
        }
    }

    private var legacy: some View {
        VStack(spacing: 22) {
            Spacer()
            ZStack {
                Circle()
                    .fill(Theme.creamGradient)
                    .frame(width: 170, height: 170)
                    .overlay(Circle().strokeBorder(Theme.goldFrameGradient, lineWidth: 6))
                    .shadow(color: .black.opacity(0.4), radius: 10, x: 0, y: 6)
                BugShape(species: .ladybug, art: Species.ladybug.defaultArt, legPhase: bob ? 0.6 : -0.6)
                    .frame(width: 120, height: 120)
                    .rotationEffect(.degrees(bob ? 4 : -4))
                    .offset(y: bob ? -4 : 4)
            }
            VStack(spacing: 4) {
                Text(L("app.title"))
                    .font(Theme.display(38))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(Theme.goldLight)
                    .shadow(color: Theme.goldDark, radius: 0, x: 0, y: 3)
                Text(L("app.slogan"))
                    .font(Theme.font(17, .semibold))
                    .foregroundColor(Theme.textOnDarkSoft)
            }
            .multilineTextAlignment(.center)
            Spacer()
            ProgressBar(value: progress, height: 16, tint: Theme.accent)
                .frame(width: 220)
            Text(L("splash.loading"))
                .font(Theme.captionFont)
                .foregroundColor(Theme.textOnDarkSoft)
                .padding(.bottom, 40)
        }
        .padding()
        .onAppear {
            Analytics.screen("splash")
            withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { bob = true }
        }
    }
}

// MARK: - Consent

struct ConsentView: View {
    @State private var working = false

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            HStack(spacing: -16) {
                ForEach([Species.ant, .bee, .ladybug], id: \.self) { s in
                    BugShape(species: s)
                        .frame(width: 80, height: 80)
                }
            }
            VStack(spacing: 12) {
                Text(L("consent.title"))
                    .font(Theme.display(26))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(Theme.ink)
                Text(L("consent.body"))
                    .font(Theme.bodyFont)
                    .foregroundColor(Theme.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 16) {
                    Link(L("settings.privacy"), destination: AppLinks.privacyPolicy)
                    Link(L("settings.terms"), destination: AppLinks.terms)
                }
                .font(Theme.captionFont)
                .foregroundColor(Theme.accentDark)
                PrimaryButton(working ? L("common.wait") : L("consent.continue"), systemImage: "checkmark.seal.fill",
                              kind: .green, fullWidth: true) {
                    guard !working else { return }
                    working = true
                    Task { @MainActor in
                        await ConsentService.shared.gatherConsent()
                        working = false
                        AppRouter.shared.consentFinished()
                    }
                }
            }
            .creamPanel()
            .padding(.horizontal, 24)
            Spacer()
        }
        .onAppear { Analytics.screen("consent") }
    }
}

/// Plain backdrop behind the tutorial game.
struct TutorialBackdrop: View {
    var body: some View {
        MuseumBackground()
            .onAppear {
                Analytics.screen("tutorial")
                AppRouter.shared.startTutorial()
            }
    }
}

// MARK: - Notifications explainer

struct NotificationsAskView: View {
    let onClose: () -> Void

    var body: some View {
        Popup(title: L("notif.title"), onClose: onClose) {
            VStack(spacing: 14) {
                PaintedGlyph(systemName: "bell.badge.fill")
                    .font(.system(size: 44, weight: .bold))
                    .foregroundColor(Theme.accent)
                Text(L("notif.body"))
                    .font(Theme.bodyFont)
                    .foregroundColor(Theme.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                PrimaryButton(L("notif.allow"), systemImage: "bell.fill", kind: .green, fullWidth: true) {
                    Task { @MainActor in
                        _ = await NotificationsService.shared.requestPermission()
                        onClose()
                    }
                }
                Button(L("common.later")) {
                    SaveStore.shared.update { $0.notificationsAsked = true }
                    onClose()
                }
                .font(Theme.font(16, .bold))
                .foregroundColor(Theme.inkSoft)
            }
        }
    }
}
