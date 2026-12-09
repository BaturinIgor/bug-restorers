//
//  Passes.swift
//  GameCore
//
//  Two long passes next to the 14-day season pass (which lives in LiveEvents):
//
//  1. «Месячный пропуск» (monthly pass): a cycle of 30 login days. Each calendar day the
//     player opens the game moves the cycle one day forward; each reached day has a free
//     reward and a premium reward (premium = consumable `monthly_pass`, unlocks the whole
//     current cycle, also retroactively). After day 30 the next login starts a new cycle and
//     unclaimed rewards of the old one are granted automatically (nothing paid is lost).
//     A premium bought while the current cycle is already premium carries over to the next.
//  2. «Годовой альбом» (yearly album): album sets completed across the 6 album seasons of
//     the year (RC `year_album`). Milestones every 12 sets, the final legendary reward at 72.
//
//  Rewards in Remote Config: `monthly_pass_rewards`, `year_album`.
//

import Foundation
import Combine

// MARK: - Saved state

struct MonthlyPassState: Codable, Equatable {
    /// 0 before the first login, then 1, 2, ...
    var cycle: Int = 0
    /// Login days reached in this cycle (1...30).
    var loginDays: Int = 0
    var lastLoginDayKey: String? = nil
    var premium: Bool = false
    /// Premium purchases waiting for the next cycle.
    var premiumCarry: Int = 0
    var freeClaimed: [Int] = []
    var premiumClaimed: [Int] = []
    var cycleStartedAt: Date? = nil
}

extension MonthlyPassState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cycle = c.value(.cycle, 0)
        loginDays = c.value(.loginDays, 0)
        lastLoginDayKey = c.value(.lastLoginDayKey, nil)
        premium = c.value(.premium, false)
        premiumCarry = c.value(.premiumCarry, 0)
        freeClaimed = c.value(.freeClaimed, [])
        premiumClaimed = c.value(.premiumClaimed, [])
        cycleStartedAt = c.value(.cycleStartedAt, nil)
    }
}

struct YearAlbumState: Codable, Equatable {
    var yearId: String = ""
    /// "seasonId:setId" of every set completed this year.
    var completedSets: [String] = []
    /// Milestone thresholds (sets) already claimed.
    var claimedMilestones: [Int] = []
    var finalClaimed: Bool = false
}

extension YearAlbumState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        yearId = c.value(.yearId, "")
        completedSets = c.value(.completedSets, [])
        claimedMilestones = c.value(.claimedMilestones, [])
        finalClaimed = c.value(.finalClaimed, false)
    }
}

// MARK: - Config

struct MonthlyPassConfig: Codable, Equatable {
    var days: Int
    var free: [RewardBundle]
    var premium: [RewardBundle]

    func reward(day: Int, premium isPremium: Bool) -> RewardBundle {
        let list = isPremium ? premium : free
        guard day >= 1, day <= list.count else { return .empty }
        return list[day - 1]
    }

    /// Default 30-day table (identical to RC `monthly_pass_rewards` in the defaults).
    static func makeDefault() -> MonthlyPassConfig {
        let boosters = BoosterID.legacy
        var free: [RewardBundle] = []
        var premium: [RewardBundle] = []
        for d in 1...30 {
            let f: RewardBundle
            if d == 30 { f = .pack(.rare) }
            else if d % 7 == 0 { f = .gems(5) }
            else if d % 5 == 0 { f = .pack(.common) }
            else if d % 3 == 0 { f = .booster(boosters[(d / 3) % boosters.count], 1) }
            else { f = .coins(100) }
            free.append(f)
            let p: RewardBundle
            if d == 30 { p = RewardBundle.gems(100) + .pack(.gold) }
            else if d % 10 == 0 { p = .pack(.gold) }
            else if d % 5 == 0 { p = .gems(30) }
            else if d % 2 == 0 { p = .gems(10) }
            else { p = .coins(300) }
            premium.append(p)
        }
        return MonthlyPassConfig(days: 30, free: free, premium: premium)
    }
}

struct YearAlbumConfig: Codable, Equatable {
    struct Milestone: Codable, Equatable {
        var sets: Int
        var reward: RewardBundle
    }
    var yearId: String
    /// Album season ids that count (empty = any season).
    var seasons: [String]
    var setsPerSeason: Int
    var milestones: [Milestone]
    var finalReward: Milestone

    enum CodingKeys: String, CodingKey {
        case yearId = "year_id"
        case seasons
        case setsPerSeason = "sets_per_season"
        case milestones
        case finalReward = "final"
    }

    var totalSets: Int { finalReward.sets }

    static func makeDefault() -> YearAlbumConfig {
        func r(_ gems: Int, _ pack: PackType, _ n: Int, coins: Int = 0) -> RewardBundle {
            RewardBundle.gems(gems) + .pack(pack, n) + .coins(coins)
        }
        return YearAlbumConfig(
            yearId: "2027",
            seasons: ["spring", "summer", "autumn", "winter", "bloom", "harvest"],
            setsPerSeason: 12,
            milestones: [
                Milestone(sets: 12, reward: r(50, .rare, 2)),
                Milestone(sets: 24, reward: r(75, .gold, 1)),
                Milestone(sets: 36, reward: r(100, .gold, 1, coins: 5_000)),
                Milestone(sets: 48, reward: r(125, .gold, 2)),
                Milestone(sets: 60, reward: r(150, .gold, 2, coins: 10_000))
            ],
            finalReward: Milestone(sets: 72, reward: r(500, .gold, 5) + .skin(SkinCatalog.legendSkinId(yearId: "2027"))))
    }
}

// MARK: - Service

@MainActor
final class Passes: ObservableObject {
    static let shared = Passes()

    let store: SaveStore
    let rc: RemoteConfigService
    private let economyRef: Economy?
    var economy: Economy { economyRef ?? Economy.shared }
    private var cancellables = Set<AnyCancellable>()
    private var timer: Timer?

    init(store: SaveStore? = nil, rc: RemoteConfigService? = nil, economy: Economy? = nil) {
        self.store = store ?? SaveStore.shared
        self.rc = rc ?? RemoteConfigService.shared
        self.economyRef = economy
        self.store.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        CoreBus.signals
            .sink { [weak self] signal in
                if case let .setCompleted(seasonId, setId) = signal {
                    self?.recordSetCompleted(seasonId: seasonId, setId: setId)
                }
                if case .cardsChanged = signal { self?.recordUniqueCards() }
            }
            .store(in: &cancellables)
    }

    /// Counts today's login and checks the day once a minute (midnight). Call at launch.
    func start() {
        registerLogin()
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.registerLogin() }
        }
    }

    // MARK: Monthly pass

    var monthlyConfig: MonthlyPassConfig {
        if let c = rc.json(.monthlyPassRewards, as: MonthlyPassConfig.self),
           c.days > 0, c.free.count >= c.days, c.premium.count >= c.days {
            return c
        }
        return MonthlyPassConfig.makeDefault()
    }

    var monthly: MonthlyPassState { store.state.monthlyPass }
    var monthlyDays: Int { monthlyConfig.days }
    var hasMonthlyPremium: Bool { monthly.premium }

    /// Advances the cycle on the first launch of a calendar day. Safe to call often.
    func registerLogin(now: Date = Date()) {
        let m = store.state.monthlyPass
        let today = ClockGuard.effectiveKey(calendarKey: DayKey.key(for: now), lastKey: m.lastLoginDayKey,
                                            now: now, state: store.state)
        guard m.lastLoginDayKey != today else { return }
        let cfg = monthlyConfig
        if m.cycle == 0 || m.loginDays >= cfg.days {
            if m.cycle > 0 { grantUnclaimed(cfg) }
            store.update { s in
                var p = s.monthlyPass
                p.cycle += 1
                p.loginDays = 1
                p.freeClaimed = []
                p.premiumClaimed = []
                p.premium = false
                if p.premiumCarry > 0 {
                    p.premiumCarry -= 1
                    p.premium = true
                }
                p.cycleStartedAt = now
                p.lastLoginDayKey = today
                s.monthlyPass = p
            }
        } else {
            store.update { s in
                s.monthlyPass.loginDays += 1
                s.monthlyPass.lastLoginDayKey = today
            }
        }
    }

    func isMonthlyClaimed(day: Int, premium: Bool) -> Bool {
        premium ? monthly.premiumClaimed.contains(day) : monthly.freeClaimed.contains(day)
    }

    func canClaimMonthly(day: Int, premium: Bool) -> Bool {
        guard day >= 1, day <= monthly.loginDays, day <= monthlyDays else { return false }
        if premium && !monthly.premium { return false }
        return !isMonthlyClaimed(day: day, premium: premium)
    }

    var monthlyClaimableCount: Int {
        (1...max(1, monthlyDays)).reduce(0) { acc, d in
            acc + (canClaimMonthly(day: d, premium: false) ? 1 : 0) + (canClaimMonthly(day: d, premium: true) ? 1 : 0)
        }
    }

    /// Claims one day of the monthly pass. Logs pass_tier_claim.
    func claimMonthly(day: Int, premium: Bool) -> RewardBundle? {
        guard canClaimMonthly(day: day, premium: premium) else { return nil }
        let reward = monthlyConfig.reward(day: day, premium: premium)
        store.update { s in
            if premium { s.monthlyPass.premiumClaimed.append(day) } else { s.monthlyPass.freeClaimed.append(day) }
        }
        economy.grant(reward, source: .pass)
        Analytics.log(.passTierClaim(passType: "monthly", passId: "monthly_\(monthly.cycle)", tier: day,
                                     track: premium ? "premium" : "free"))
        return reward
    }

    /// Premium track bought (StoreService). Applies to the current cycle, or carries over.
    func activateMonthlyPremium(now: Date = Date()) {
        registerLogin(now: now)
        if store.state.monthlyPass.premium {
            store.update { $0.monthlyPass.premiumCarry += 1 }
        } else {
            store.update { $0.monthlyPass.premium = true }
        }
    }

    private func grantUnclaimed(_ cfg: MonthlyPassConfig) {
        let m = store.state.monthlyPass
        var total = RewardBundle()
        for d in 1...max(1, min(m.loginDays, cfg.days)) {
            if !m.freeClaimed.contains(d) { total = total + cfg.reward(day: d, premium: false) }
            if m.premium && !m.premiumClaimed.contains(d) { total = total + cfg.reward(day: d, premium: true) }
        }
        if !total.isEmpty {
            economy.grant(total, source: .pass)
            Analytics.log(.passTierClaim(passType: "monthly", passId: "monthly_\(m.cycle)", tier: 0, track: "auto"))
        }
    }

    // MARK: Yearly album

    var yearConfig: YearAlbumConfig {
        if let c = rc.json(.yearAlbum, as: YearAlbumConfig.self), c.finalReward.sets > 0 { return c }
        return YearAlbumConfig.makeDefault()
    }

    var yearAlbum: YearAlbumState {
        let s = store.state.yearAlbum
        return s.yearId == yearConfig.yearId ? s : YearAlbumState(yearId: yearConfig.yearId)
    }

    var yearSetsDone: Int { yearAlbum.completedSets.count }
    var yearProgress: Double { Double(yearSetsDone) / Double(max(1, yearConfig.totalSets)) }

    /// Album set completed (CoreSignal.setCompleted). Counts once per season + set.
    func recordSetCompleted(seasonId: String, setId: String) {
        let cfg = yearConfig
        guard cfg.seasons.isEmpty || cfg.seasons.contains(seasonId) else { return }
        let key = "\(seasonId):\(setId)"
        store.update { s in
            if s.yearAlbum.yearId != cfg.yearId { s.yearAlbum = YearAlbumState(yearId: cfg.yearId) }
            if !s.yearAlbum.completedSets.contains(key) { s.yearAlbum.completedSets.append(key) }
        }
        Analytics.log(.eventProgress(eventId: "year_album_\(cfg.yearId)", progress: yearSetsDone, goal: cfg.totalSets))
    }

    func canClaimYearMilestone(_ sets: Int) -> Bool {
        guard yearConfig.milestones.contains(where: { $0.sets == sets }) else { return false }
        return yearSetsDone >= sets && !yearAlbum.claimedMilestones.contains(sets)
    }

    var canClaimYearFinal: Bool { yearSetsDone >= yearConfig.finalReward.sets && !yearAlbum.finalClaimed }

    var yearClaimableCount: Int {
        yearConfig.milestones.filter { canClaimYearMilestone($0.sets) }.count + (canClaimYearFinal ? 1 : 0)
    }

    func claimYearMilestone(_ sets: Int) -> RewardBundle? {
        guard canClaimYearMilestone(sets), let m = yearConfig.milestones.first(where: { $0.sets == sets }) else { return nil }
        let year = yearConfig.yearId
        store.update { s in
            if s.yearAlbum.yearId != year { s.yearAlbum = YearAlbumState(yearId: year) }
            s.yearAlbum.claimedMilestones.append(sets)
        }
        economy.grant(m.reward, source: .pass)
        Analytics.log(.passTierClaim(passType: "year_album", passId: "year_album_\(year)", tier: sets, track: "free"))
        return m.reward
    }

    /// The final legendary reward (72 sets).
    func claimYearFinal() -> RewardBundle? {
        guard canClaimYearFinal else { return nil }
        let cfg = yearConfig
        store.update { s in
            if s.yearAlbum.yearId != cfg.yearId { s.yearAlbum = YearAlbumState(yearId: cfg.yearId) }
            s.yearAlbum.finalClaimed = true
            let frame = "frame_legend_\(cfg.yearId)"
            if !s.album.profileFrames.contains(frame) { s.album.profileFrames.append(frame) }
        }
        economy.grant(cfg.finalReward.reward, source: .pass)
        Analytics.log(.passTierClaim(passType: "year_album", passId: "year_album_\(cfg.yearId)",
                                     tier: cfg.finalReward.sets, track: "legendary"))
        return cfg.finalReward.reward
    }
}
