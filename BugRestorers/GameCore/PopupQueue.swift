//
//  PopupQueue.swift
//  GameCore
//
//  docs/09 7.3-7.4, docs/10 1.1: badges only on things to claim or do right now (count only for claimable
//  things, at most 2 on the home screen, "today" first); at most one automatic popup at session start
//  (priority: unclaimed purchase > daily reward > event ending > offer); after a win at most one item
//  (pack / feature / museum task / beat ...), never after a fail and never over "Save the attempt".
//

import Foundation
import Combine

// MARK: - Badges

enum BadgePlace: String, CaseIterable {
    case today, museumTask, collections, events, shop, pass, album, skins, photo
}

enum BadgeValue: Equatable {
    case none, dot, count(Int)
    var isVisible: Bool { self != .none }
}

@MainActor
final class Badges: ObservableObject {
    static let shared = Badges()

    private let store: SaveStore
    private var cancellables = Set<AnyCancellable>()
    /// Places the player opened this session (count -> dot).
    private var visited: Set<BadgePlace> = []
    /// Day of the last shop dot (once per day).
    private var shopDotDay: String = ""

    init(store: SaveStore? = nil) {
        self.store = store ?? SaveStore.shared
        self.store.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    /// Raw claimable amount of a place (0 = nothing to claim / do).
    func claimable(_ p: BadgePlace) -> Int {
        let gate = FeatureGate.shared
        switch p {
        case .today:
            guard gate.isRevealed(.today) else { return 0 }
            let d = DailySystems.shared
            var n = d.canClaimDailyReward ? 1 : 0
            n += d.unclaimedDoneTasks
            if gate.isRevealed(.adLadder) {
                n += d.claimableLadderSteps.count
                if d.canOpenAdChest { n += 1 }
            }
            return n
        case .museumTask:
            guard gate.isRevealed(.museum) else { return 0 }
            let m = Museum.shared
            if m.introTaskPending { return 1 }
            if let t = m.currentTask, m.canPerform(t) { return 1 }
            return m.cashUnlocked && m.cash >= m.cashCap ? 1 : 0
        case .collections:
            guard gate.isRevealed(.collections) else { return 0 }
            return claimable(.album) + (Economy.shared.totalPendingPacks) + claimable(.skins) + claimable(.photo)
        case .album:
            return Album.shared.unseenCount
        case .skins:
            return Showcase.shared.dreamReached ? 1 : 0
        case .photo:
            guard gate.isRevealed(.photo) else { return 0 }
            return PhotoStudio.shared.freeLeftThisWeek > 0 && PhotoStudio.shared.photos.isEmpty ? 1 : 0
        case .events:
            guard gate.isRevealed(.events) else { return 0 }
            let le = LiveEvents.shared
            var n = le.activeEvents.reduce(0) { $0 + le.claimableTiers(for: $1).count }
            if le.tutorialRaceReady { n += 1 }
            if le.race?.finalPlace != nil && le.race?.rewardClaimed == false { n += 1 }
            return n
        case .pass:
            guard gate.isRevealed(.pass) else { return 0 }
            return Passes.shared.monthlyClaimableCount + Passes.shared.yearClaimableCount
        case .shop:
            guard gate.isRevealed(.shop) else { return 0 }
            return Economy.shared.canClaimVIPDaily ? 1 : 0
        }
    }

    /// Count only for claimable things; a visited place with something left is a dot; the shop gets a dot once a day.
    func badge(_ p: BadgePlace) -> BadgeValue {
        let n = claimable(p)
        guard n > 0 else { return .none }
        switch p {
        case .shop:
            let today = DayKey.key(for: Date())
            if visited.contains(.shop) && shopDotDay == today { return .none }
            return .dot
        case .museumTask, .skins, .photo:
            return .dot
        default:
            return visited.contains(p) ? .dot : .count(n)
        }
    }

    /// Places with a badge on the home screen: at most RC `home_badges_max` (2), "today" first.
    func homeBadges() -> [BadgePlace] {
        let maxN = max(0, RemoteConfigService.shared.int(.homeBadgesMax))
        let order: [BadgePlace] = [.today, .museumTask, .collections, .events, .pass, .shop]
        return Array(order.filter { badge($0).isVisible }.prefix(maxN))
    }

    /// Update 1.1 menu hop context, set by the home hall (MuseumView): the Today medallion is on screen (not on a
    /// locked hall) and the museum task's restore button is ready (it pulses). Off the home hall: both false.
    @Published private(set) var homeTodayShown = true
    @Published private(set) var homeRestoreReady = false

    func setHomeMovers(todayShown: Bool, restoreReady: Bool) {
        if homeTodayShown != todayShown { homeTodayShown = todayShown }
        if homeRestoreReady != restoreReady { homeRestoreReady = restoreReady }
    }

    /// Update 1.1 menu hop: the single most important home button with something to claim right now (one
    /// mover per screen). A ready restore button (it pulses itself) is that mover: `.museumTask`, nothing hops.
    /// Otherwise the daily gift / Today first (only while its medallion is shown), then event rewards, then the
    /// shop's VIP gift.
    func hopPlace() -> BadgePlace? {
        if homeRestoreReady { return .museumTask }
        let order: [BadgePlace] = homeTodayShown ? [.today, .events, .shop] : [.events, .shop]
        return order.first { claimable($0) > 0 }
    }

    func markVisited(_ p: BadgePlace) {
        visited.insert(p)
        if p == .shop { shopDotDay = DayKey.key(for: Date()) }
        objectWillChange.send()
    }

    func newSession() { visited = [] }
}

// MARK: - Popups

enum PopupKind: String, CaseIterable {
    case unclaimedPurchase, dailyReward, eventEnding, offer, pack, featureUnlock, museumTaskReady, beat, boosterGift, parcel
    /// A story beat that follows a win (Story.swift: the hall's villain gives up); payload = the beat id.
    case story
}

struct PopupRequest: Identifiable, Equatable {
    let id: String
    let kind: PopupKind
    let payload: String?
    var priority: Int

    init(id: String, kind: PopupKind, payload: String? = nil, priority: Int? = nil) {
        self.id = id
        self.kind = kind
        self.payload = payload
        self.priority = priority ?? PopupQueue.priority(kind)
    }
}

@MainActor
final class PopupQueue: ObservableObject {
    static let shared = PopupQueue()

    /// Waiting after-win popups, highest priority first.
    @Published private(set) var pending: [PopupRequest] = []
    /// Session-start popups already shown in this session.
    private(set) var sessionStartShown: Int = 0
    /// Set by the UI while "Save the attempt" is on screen: blocks offers and popups.
    var rescueVisible: Bool = false
    /// Set by the UI after a fail (until the next win): nothing pops after a fail.
    var lastResultWasFail: Bool = false
    private var shownIds: Set<String> = []

    /// docs/09 7.4 (lower number = more important).
    nonisolated static func priority(_ k: PopupKind) -> Int {
        switch k {
        case .unclaimedPurchase: return 1
        case .dailyReward: return 2
        case .eventEnding: return 3
        case .offer: return 4
        case .pack: return 10
        case .featureUnlock: return 11
        case .story: return 9
        case .beat: return 12
        case .boosterGift: return 13
        case .museumTaskReady: return 14
        case .parcel: return 15
        }
    }

    /// The single session-start popup (RC `popup_session_start_max`), or nil. Counts the slot.
    func sessionStartPopup(candidates: [PopupRequest]) -> PopupRequest? {
        guard !rescueVisible else { return nil }
        guard sessionStartShown < max(0, RemoteConfigService.shared.int(.popupSessionStartMax)) else { return nil }
        guard let best = candidates.filter({ !shownIds.contains($0.id) }).min(by: { $0.priority < $1.priority }) else {
            return nil
        }
        sessionStartShown += 1
        shownIds.insert(best.id)
        return best
    }

    /// Queues an after-win popup (dedup by id).
    func enqueue(_ r: PopupRequest) {
        guard !shownIds.contains(r.id), !pending.contains(where: { $0.id == r.id }) else { return }
        pending.append(r)
        pending.sort { $0.priority < $1.priority }
    }

    /// At most one popup per win; nil while the rescue screen is visible or after a fail.
    func nextAfterWin() -> PopupRequest? {
        guard !rescueVisible, !lastResultWasFail, let first = pending.first else { return nil }
        pending.removeFirst()
        shownIds.insert(first.id)
        return first
    }

    func markShown(_ r: PopupRequest) {
        shownIds.insert(r.id)
        pending.removeAll { $0.id == r.id }
    }

    func newSession() {
        sessionStartShown = 0
        rescueVisible = false
        lastResultWasFail = false
        Badges.shared.newSession()
    }
}
