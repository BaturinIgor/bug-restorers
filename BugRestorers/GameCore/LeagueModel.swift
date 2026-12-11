//
//  LeagueModel.swift
//  GameCore
//
//  Weekly «Лига» on the Rating tab (audit_full_dec11 #3 / 4.17): the tab is never empty at launch, when
//  Game Center has nobody. 30 seats: the player + 29 bots (names / procedural avatars from RaceBots).
//  Score = stars won this week (the same star gain as the Game Center weekly board: first wins and replays
//  that raise a level's best; plain replays give nothing). Leagues Bronze -> Silver -> Gold -> Ruby -> Diamond;
//  the top `promote` places move up, the bottom `demote` move down; places 1-3 win chests, the rest of the
//  promotion zone a small promotion chest. All numbers live in RC `league` (tools/rc_sync.py).
//
//  Bots (deterministic per week, tier and player, CoreRNG seeded with FNV-1a):
//  - each bot's weekly total is `ref x f`; `ref` = the player's own usual week (mean of the last 3 played
//    weeks, `base_ref` for a newcomer, frozen when the week starts), `f` is stratified per tier:
//    `bots_above` bots in (1.05, hi], the rest in [lo, 0.95]. So a player who plays as usual finishes about
//    `bots_above + 1`-th. Promotion needs ~0.8x of a usual week in Bronze, ~1.0x in Silver, ~1.3x in Gold,
//    ~1.6x in Ruby (top 3); Diamond's top 3 ~1.9x. Demotion only below ~0.3x (Diamond ~0.4x). The strongest
//    bot is `hi` x usual, so 1st place is never impossible.
//  - progress through the week: per-day weights (some days skipped), an active window of 2-6 h a day, a small
//    head start; the score only grows and equals the total at the end of the week.
//  - joining mid-week: bots count only from the join time and their total shrinks with the remaining time.
//  Week clock: local ISO week (`DayKey.weekKey`, like `lbWeekStars`) behind `ClockGuard`: a week is settled
//  only when the new week key is later and the clock is trusted; moving the clock back never re-settles.
//  Settlement uses the bots' full-week totals, so the clock moved forward wins nothing. A week with 0 stars
//  is "not played": no result, the league stays the same.
//

import Foundation
import Combine

// MARK: - Config (RC `league`)

struct LeagueTierConfig: Codable, Equatable {
    var id: String
    /// Places that move up (0 in the top league).
    var promote: Int
    /// Places that move down (0 in the bottom league).
    var demote: Int
    /// Bots whose week is better than the player's usual week.
    var botsAbove: Int
    /// Strongest / weakest bot as a multiple of the player's usual week.
    var hi: Double
    var lo: Double
    /// Places 1, 2, 3.
    var top: [RewardBundle]
    /// Places 4...promote.
    var promo: RewardBundle

    enum CodingKeys: String, CodingKey {
        case id, promote, demote, hi, lo, top, promo
        case botsAbove = "bots_above"
    }

    init(id: String, promote: Int, demote: Int, botsAbove: Int, hi: Double, lo: Double, top: [RewardBundle], promo: RewardBundle) {
        self.id = id; self.promote = promote; self.demote = demote; self.botsAbove = botsAbove
        self.hi = hi; self.lo = lo; self.top = top; self.promo = promo
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, "bronze")
        promote = c.value(.promote, 0)
        demote = c.value(.demote, 0)
        botsAbove = c.value(.botsAbove, 5)
        hi = c.value(.hi, 1.6)
        lo = c.value(.lo, 0.05)
        top = c.value(.top, [])
        promo = c.value(.promo, RewardBundle())
    }
}

struct LeagueConfig: Codable, Equatable {
    var enabled: Bool = true
    var groupSize: Int = 30
    /// Usual week (stars) of a player with no history.
    var baseRef: Int = 45
    var refMin: Int = 20
    var refMax: Int = 400
    /// Played weeks averaged into `ref`.
    var refWeeks: Int = 3
    /// Bots' total never drops below this share of a full week when the player joins late.
    var lateJoinMin: Double = 0.3
    var tiers: [LeagueTierConfig] = LeagueConfig.defaultTiers

    enum CodingKeys: String, CodingKey {
        case enabled, tiers
        case groupSize = "group_size"
        case baseRef = "base_ref"
        case refMin = "ref_min"
        case refMax = "ref_max"
        case refWeeks = "ref_weeks"
        case lateJoinMin = "late_join_min"
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = c.value(.enabled, true)
        groupSize = max(10, c.value(.groupSize, 30))
        baseRef = max(1, c.value(.baseRef, 45))
        refMin = max(1, c.value(.refMin, 20))
        refMax = max(refMin, c.value(.refMax, 400))
        refWeeks = max(1, c.value(.refWeeks, 3))
        lateJoinMin = min(1, max(0.05, c.value(.lateJoinMin, 0.3)))
        let t: [LeagueTierConfig] = c.value(.tiers, [])
        tiers = t.isEmpty ? LeagueConfig.defaultTiers : t
    }

    static func r(gems: Int = 0, coins: Int = 0, pack: PackType? = nil, packs: Int = 1) -> RewardBundle {
        var b = RewardBundle()
        b.gems = gems
        b.coins = coins
        if let pack { b.packs[pack.rawValue] = packs }
        return b
    }

    /// Code copy of the RC default (tests and a broken RC value).
    static let defaultTiers: [LeagueTierConfig] = [
        .init(id: "bronze", promote: 10, demote: 0, botsAbove: 3, hi: 1.5, lo: 0.05,
              top: [r(gems: 10, coins: 150), r(gems: 6, coins: 100), r(gems: 4, coins: 80)], promo: r(coins: 60)),
        .init(id: "silver", promote: 7, demote: 5, botsAbove: 6, hi: 1.7, lo: 0.05,
              top: [r(gems: 15, pack: .common), r(gems: 10, coins: 150), r(gems: 6, coins: 120)], promo: r(coins: 100)),
        .init(id: "gold", promote: 5, demote: 5, botsAbove: 6, hi: 1.9, lo: 0.08,
              top: [r(gems: 20, pack: .rare), r(gems: 15, coins: 200), r(gems: 10, coins: 150)], promo: r(coins: 150, pack: .common)),
        .init(id: "ruby", promote: 3, demote: 6, botsAbove: 5, hi: 2.0, lo: 0.1,
              top: [r(gems: 30, pack: .rare), r(gems: 20, pack: .common), r(gems: 15, coins: 250)], promo: r(coins: 200, pack: .common)),
        .init(id: "diamond", promote: 0, demote: 7, botsAbove: 6, hi: 2.4, lo: 0.12,
              top: [r(gems: 40, pack: .rare, packs: 2), r(gems: 30, pack: .rare), r(gems: 20, pack: .rare)], promo: RewardBundle())
    ]
}

// MARK: - Save

/// A settled week waiting for the result popup (its reward is granted on claim, once).
struct LeagueResult: Codable, Equatable, Identifiable {
    var weekKey: String
    var tier: Int
    var newTier: Int
    var place: Int
    var stars: Int
    var reward: RewardBundle
    var id: String { weekKey }

    init(weekKey: String, tier: Int, newTier: Int, place: Int, stars: Int, reward: RewardBundle) {
        self.weekKey = weekKey; self.tier = tier; self.newTier = newTier
        self.place = place; self.stars = stars; self.reward = reward
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        weekKey = c.value(.weekKey, "")
        tier = c.value(.tier, 0)
        newTier = c.value(.newTier, 0)
        place = c.value(.place, 0)
        stars = c.value(.stars, 0)
        reward = c.value(.reward, RewardBundle())
    }
}

/// `PlayerState.league` (old saves decode as a newcomer in Bronze).
struct LeagueState: Codable, Equatable {
    /// "2026w50"; "" = never joined.
    var weekKey: String = ""
    var joinedAt: Date? = nil
    /// 0 bronze ... 4 diamond.
    var tier: Int = 0
    /// The player's usual week (stars), frozen for this week's bots.
    var ref: Int = 0
    var weekStars: Int = 0
    /// Stars of the last played (non-zero) weeks, newest last.
    var recentScores: [Int] = []
    var pending: [LeagueResult] = []
    var bestTier: Int = 0
    var weeksPlayed: Int = 0

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        weekKey = c.value(.weekKey, "")
        joinedAt = c.value(.joinedAt, nil)
        tier = c.value(.tier, 0)
        ref = c.value(.ref, 0)
        weekStars = c.value(.weekStars, 0)
        recentScores = c.value(.recentScores, [])
        pending = c.value(.pending, [])
        bestTier = c.value(.bestTier, 0)
        weeksPlayed = c.value(.weeksPlayed, 0)
    }
}

// MARK: - Standings

enum LeagueZone: Equatable { case promote, stay, demote }

struct LeagueEntry: Identifiable, Equatable {
    /// "player" or "bot_<n>".
    var id: String
    var name: String
    var avatar: AvatarParams
    var isPlayer: Bool
    var score: Int
    var place: Int
    var zone: LeagueZone
}

/// One league bot: total for the week and how it is spread over the days.
struct LeagueBot: Equatable {
    var id: Int
    var name: String
    var avatar: AvatarParams
    /// Stars at the end of the week.
    var total: Int
    /// Share of the total already there when the week starts (0...0.06).
    var head: Double
    /// Weight of each of the 7 days (0 = the bot skips that day).
    var dayWeights: [Double]
    /// Active window each day: start hour and length (hours).
    var startHour: Double
    var spanHours: Double

    /// 0...1 of the week's play done `elapsed` seconds after the week start.
    func share(elapsed: TimeInterval) -> Double {
        let total = dayWeights.reduce(0, +)
        guard total > 0 else { return 1 }
        guard elapsed > 0 else { return 0 }
        let day = min(6, Int(elapsed / 86_400))
        if elapsed >= 7 * 86_400 { return 1 }
        let inDay = elapsed - Double(day) * 86_400
        let frac = min(1, max(0, (inDay - startHour * 3_600) / max(1, spanHours * 3_600)))
        let before = dayWeights.prefix(day).reduce(0, +)
        return min(1, (before + dayWeights[day] * frac) / total)
    }
}

enum LeagueBots {
    /// The 29 bots of a (week, tier, player) group; `ref` = the player's usual week, `scale` = share of a
    /// full week left when the player joined (1 for a whole week).
    static func make(weekKey: String, tier: Int, playerId: String, ref: Int, scale: Double,
                     config: LeagueConfig) -> [LeagueBot] {
        let t = config.tiers[max(0, min(config.tiers.count - 1, tier))]
        let count = max(1, config.groupSize - 1)
        var rng = CoreRNG(seed: RaceBots.fnv1a("league|\(weekKey)|\(tier)|\(playerId)"))
        // Multipliers: `above` stratified over (1.05, hi], the rest over [lo, 0.95].
        let above = max(0, min(count, t.botsAbove))
        let below = count - above
        var mults: [Double] = []
        for i in 0..<above {
            let u = (Double(i) + 0.15 + rng.nextDouble() * 0.85) / Double(max(1, above))
            mults.append(1.05 + (max(1.06, t.hi) - 1.05) * u)
        }
        for j in 0..<below {
            let u = (Double(j) + rng.nextDouble()) / Double(max(1, below))
            mults.append(t.lo + (0.95 - t.lo) * pow(u, 0.85))
        }
        // Shuffle (Fisher-Yates) so bot ids / names do not follow the strength.
        for i in stride(from: mults.count - 1, to: 0, by: -1) {
            let k = rng.int(i + 1)
            mults.swapAt(i, k)
        }
        var used = Set<Int>()
        var bots: [LeagueBot] = []
        for i in 0..<count {
            var nameIndex = rng.int(RaceBots.names.count)
            while used.contains(nameIndex) { nameIndex = (nameIndex + 1) % RaceBots.names.count }
            used.insert(nameIndex)
            let name = RaceBots.names[nameIndex]
            let hue = rng.nextDouble()
            let accent = (hue + 0.3 + rng.nextDouble() * 0.4).truncatingRemainder(dividingBy: 1)
            let avatar = AvatarParams(hue: hue, accentHue: accent, pattern: rng.int(6), shape: rng.int(4),
                                      initials: String(name.prefix(1)).uppercased())
            let skip = 0.1 + rng.nextDouble() * 0.3
            var weights: [Double] = (0..<7).map { _ in rng.nextDouble() < skip ? 0 : 0.4 + rng.nextDouble() }
            if weights.allSatisfy({ $0 == 0 }) { weights[6] = 1 }
            let startHour = 7 + Double(rng.int(12))          // 7...18
            let span = 2 + Double(rng.int(5))                // 2...6 h, ends by midnight
            let head = rng.nextDouble() * 0.06
            let total = max(0, Int((Double(ref) * mults[i] * scale).rounded()))
            bots.append(LeagueBot(id: i, name: name, avatar: avatar, total: total, head: head,
                                  dayWeights: weights, startHour: startHour, spanHours: span))
        }
        return bots
    }

    /// Stars of `bot` at `now` in a week [weekStart, weekStart + 7 d], counted from `joinedAt`.
    static func score(_ bot: LeagueBot, weekStart: Date, joinedAt: Date, now: Date) -> Int {
        let e = now.timeIntervalSince(weekStart)
        let j = max(0, joinedAt.timeIntervalSince(weekStart))
        let s0 = bot.share(elapsed: j)
        let s = bot.share(elapsed: max(e, j))
        let part = s0 >= 1 ? 1 : max(0, (s - s0) / (1 - s0))
        let share = bot.head + (1 - bot.head) * part
        return max(0, min(bot.total, Int((Double(bot.total) * share).rounded(.down))))
    }
}

// MARK: - Model

@MainActor
final class League: ObservableObject {
    static let shared = League()

    nonisolated static let tierIds = ["bronze", "silver", "gold", "ruby", "diamond"]

    let store: SaveStore
    let rc: RemoteConfigService
    private let economyRef: Economy?
    var economy: Economy { economyRef ?? Economy.shared }
    /// Injectable clock (tests / previews).
    var nowOverride: Date? = nil
    var now: Date { nowOverride ?? Date() }
    private var cancellables = Set<AnyCancellable>()
    private var botCache: (key: String, bots: [LeagueBot])?

    init(store: SaveStore? = nil, rc: RemoteConfigService? = nil, economy: Economy? = nil) {
        self.store = store ?? SaveStore.shared
        self.rc = rc ?? RemoteConfigService.shared
        self.economyRef = economy
        self.store.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        CoreBus.signals
            .sink { [weak self] signal in
                guard let self, case .levelWon = signal, self.store === self.economy.store else { return }
                self.addStars(self.economy.lastWinStarGain)
            }
            .store(in: &cancellables)
    }

    private var cachedConfig: (LeagueConfig, Date)?

    /// RC `league`, decoded at most every 30 s (the view reads it many times per frame).
    var config: LeagueConfig {
        if let c = cachedConfig, Date().timeIntervalSince(c.1) < 30 { return c.0 }
        let c = rc.json(.league, as: LeagueConfig.self) ?? LeagueConfig()
        cachedConfig = (c, Date())
        return c
    }

    func invalidateConfig() { cachedConfig = nil; botCache = nil }
    var state: LeagueState { store.state.league }
    var isEnabled: Bool { config.enabled }

    var tier: Int { max(0, min(config.tiers.count - 1, state.tier)) }
    var tierConfig: LeagueTierConfig { config.tiers[tier] }
    nonisolated static func tierId(_ t: Int) -> String { tierIds[max(0, min(tierIds.count - 1, t))] }
    var isTopTier: Bool { tier >= config.tiers.count - 1 }

    // MARK: Week clock

    /// ISO week (local), the same clock as the Game Center weekly counter.
    nonisolated static func weekStart(for date: Date) -> Date {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = .current
        return cal.dateInterval(of: .weekOfYear, for: date)?.start ?? date
    }

    nonisolated static func weekEnd(for date: Date) -> Date {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = .current
        return cal.dateInterval(of: .weekOfYear, for: date)?.end ?? date.addingTimeInterval(7 * 86_400)
    }

    /// Start of the stored week (from its join date).
    var currentWeekStart: Date { League.weekStart(for: state.joinedAt ?? now) }
    var currentWeekEnd: Date { League.weekEnd(for: state.joinedAt ?? now) }
    var secondsLeft: Int { max(0, Int(currentWeekEnd.timeIntervalSince(now))) }

    /// Joins the current week, settling the stored one first when the (trusted) clock is in a later week.
    /// Safe to call often (Rating tab, level wins).
    func ensureWeek() {
        let n = now
        let key = DayKey.weekKey(for: n)
        let s = state
        if s.weekKey.isEmpty {
            start(week: key, at: n)
            return
        }
        guard key != s.weekKey else { return }
        ClockGuard.note(n, store: store)
        guard ClockGuard.allowsRollover(from: s.weekKey, to: key, now: n, state: store.state) else { return }
        settle()
        start(week: key, at: n)
    }

    private func start(week key: String, at date: Date) {
        let cfg = config
        let recent = state.recentScores.suffix(cfg.refWeeks)
        let usual = recent.isEmpty ? cfg.baseRef : Int((Double(recent.reduce(0, +)) / Double(recent.count)).rounded())
        let ref = max(cfg.refMin, min(cfg.refMax, usual))
        store.update { s in
            s.league.weekKey = key
            s.league.joinedAt = date
            s.league.ref = ref
            s.league.weekStars = 0
        }
        botCache = nil
        Analytics.log(name: "league_join", params: ["tier": League.tierId(state.tier), "ref": ref])
    }

    private func addStars(_ n: Int) {
        guard n > 0 else { return }
        ensureWeek()
        // A win while the clock is behind the stored week still counts for the stored week.
        store.update { $0.league.weekStars += n }
    }

    // MARK: Bots and standings

    /// Share of the week the bots play: 1 for a whole week, less when the player joined late.
    var botScale: Double {
        let cfg = config
        let ws = currentWeekStart, we = currentWeekEnd
        guard let j = state.joinedAt, j > ws else { return 1 }
        let left = we.timeIntervalSince(j) / max(1, we.timeIntervalSince(ws))
        return min(1, max(cfg.lateJoinMin, left))
    }

    var bots: [LeagueBot] {
        let s = state
        let key = "\(s.weekKey)|\(tier)|\(s.ref)|\(store.state.playerId)|\(s.joinedAt?.timeIntervalSince1970 ?? 0)"
        if let c = botCache, c.key == key { return c.bots }
        let b = LeagueBots.make(weekKey: s.weekKey, tier: tier, playerId: store.state.playerId, ref: max(1, s.ref),
                                scale: botScale, config: config)
        botCache = (key, b)
        return b
    }

    var playerName: String {
        let n = store.state.settings.playerName
        return n.isEmpty ? CoreLocale.text("lb.you", fallback: "You") : n
    }

    var playerAvatar: AvatarParams { RaceBots.playerAvatar(playerId: store.state.playerId, name: playerName) }

    /// Standings at `at` (default now; capped at the week end). Ties: the player first, then bot id.
    func standings(at: Date? = nil) -> [LeagueEntry] {
        let ws = currentWeekStart
        let t = min(at ?? now, currentWeekEnd)
        let joined = state.joinedAt ?? ws
        var list: [LeagueEntry] = [
            LeagueEntry(id: "player", name: playerName, avatar: playerAvatar, isPlayer: true,
                        score: state.weekStars, place: 0, zone: .stay)
        ]
        for b in bots {
            list.append(LeagueEntry(id: "bot_\(b.id)", name: b.name, avatar: b.avatar, isPlayer: false,
                                    score: LeagueBots.score(b, weekStart: ws, joinedAt: joined, now: t), place: 0, zone: .stay))
        }
        return League.rank(list, tier: tierConfig)
    }

    nonisolated static func rank(_ entries: [LeagueEntry], tier t: LeagueTierConfig) -> [LeagueEntry] {
        var list = entries
        list.sort { a, b in
            if a.score != b.score { return a.score > b.score }
            if a.isPlayer != b.isPlayer { return a.isPlayer }
            return a.id < b.id
        }
        let n = list.count
        for i in list.indices {
            let place = i + 1
            list[i].place = place
            if place <= t.promote { list[i].zone = .promote }
            else if t.demote > 0 && place > n - t.demote { list[i].zone = .demote }
            else { list[i].zone = .stay }
        }
        return list
    }

    var playerEntry: LeagueEntry? { standings().first { $0.isPlayer } }

    /// Reward of a final place in tier `t` (empty when none).
    func reward(place: Int, tier t: LeagueTierConfig) -> RewardBundle {
        if place >= 1 && place <= min(3, t.top.count) { return t.top[place - 1] }
        if place <= t.promote { return t.promo }
        return RewardBundle()
    }

    // MARK: Settlement

    /// Settles the stored week with the bots' full-week totals. A 0-star week is not played: no result,
    /// the league stays.
    private func settle() {
        let s = state
        guard !s.weekKey.isEmpty else { return }
        let cfg = config
        let t = tierConfig
        let stars = s.weekStars
        guard stars > 0 else {
            Analytics.log(name: "league_skip", params: ["tier": League.tierId(tier)])
            return
        }
        let final = standings(at: currentWeekEnd)
        let place = final.first { $0.isPlayer }?.place ?? final.count
        let zone = final.first { $0.isPlayer }?.zone ?? .stay
        var newTier = tier
        if zone == .promote && tier < cfg.tiers.count - 1 { newTier += 1 }
        if zone == .demote && tier > 0 { newTier -= 1 }
        let result = LeagueResult(weekKey: s.weekKey, tier: tier, newTier: newTier, place: place, stars: stars,
                                  reward: reward(place: place, tier: t))
        store.update { st in
            st.league.tier = newTier
            st.league.bestTier = max(st.league.bestTier, newTier)
            st.league.weeksPlayed += 1
            st.league.recentScores.append(stars)
            if st.league.recentScores.count > 6 { st.league.recentScores.removeFirst(st.league.recentScores.count - 6) }
            if !st.league.pending.contains(where: { $0.weekKey == result.weekKey }) { st.league.pending.append(result) }
            if st.league.pending.count > 4 { st.league.pending.removeFirst(st.league.pending.count - 4) }
        }
        botCache = nil
        Analytics.log(name: "league_result", params: ["tier": League.tierId(result.tier), "new_tier": League.tierId(newTier),
                                                      "place": place, "stars": stars, "ref": s.ref,
                                                      "move": newTier > result.tier ? "promoted" : (newTier < result.tier ? "demoted" : "stayed")])
    }

    /// The oldest settled week whose popup was not shown yet.
    var pendingResult: LeagueResult? { state.pending.first }

    /// Grants the result's reward once and drops it from the queue. Returns the reward (empty if none).
    @discardableResult
    func claim(_ result: LeagueResult) -> RewardBundle {
        guard state.pending.contains(where: { $0.weekKey == result.weekKey }) else { return RewardBundle() }
        store.update { s in s.league.pending.removeAll { $0.weekKey == result.weekKey } }
        if !result.reward.isEmpty { economy.grant(result.reward, source: .event) }
        Analytics.log(name: "league_claim", params: ["tier": League.tierId(result.tier), "place": result.place,
                                                      "reward": result.reward.summary])
        return result.reward
    }
}
