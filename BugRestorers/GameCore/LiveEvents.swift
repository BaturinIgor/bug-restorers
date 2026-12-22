//
//  LiveEvents.swift
//  GameCore
//
//  Live-ops events from Remote Config `events_schedule` (JSON array, UTC times).
//  The client decides what is active. Progress is stored in PlayerState.events.
//  Clock-tamper guard (ServerClock): when the device clock differs from server
//  time by more than 10 minutes, event rewards are held as "pending" instead of
//  being granted; they are granted later once the clock is correct.
//

import Foundation
import Combine

// MARK: - Generic JSON value (event params)

enum JSONValue: Codable, Equatable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case array([JSONValue])
    case object([String: JSONValue])
    case null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null; return }
        if let b = try? c.decode(Bool.self) { self = .bool(b); return }
        if let d = try? c.decode(Double.self) { self = .number(d); return }
        if let s = try? c.decode(String.self) { self = .string(s); return }
        if let a = try? c.decode([JSONValue].self) { self = .array(a); return }
        if let o = try? c.decode([String: JSONValue].self) { self = .object(o); return }
        throw DecodingError.dataCorruptedError(in: c, debugDescription: "Unsupported JSON value")
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .number(let d): try c.encode(d)
        case .bool(let b): try c.encode(b)
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        case .null: try c.encodeNil()
        }
    }

    var doubleValue: Double? {
        switch self {
        case .number(let d): return d
        case .string(let s): return Double(s)
        case .bool(let b): return b ? 1 : 0
        default: return nil
        }
    }
    var intValue: Int? { doubleValue.map { Int($0) } }
    var stringValue: String? {
        if case .string(let s) = self { return s }
        if case .number(let d) = self { return String(d) }
        return nil
    }
    var arrayValue: [JSONValue]? {
        if case .array(let a) = self { return a }
        return nil
    }
}

// MARK: - Event definitions

enum LiveEventType: String, Codable, CaseIterable {
    case race
    case puzzleEvent = "puzzle_event"
    case stamp
    case pass
    case double
    case special
    /// "Storeroom Secrets": brush dust off a 6x6 floor to uncover exhibits (LiveEventsDigBoard.swift).
    case dig
    /// "Museum Walk": a dice board loop, laps give rewards (LiveEventsDigBoard.swift).
    case board
    /// "Restorer's Workshop": merge items on a 7x9 workbench, fill orders (LiveEventsMerge.swift).
    case merge

    /// Screen id of the event screen.
    var screenId: String {
        switch self {
        case .race: return "event_race"
        case .puzzleEvent: return "event_puzzle"
        case .stamp: return "event_stamp"
        case .pass: return "event_pass"
        case .double: return "events"
        case .special: return "event_special"
        case .dig: return "event_dig"
        case .board: return "event_board"
        case .merge: return "event_merge"
        }
    }

    /// SF Symbol for event banners.
    var symbolName: String {
        switch self {
        case .race: return "flag.checkered"
        case .puzzleEvent: return "puzzlepiece.fill"
        case .stamp: return "seal.fill"
        case .pass: return "ticket.fill"
        case .double: return "rectangle.on.rectangle.angled"
        case .special: return "photo.artframe"
        case .dig: return "paintbrush.fill"
        case .board: return "dice.fill"
        case .merge: return "square.grid.3x3.fill"
        }
    }

    var title: String {
        switch self {
        case .race: return CoreLocale.text("event.race", fallback: "Race")
        case .puzzleEvent: return CoreLocale.text("event.mosaic", fallback: "Mosaic")
        case .stamp: return CoreLocale.text("event.stamps", fallback: "Stamps")
        case .pass: return CoreLocale.text("event.pass", fallback: "Season Pass")
        case .double: return CoreLocale.text("event.double", fallback: "Double Cards")
        case .special: return CoreLocale.text("event.special", fallback: "Masterpiece of the Week")
        case .dig: return CoreLocale.text("event.dig", fallback: "Storeroom Secrets")
        case .board: return CoreLocale.text("event.board", fallback: "Museum Walk")
        case .merge: return CoreLocale.text("event.merge", fallback: "Restorer's Workshop")
        }
    }

    /// One short word for narrow places (the home medallion caption); the full title everywhere else.
    var shortTitle: String {
        switch self {
        case .merge: return CoreLocale.text("event.merge.short", fallback: "Workshop")
        default: return title
        }
    }
}

struct LiveEventDef: Codable, Identifiable, Equatable {
    var id: String
    /// Raw type string from JSON (unknown types are ignored).
    var type: String
    var start: Date
    var end: Date
    var params: [String: JSONValue] = [:]

    var kind: LiveEventType? { LiveEventType(rawValue: type) }

    func isActive(at now: Date) -> Bool { now >= start && now < end }

    func int(_ key: String, _ fallback: Int) -> Int { params[key]?.intValue ?? fallback }
    func double(_ key: String, _ fallback: Double) -> Double { params[key]?.doubleValue ?? fallback }
    func doubles(_ key: String) -> [Double] { params[key]?.arrayValue?.compactMap { $0.doubleValue } ?? [] }
    func string(_ key: String) -> String? { params[key]?.stringValue }
}

extension LiveEventDef {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        type = try c.decode(String.self, forKey: .type)
        start = try c.decode(Date.self, forKey: .start)
        end = try c.decode(Date.self, forKey: .end)
        params = c.value(.params, [:])
    }
}

/// A reward tier of an event ("piece_10", "stamp_5", "free_7", "gold_7", "done", "place").
struct EventTier: Identifiable, Equatable {
    var id: String
    /// Progress needed (pieces, stamps, steps, fragments).
    var threshold: Int
    var reward: RewardBundle
    /// "main", "free" or "gold".
    var track: String
}

/// Progress change caused by one level win (for the win-screen animation).
struct EventUpdate: Identifiable, Equatable {
    var id: String { eventId }
    var eventId: String
    var type: LiveEventType
    var before: Int
    var after: Int
    var goal: Int
    /// Rewards granted by this update (empty if held pending by the clock guard).
    var rewards: RewardBundle
}

// MARK: - Server clock (anti-tamper)

@MainActor
final class ServerClock {
    static let shared = ServerClock()

    /// Allowed difference between device and server time.
    var tolerance: TimeInterval = 600
    /// server - device at the last sync (seconds).
    private(set) var serverOffset: TimeInterval? = nil
    private var anchorWall: Date? = nil
    private var anchorMono: UInt64? = nil
    private let storeRef: SaveStore?
    private var store: SaveStore { storeRef ?? SaveStore.shared }

    init(store: SaveStore? = nil) { self.storeRef = store }

    /// Reads server time from the HTTP Date header of a Google endpoint (called after RC fetch).
    func sync() async {
        guard let url = URL(string: "https://firebaseremoteconfig.googleapis.com/") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "HEAD"
        req.timeoutInterval = 5
        req.cachePolicy = .reloadIgnoringLocalCacheData
        let sent = Date()
        do {
            let (_, response) = try await URLSession.shared.data(for: req)
            let received = Date()
            guard let http = response as? HTTPURLResponse,
                  let header = http.value(forHTTPHeaderField: "Date"),
                  let serverDate = ServerClock.parseHTTPDate(header) else { return }
            let rtt = received.timeIntervalSince(sent)
            serverOffset = serverDate.addingTimeInterval(rtt / 2).timeIntervalSince(received)
            anchorWall = received
            anchorMono = ServerClock.monotonicNanos()
        } catch {
            // Offline: keep the previous anchor; the monotonic and max-seen checks still work.
        }
    }

    /// Best estimate of the real current time.
    var now: Date {
        if let off = serverOffset, let aw = anchorWall, let am = anchorMono {
            let mono = ServerClock.monotonicNanos()
            if mono >= am {
                return aw.addingTimeInterval(Double(mono - am) / 1e9 + off)
            }
        }
        return Date()
    }

    /// True when the device clock cannot be trusted (event rewards are blocked).
    var isTampered: Bool {
        let device = Date()
        if let off = serverOffset, abs(off) > tolerance { return true }
        if let aw = anchorWall, let am = anchorMono {
            let mono = ServerClock.monotonicNanos()
            if mono >= am {
                let expected = aw.addingTimeInterval(Double(mono - am) / 1e9)
                if abs(device.timeIntervalSince(expected)) > tolerance { return true }
            }
        }
        if device < store.state.maxSeenDate.addingTimeInterval(-tolerance) { return true }
        return false
    }

    /// Remembers the latest wall-clock time seen (detects moving the clock back between launches).
    func noteCurrentTime() {
        let d = Date()
        guard !isTampered, d > store.state.maxSeenDate.addingTimeInterval(60) else { return }
        store.update { $0.maxSeenDate = d }
    }

    nonisolated static func monotonicNanos() -> UInt64 {
        // CLOCK_MONOTONIC on Darwin keeps counting during sleep and ignores wall-clock changes.
        clock_gettime_nsec_np(CLOCK_MONOTONIC)
    }

    nonisolated static func parseHTTPDate(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "GMT")
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return f.date(from: s)
    }
}

// MARK: - LiveEvents

@MainActor
final class LiveEvents: ObservableObject {
    static let shared = LiveEvents()

    /// All events from Remote Config with a known type.
    @Published private(set) var schedule: [LiveEventDef] = []
    /// Event progress produced by the last level win (win-screen animation).
    @Published private(set) var lastWinUpdates: [EventUpdate] = []

    let store: SaveStore
    let rc: RemoteConfigService
    private let economyRef: Economy?
    var economy: Economy { economyRef ?? Economy.shared }
    let clock: ServerClock
    private var cancellables = Set<AnyCancellable>()
    private var timer: Timer?
    /// Fixed "now" for tests.
    var nowOverride: Date? = nil

    init(store: SaveStore? = nil, rc: RemoteConfigService? = nil, economy: Economy? = nil, clock: ServerClock? = nil) {
        self.store = store ?? SaveStore.shared
        self.rc = rc ?? RemoteConfigService.shared
        self.economyRef = economy
        self.clock = clock ?? ServerClock.shared
        self.autoCalendar = (store == nil)
        reloadSchedule()
        self.rc.$revision
            .dropFirst()
            .sink { [weak self] _ in self?.reloadSchedule() }
            .store(in: &cancellables)
        self.store.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        CoreBus.signals
            .sink { [weak self] signal in self?.handle(signal) }
            .store(in: &cancellables)
    }

    /// Starts the periodic refresh (race finalization, clock bookkeeping). Call at launch.
    func start() {
        guard timer == nil else { return }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    // MARK: Time

    /// Trusted current time (server-corrected when available).
    var now: Date { nowOverride ?? clock.now }

    /// True while event rewards are blocked by the clock guard.
    var rewardsBlocked: Bool { nowOverride == nil && clock.isTampered }

    // MARK: Schedule

    func reloadSchedule() {
        let all = rc.json(.eventsSchedule, as: [LiveEventDef].self) ?? []
        let fromRC = all.filter { $0.kind != nil && $0.end > $0.start }.sorted { $0.start < $1.start }
        // Rolling calendar (EventCalendar.swift): RC first, the generated weekly rotation fills the gaps.
        calendarWeek = EventCalendar.weekIndex(of: now)
        // Round 14: the rotation's pass stays beside a seasonal mini-game (RC `events_calendar`).
        let seasonalPass = rc.object(.eventsCalendar).bool("pass_in_seasonal_weeks", false)
        schedule = autoCalendar ? EventCalendar.merged(rc: fromRC, now: now, passInSeasonalWeeks: seasonalPass) : fromRC
    }

    /// Fills weeks without RC events from `EventCalendar` (on for the app; injected test stores opt in).
    var autoCalendar: Bool = false {
        didSet { if autoCalendar != oldValue { reloadSchedule() } }
    }
    /// ISO week (EventCalendar.weekIndex) the schedule was built for; `refresh()` rebuilds on a new week.
    private var calendarWeek = Int.min

    /// Events running now, soonest-ending first.
    var activeEvents: [LiveEventDef] {
        let t = now
        return schedule.filter { $0.isActive(at: t) }.sorted { $0.end < $1.end }
    }

    /// Events starting within `withinDays`, soonest first.
    func upcomingEvents(withinDays days: Double = 7) -> [LiveEventDef] {
        let t = now
        return schedule.filter { $0.start > t && $0.start < t.addingTimeInterval(days * 86_400) }
    }

    func activeEvents(of type: LiveEventType) -> [LiveEventDef] { activeEvents.filter { $0.kind == type } }
    var activePass: LiveEventDef? { activeEvents(of: .pass).first }
    var isDoubleCardsActive: Bool { !activeEvents(of: .double).isEmpty }
    func event(id: String) -> LiveEventDef? { schedule.first { $0.id == id } }
    func timeLeft(_ e: LiveEventDef) -> TimeInterval { max(0, e.end.timeIntervalSince(now)) }

    /// Review round 13: the end of `e` on the device clock, from the same event clock as `timeLeft` (server-checked
    /// `now`), so the home medallion, the events hub and the event screen always count down the same time.
    func displayEnd(_ e: LiveEventDef) -> Date { Date().addingTimeInterval(timeLeft(e)) }

    // MARK: Progress

    func progress(for e: LiveEventDef) -> EventProgress {
        store.state.events[e.id] ?? EventProgress(eventId: e.id, type: e.type)
    }

    /// Goal of an event (pieces / stamps / pass steps / fragments / race levels).
    func goal(for e: LiveEventDef) -> Int {
        switch e.kind {
        case .race: return e.int("goal", 15)   // event params (RC) override; 15 = the calendar's weekend race (20 in 20 h was out of reach for F2P)
        case .puzzleEvent: return e.int("pieces", 25)
        case .stamp: return e.int("stamps", 10)
        case .pass: return e.int("steps", 30)
        case .special: return e.int("goal", 9)
        case .dig: return DigRules.floors(e)
        case .board: return BoardRules.lapsGoal(e)
        case .merge: return MergeRules.goal
        case .double, .none: return 0
        }
    }

    /// Current progress value in goal units (pass: steps reached).
    func progressValue(for e: LiveEventDef) -> Int {
        let p = progress(for: e)
        if e.kind == .pass { return min(goal(for: e), p.progress / max(1, e.int("tokens_per_step", 3))) }
        if e.kind == .race { return store.state.race?.eventId == e.id ? (store.state.race?.playerProgress ?? 0) : 0 }
        return min(goal(for: e), p.progress)
    }

    /// Logs event_seen once per event (call when the banner / screen is shown).
    func markSeen(_ e: LiveEventDef) {
        guard !progress(for: e).seen else { return }
        mutate(e) { $0.seen = true }
        Analytics.log(.eventSeen(eventId: e.id, eventType: e.type))
    }

    func isJoined(_ e: LiveEventDef) -> Bool { progress(for: e).joined }

    /// Joins an event (race: creates the bots). Logs event_join.
    func join(_ e: LiveEventDef) {
        guard e.isActive(at: now), !isJoined(e) else { return }
        let joinTime = now
        mutate(e) { p in
            p.joined = true
            p.joinedAt = joinTime
            p.seen = true
        }
        Analytics.log(.eventJoin(eventId: e.id, eventType: e.type))
        switch e.kind {
        case .race:
            // Two races a week now (Tue-Thu + weekend): a finished, unclaimed earlier race is paid out
            // before the new one replaces it, so its reward is never lost.
            if let old = race, old.eventId != e.id {
                if old.finalPlace == nil && old.endsAt <= joinTime { finalizeRace(at: old.endsAt) }
                if race?.finalPlace != nil && race?.rewardClaimed == false { _ = claimRaceReward() }
            }
            let pace = RaceBots.averagePace(durations: store.state.recentLevelDurations)
            let players = max(2, e.int("players", 5))
            let skills = e.doubles("bot_skill")
            let raceGoal = goal(for: e)
            let bots = RaceBots.makeBots(eventId: e.id, count: players - 1,
                                         skills: skills.isEmpty ? [0.6, 0.8, 1.0, 1.2] : skills,
                                         basePaceSec: pace, goal: raceGoal)
            store.update { s in
                s.race = RaceState(eventId: e.id, joinedAt: joinTime, endsAt: e.end, goal: raceGoal,
                                   basePaceSec: pace, bots: bots)
            }
        case .pass:
            if store.state.purchases.pendingPassGold {
                mutate(e) { $0.goldTrack = true }
                store.update { $0.purchases.pendingPassGold = false }
            }
            if store.state.purchases.pendingPassPlatinum {
                store.update { $0.purchases.pendingPassPlatinum = false }
                applyPlatinum(e)
            }
        default:
            break
        }
    }

    // MARK: Tiers & rewards

    /// All reward tiers of an event.
    func tiers(for e: LiveEventDef) -> [EventTier] {
        var out: [EventTier] = []
        let winter = e.theme == EventCalendar.winterTheme
        switch e.kind {
        case .puzzleEvent:
            let g = goal(for: e)
            for t in stride(from: 5, to: g, by: 5) {
                let r: RewardBundle
                switch (t / 5) % 4 {
                case 1: r = .coins(100)
                case 2: r = RewardBundle.coins(100) + .booster(.ladybug, 1)
                case 3: r = .pack(.common)
                default: r = RewardBundle.coins(200) + .booster(.magnifier, 1)
                }
                out.append(EventTier(id: "piece_\(t)", threshold: t, reward: r, track: "main"))
            }
            var doneReward = RewardBundle.coins(500)
            doneReward.exclusiveCard = true
            // Winter Tale grand prize: won by play only, never sold.
            if winter { doneReward = doneReward + .skin(EventCalendar.winterEventSkin) }
            out.append(EventTier(id: "done", threshold: g, reward: doneReward, track: "main"))
        case .stamp:
            let g = goal(for: e)
            for k in 1...max(1, g) {
                var r: RewardBundle
                if k == g { r = RewardBundle.pack(.gold) + .coins(1_000) } else if k == 5 { r = .pack(.rare) } else { r = .coins(150) }
                if k == g && winter { r = r + .skin(EventCalendar.winterEventSkin) }
                out.append(EventTier(id: "stamp_\(k)", threshold: k, reward: r, track: "main"))
            }
        case .pass:
            let steps = goal(for: e)
            let boosters = BoosterID.legacy
            // docs/09 1.7 / docs/10 5.3: an epic skin on the gold track (RC pass_tracks.gold.skin_at, 30)
            let goldSkinAt = rc.object(.passTracks).object("gold").int("skin_at", 30)
            for k in 1...max(1, steps) {
                var free: RewardBundle
                if k % 10 == 0 { free = .pack(.rare) }
                else if k % 5 == 0 { free = RewardBundle.pack(.common) + .gems(5) }
                else if k % 3 == 0 { free = .booster(boosters[(k / 3) % boosters.count], 1) }
                else { free = .coins(50 + 5 * k) }
                // Winter Tale grand prize on the FREE track's last step: reachable by play, never sold.
                if k == steps && winter { free = free + .skin(EventCalendar.winterPassSkin) }
                out.append(EventTier(id: "free_\(k)", threshold: k, reward: free, track: "free"))
                var gold: RewardBundle
                if k == steps { gold = .pack(.gold); gold.exclusiveCard = true }
                else if k % 10 == 0 { gold = .pack(.gold) }
                else if k % 5 == 0 { gold = RewardBundle.pack(.rare) + .gems(15) }
                else if k % 2 == 0 { gold = .booster(boosters[k % boosters.count], 2) }
                else { gold = .coins(150) }
                if k == min(goldSkinAt, steps) { gold = gold + .skin(SkinCatalog.passSkinId(eventId: e.id) + "_epic") }
                out.append(EventTier(id: "gold_\(k)", threshold: k, reward: gold, track: "gold"))
                // Platinum track (event_pass_platinum / event_pass_upgrade): gems, gold packs, the season skin.
                let plat: RewardBundle
                if k == steps { plat = RewardBundle.gems(100) + .pack(.gold) + .skin(SkinCatalog.passSkinId(eventId: e.id)) }
                else if k % 10 == 0 { plat = RewardBundle.pack(.gold) + .gems(30) }
                else if k % 5 == 0 { plat = .gems(40) }
                else if k % 2 == 0 { plat = .gems(10) }
                else { plat = RewardBundle.booster(boosters[k % boosters.count], 2) + .coins(300) }
                out.append(EventTier(id: "platinum_\(k)", threshold: k, reward: plat, track: "platinum"))
            }
        case .special:
            let g = goal(for: e)
            for k in 1..<max(1, g) {
                out.append(EventTier(id: "frag_\(k)", threshold: k, reward: .coins(50), track: "main"))
            }
            var doneReward = RewardBundle.coins(500)
            doneReward.exclusiveCard = true
            out.append(EventTier(id: "done", threshold: g, reward: doneReward, track: "main"))
        case .race:
            // Top places also give gems (RC `gems_race_places`, default [30, 10, 0]: gold pack + 30 for the winner, F2P review r11).
            let placeGems = rc.json(.gemsRacePlaces, as: [Int].self) ?? [30, 10, 0]
            func g(_ i: Int) -> RewardBundle { i < placeGems.count && placeGems[i] > 0 ? .gems(placeGems[i]) : .empty }
            out.append(EventTier(id: "place_1", threshold: 1, reward: RewardBundle.pack(.gold) + g(0), track: "main"))
            out.append(EventTier(id: "place_2", threshold: 2, reward: RewardBundle.pack(.rare) + g(1), track: "main"))
            out.append(EventTier(id: "place_3", threshold: 3, reward: RewardBundle.coins(300) + g(2), track: "main"))
        case .dig:
            out += digTiers(e)
        case .board:
            out += boardTiers(e)
        case .merge:
            out += mergeTiers(e)
        case .double, .none:
            break
        }
        return out
    }

    /// Tiers reached but not granted yet (pass steps, or rewards held by the clock guard).
    func claimableTiers(for e: LiveEventDef) -> [EventTier] {
        let p = progress(for: e)
        return tiers(for: e).filter { p.pendingTiers.contains($0.id) && !p.claimedTiers.contains($0.id) }
    }

    /// Claims one pass step (`track` "free", "gold" or "platinum"). Logs pass_tier_claim. Nil if not claimable.
    func claimPassStep(_ e: LiveEventDef, step: Int, track: String) -> RewardBundle? {
        guard e.kind == .pass else { return nil }
        let tierId = "\(track)_\(step)"
        guard let tier = tiers(for: e).first(where: { $0.id == tierId }) else { return nil }
        let p = progress(for: e)
        guard progressValue(for: e) >= step, !p.claimedTiers.contains(tierId) else { return nil }
        if track == "gold" && !(p.goldTrack || p.platinumTrack) { return nil }
        if track == "platinum" && !p.platinumTrack { return nil }
        guard !rewardsBlocked else {
            Analytics.log(.errorShown(kind: "clock", code: "tamper"))
            return nil
        }
        mutate(e) { q in
            q.claimedTiers.append(tierId)
            q.pendingTiers.removeAll { $0 == tierId }
        }
        grantTier(e, tier)
        Analytics.log(.passTierClaim(passType: "season", passId: e.id, tier: step, track: track))
        if step >= goal(for: e) { completeIfNeeded(e, place: 0) }
        return tier.reward
    }

    /// Grants every pending tier of an event (when the clock guard is clear). Returns the sum.
    @discardableResult
    func claimPending(_ e: LiveEventDef) -> RewardBundle {
        guard !rewardsBlocked else {
            Analytics.log(.errorShown(kind: "clock", code: "tamper"))
            return .empty
        }
        var total = RewardBundle()
        for tier in claimableTiers(for: e) where e.kind != .pass {
            mutate(e) { q in
                q.claimedTiers.append(tier.id)
                q.pendingTiers.removeAll { $0 == tier.id }
            }
            grantTier(e, tier)
            total = total + tier.reward
        }
        return total
    }

    /// Buys the gold track for the active pass (StoreService calls this). False if no pass is active.
    @discardableResult
    func activatePassGold() -> Bool {
        guard let pass = activePass else { return false }
        if !isJoined(pass) { join(pass) }
        mutate(pass) { $0.goldTrack = true }
        return true
    }

    /// Platinum track (event_pass_platinum, or event_pass_upgrade over gold) for the active pass:
    /// unlocks gold + platinum and skips `season_pass_platinum_skip` tiers. False if no pass is active.
    @discardableResult
    func activatePassPlatinum() -> Bool {
        guard let pass = activePass else { return false }
        if !isJoined(pass) { join(pass) }
        applyPlatinum(pass)
        return true
    }

    func hasGoldTrack(_ e: LiveEventDef) -> Bool { let p = progress(for: e); return p.goldTrack || p.platinumTrack }
    func hasPlatinumTrack(_ e: LiveEventDef) -> Bool { progress(for: e).platinumTrack }

    /// Gem price of one tier skip (RC `gems_pass_skip_tier`).
    var passSkipCostGems: Int { max(1, rc.int(.gemsPassSkipTier)) }

    /// Buys the next tier of a pass for gems. False when the pass is finished, inactive or gems are short.
    @discardableResult
    func skipPassTierWithGems(_ e: LiveEventDef) -> Bool {
        guard e.kind == .pass, e.isActive(at: now), progressValue(for: e) < goal(for: e) else { return false }
        let cost = passSkipCostGems
        guard economy.spend(.gems, cost, item: "pass_skip") else { return false }
        if !isJoined(e) { join(e) }
        let tps = max(1, e.int("tokens_per_step", 3))
        let need = tps - (progress(for: e).progress % tps)
        mutate(e) { $0.tiersSkipped += 1 }
        addPassTokens(e, need)
        Analytics.log(.passTierSkip(passId: e.id, tier: progressValue(for: e), gems: cost))
        return true
    }

    private func applyPlatinum(_ pass: LiveEventDef) {
        let already = progress(for: pass).platinumTrack
        mutate(pass) { p in
            p.goldTrack = true
            p.platinumTrack = true
        }
        guard !already else { return }
        let skip = max(0, rc.int(.seasonPassPlatinumSkip))
        let tps = max(1, pass.int("tokens_per_step", 3))
        if skip > 0 { addPassTokens(pass, skip * tps) }
    }

    // MARK: Race

    /// The player's race (active or finished but unclaimed).
    var race: RaceState? { store.state.race }

    /// Standings for the race screen.
    func raceStandings() -> [RaceEntry] {
        guard let r = race else { return [] }
        let name = store.state.settings.playerName.isEmpty ? CoreLocale.text("race.you", fallback: "You") : store.state.settings.playerName
        let avatar = RaceBots.playerAvatar(playerId: store.state.playerId, name: name)
        return RaceBots.standings(r, playerName: name, playerAvatar: avatar, now: now)
    }

    /// Reward for the final place (1: gold pack, 2: rare pack, 3: coins). Nil if not finished / already claimed.
    func claimRaceReward() -> RewardBundle? {
        guard let r = race, let place = r.finalPlace, !r.rewardClaimed else { return nil }
        let e = event(id: r.eventId) ?? LiveEventDef(id: r.eventId, type: "race", start: r.joinedAt, end: r.endsAt)
        guard !rewardsBlocked else {
            Analytics.log(.errorShown(kind: "clock", code: "tamper"))
            return nil
        }
        store.update { $0.race?.rewardClaimed = true }
        guard let tier = tiers(for: e).first(where: { $0.id == "place_\(place)" }) else { return .empty }
        mutate(e) { $0.claimedTiers.append(tier.id) }
        grantTier(e, tier)
        return tier.reward
    }

    /// Removes a finished and claimed race (UI "Close").
    func dismissFinishedRace() {
        guard let r = race, r.finalPlace != nil else { return }
        store.update { $0.race = nil }
    }

    // MARK: Hooks

    /// Adds progress to a "special" (game) event, e.g. one Masterpiece fragment restored.
    func addSpecialProgress(eventId: String, amount: Int = 1) {
        guard let e = event(id: eventId), e.kind == .special, e.isActive(at: now) else { return }
        if !isJoined(e) { join(e) }
        _ = advance(e, by: amount)
    }

    /// Periodic housekeeping: finalizes ended races, notes the clock.
    func refresh() {
        clock.noteCurrentTime()
        if autoCalendar && EventCalendar.weekIndex(of: now) != calendarWeek { reloadSchedule() }
        if let r = race, r.finalPlace == nil, now >= r.endsAt {
            finalizeRace(at: r.endsAt)
        }
        refreshTutorialRace()
        objectWillChange.send()
    }

    // MARK: Private

    private func handle(_ signal: CoreSignal) {
        switch signal {
        case .levelWon:
            lastWinUpdates = onLevelWin()
            onTutorialRaceWin()
        case .levelReplayed:
            // A replay without a star gain progresses no event (replay farm guard).
            lastWinUpdates = []
        case .tokensEarned(let n):
            onTokens(n)
        case .purchaseCompleted:
            onPurchase()
        default:
            break
        }
    }

    private func onLevelWin() -> [EventUpdate] {
        var updates: [EventUpdate] = []
        for e in activeEvents {
            guard let kind = e.kind else { continue }
            switch kind {
            case .race:
                guard var r = race, r.eventId == e.id, r.finalPlace == nil else { continue }
                let before = r.playerProgress
                r.playerProgress = min(r.goal, r.playerProgress + 1)
                if r.playerProgress >= r.goal && r.playerFinishedAt == nil { r.playerFinishedAt = now }
                let updated = r
                store.update { $0.race = updated }
                Analytics.log(.eventProgress(eventId: e.id, progress: updated.playerProgress, goal: updated.goal))
                if updated.playerFinishedAt != nil { finalizeRace(at: updated.playerFinishedAt ?? now) }
                updates.append(EventUpdate(eventId: e.id, type: kind, before: before, after: updated.playerProgress,
                                           goal: updated.goal, rewards: .empty))
            case .puzzleEvent:
                if !isJoined(e) { join(e) }
                let pieces = 1 + Int(RaceBots.fnv1a("\(e.id)-\(progress(for: e).progress)-\(store.state.levelsCompletedTotal)") % 3)
                if let u = advance(e, by: pieces) { updates.append(u) }
            case .stamp:
                if !isJoined(e) { join(e) }
                let perStamp = max(1, e.int("wins_per_stamp", 10))
                var stampEarned = false
                mutate(e) { p in
                    p.winsTowardStamp += 1
                    if p.winsTowardStamp >= perStamp {
                        p.winsTowardStamp = 0
                        stampEarned = true
                    }
                }
                if stampEarned, let u = advance(e, by: 1) { updates.append(u) }
            case .pass:
                if !isJoined(e) { join(e) }
            case .dig, .board, .merge:
                onDigBoardWin(e)
            case .special, .double:
                break
            }
        }
        return updates
    }

    private func onTokens(_ n: Int) {
        guard let pass = activePass else {
            // No pass running: tokens would be dead currency, so they convert to coins
            // (RC `event_tokens_to_coins` coins per token, default 5).
            let rate = max(0, rc.int(.eventTokensToCoins))
            if n > 0 && rate > 0 { economy.earn(.coins, n * rate, source: .event) }
            return
        }
        if !isJoined(pass) { join(pass) }
        addPassTokens(pass, n)
    }

    /// Adds pass tokens (earned, skipped or platinum bonus) and marks newly reached tiers claimable.
    private func addPassTokens(_ pass: LiveEventDef, _ n: Int) {
        guard n > 0 else { return }
        let tps = max(1, pass.int("tokens_per_step", 3))
        let beforeStep = progressValue(for: pass)
        mutate(pass) { $0.progress += n }
        let afterStep = min(goal(for: pass), progress(for: pass).progress / tps)
        if afterStep > beforeStep {
            mutate(pass) { p in
                for k in (beforeStep + 1)...afterStep {
                    for track in ["free", "gold", "platinum"] where !p.pendingTiers.contains("\(track)_\(k)") {
                        p.pendingTiers.append("\(track)_\(k)")
                    }
                }
            }
            Analytics.log(.eventProgress(eventId: pass.id, progress: afterStep, goal: goal(for: pass)))
        }
    }

    private func onPurchase() {
        for e in activeEvents(of: .stamp) {
            if !isJoined(e) { join(e) }
            _ = advance(e, by: 1)
        }
    }

    /// Adds progress, grants (or holds) newly reached tiers, logs event_progress / event_complete.
    func advance(_ e: LiveEventDef, by amount: Int) -> EventUpdate? {
        guard let kind = e.kind, amount > 0 else { return nil }
        let g = goal(for: e)
        let before = progress(for: e).progress
        guard before < g else { return nil }
        let after = min(g, before + amount)
        mutate(e) { $0.progress = after }
        Analytics.log(.eventProgress(eventId: e.id, progress: after, goal: g))
        var granted = RewardBundle()
        let reached = tiers(for: e).filter { $0.threshold > before && $0.threshold <= after }
        let blocked = rewardsBlocked
        for tier in reached {
            if blocked {
                mutate(e) { p in if !p.pendingTiers.contains(tier.id) { p.pendingTiers.append(tier.id) } }
            } else {
                mutate(e) { $0.claimedTiers.append(tier.id) }
                grantTier(e, tier)
                granted = granted + tier.reward
            }
        }
        if blocked && !reached.isEmpty { Analytics.log(.errorShown(kind: "clock", code: "tamper")) }
        if after >= g { completeIfNeeded(e, place: 0) }
        return EventUpdate(eventId: e.id, type: kind, before: before, after: after, goal: g, rewards: granted)
    }

    private func grantTier(_ e: LiveEventDef, _ tier: EventTier) {
        var r = tier.reward
        if r.exclusiveCard {
            r.exclusiveCard = false
            Album.shared.grantEventExclusive(source: "event", theme: e.theme)
        }
        economy.grant(r, source: .event)
        Analytics.log(.eventReward(eventId: e.id, tier: tier.id, reward: tier.reward.summary))
    }

    private func completeIfNeeded(_ e: LiveEventDef, place: Int) {
        guard !progress(for: e).completionLogged else { return }
        mutate(e) { p in
            p.completed = true
            p.completionLogged = true
        }
        Analytics.log(.eventComplete(eventId: e.id, eventType: e.type, place: place))
    }

    private func finalizeRace(at time: Date) {
        guard var r = race, r.finalPlace == nil else { return }
        let place = RaceBots.playerPlace(r, now: time)
        r.finalPlace = place
        let duration = Int(time.timeIntervalSince(r.joinedAt) / 60)
        let wasLogged = r.resultLogged
        r.resultLogged = true
        let finishedRace = r
        store.update { s in
            s.race = finishedRace
            if place == 1 { s.racesWon += 1 }
        }
        if !wasLogged {
            Analytics.log(.raceResult(eventId: r.eventId, place: place, levelsDone: r.playerProgress, durationMin: duration))
            if let e = event(id: r.eventId) {
                completeIfNeeded(e, place: place)
            } else {
                Analytics.log(.eventComplete(eventId: r.eventId, eventType: "race", place: place))
            }
        }
    }

    func mutate(_ e: LiveEventDef, _ change: (inout EventProgress) -> Void) {
        store.update { s in
            var p = s.events[e.id] ?? EventProgress(eventId: e.id, type: e.type)
            change(&p)
            s.events[e.id] = p
            // Keep the save small: drop progress of events that ended more than 30 days ago.
            if s.events.count > 60 {
                let cutoff = Date().addingTimeInterval(-30 * 86_400)
                let known = Set(self.schedule.filter { $0.end > cutoff }.map { $0.id })
                s.events = s.events.filter { known.contains($0.key) || $0.key == e.id }
            }
        }
    }
}

// MARK: - "Almost done" finish offer (OfferTrigger.eventAlmostDone, product event_finish)

extension LiveEvents {
    /// Event kinds the finish offer covers.
    static let almostDoneKinds: [LiveEventType] = [.pass, .stamp, .puzzleEvent]
    /// The offer runs in the last this-many hours of the event.
    static let almostDoneWindowHours: Double = 48
    /// From this share of the goal (percent) up to (not including) 100%.
    static let almostDoneMinPct = 60

    /// True when `e` is in its last 48 h and 60%..<100% done (pure check, ignores "already offered").
    func isAlmostDone(_ e: LiveEventDef) -> Bool {
        guard let k = e.kind, LiveEvents.almostDoneKinds.contains(k), e.isActive(at: now) else { return false }
        guard timeLeft(e) <= LiveEvents.almostDoneWindowHours * 3_600 else { return false }
        let g = goal(for: e)
        guard g > 0 else { return false }
        let v = progressValue(for: e)
        return v < g && v * 100 >= g * LiveEvents.almostDoneMinPct
    }

    /// The event the "almost done" offer should be shown for (not offered yet), or nil.
    var almostDoneEvent: LiveEventDef? {
        activeEvents.first { isAlmostDone($0) && !progress(for: $0).almostDoneOffered }
    }

    /// Call when the offer popup is shown: once per event.
    func markAlmostDoneOffered(_ e: LiveEventDef) {
        mutate(e) { $0.almostDoneOffered = true }
    }

    /// Pass: tokens missing to the last step; stamp / puzzle: goal units missing.
    func missingToFinish(_ e: LiveEventDef) -> Int {
        let g = goal(for: e)
        if e.kind == .pass {
            let tps = max(1, e.int("tokens_per_step", 3))
            return max(0, g * tps - progress(for: e).progress)
        }
        return max(0, g - progressValue(for: e))
    }

    /// Completes the event the finish offer was shown for (bought `event_finish`): exactly `eventId` when the
    /// offer carried one (another offered event is never finished instead); nil = the first offered event
    /// (purchases made before the id was recorded). Returns false when that event is no longer running or
    /// already done (StoreService then grants a gem fallback).
    @discardableResult
    func finishAlmostDoneEvent(eventId: String? = nil) -> Bool {
        let target = activeEvents.first { e in
            guard let k = e.kind, LiveEvents.almostDoneKinds.contains(k) else { return false }
            if let eventId { guard e.id == eventId else { return false } }
            return progress(for: e).almostDoneOffered && missingToFinish(e) > 0
        }
        guard let e = target else { return false }
        if !isJoined(e) { join(e) }
        let missing = missingToFinish(e)
        if e.kind == .pass {
            addPassTokens(e, missing)
        } else {
            _ = advance(e, by: missing)
        }
        return true
    }
}
