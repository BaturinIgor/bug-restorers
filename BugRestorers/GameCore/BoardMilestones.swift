//
//  BoardMilestones.swift
//  GameCore
//
//  "Museum Walk" lap milestones (owner, Dec 2026: "what happens after lap 5? rewards at 15, 20 ... 50, 75, 100,
//  a super-rare prize at 100"). The lap tiers `lap_1 ... lap_goal` (LiveEventsDigBoard.swift) stay the event goal;
//  on top of them every board has a ladder of milestone chests at laps 10, 15, 20, 25, 30, 35, 40, 45, 50, 75, 100
//  (RC `board_milestones`). A milestone gives its reward bundle plus bonus dice rolls (deeper milestones give more
//  rolls, so the long road gets a little faster for the players who walk it). Lap 100 is the grand prize: the
//  exclusive Golden Ladybug skin (skins.json, sellable false, in no product), gems and gold packs.
//
//  Dice income (tools/sim_board.py, 20 000 players): 1 roll per win + 3 at the start + free daily rolls on the
//  first visit of a UTC day (`daily_rolls` for events up to `long_event_days`, `daily_rolls_long` after) +
//  milestone rolls + gem packs (`pack_rolls` for `pack_gems`, at most `pack_limit` per event) + the IAP bag `board_rolls`.
//  9-day rotation: median 14 laps, p75 24, p90 43, top 5% 63 without purchases / ~100 with 20-25 packs.
//  14-day Valentine edition: median 16, p75 32, p90 62, top 5% 85 / 100 with 10 packs. ~0.5% of all players
//  reach lap 100.
//
//  Granting is idempotent: the granted laps are saved in `DiceBoardProgress.milestones` (held in
//  `pendingMilestones` while the clock guard blocks rewards), so relaunching, re-rolling or a second call never
//  grants twice.
//

import Foundation

/// One milestone chest of the board.
struct BoardMilestone: Codable, Equatable, Identifiable {
    var lap: Int
    /// Bonus dice rolls (event tokens of the board).
    var rolls: Int = 0
    var reward: RewardBundle = .empty

    var id: Int { lap }

    init(lap: Int, rolls: Int = 0, reward: RewardBundle = .empty) {
        self.lap = lap
        self.rolls = rolls
        self.reward = reward
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        lap = c.value(.lap, 0)
        rolls = c.value(.rolls, 0)
        reward = c.value(.reward, RewardBundle.empty)
    }

    /// Reward shown on the chest: the bundle (bonus rolls are shown as the event token).
    var showsSkin: Bool { !reward.skins.isEmpty }
}

/// RC `board_milestones`.
struct BoardMilestoneConfig: Codable, Equatable {
    var dailyRolls: Int = 4
    var dailyRollsLong: Int = 0
    var longEventDays: Int = 10
    var packRolls: Int = 10
    var packGems: Int = 60
    var packLimit: Int = 25
    var grandSkin: String = BoardMilestones.grandSkin
    var milestones: [BoardMilestone] = []

    enum CodingKeys: String, CodingKey {
        case dailyRolls = "daily_rolls"
        case dailyRollsLong = "daily_rolls_long"
        case longEventDays = "long_event_days"
        case packRolls = "pack_rolls"
        case packGems = "pack_gems"
        case packLimit = "pack_limit"
        case grandSkin = "grand_skin"
        case milestones
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dailyRolls = c.value(.dailyRolls, 4)
        dailyRollsLong = c.value(.dailyRollsLong, 0)
        longEventDays = c.value(.longEventDays, 10)
        packRolls = c.value(.packRolls, 10)
        packGems = c.value(.packGems, 60)
        packLimit = c.value(.packLimit, 25)
        grandSkin = c.value(.grandSkin, BoardMilestones.grandSkin)
        milestones = c.value(.milestones, [BoardMilestone]())
    }

    /// The bundled default (RCFallbacks, generated from tools/remote_config_defaults.json).
    static var fallback: BoardMilestoneConfig {
        if let data = RCKey.boardMilestones.fallback.data(using: .utf8),
           let v = try? JSONDecoder().decode(BoardMilestoneConfig.self, from: data) {
            return v
        }
        return BoardMilestoneConfig()
    }

    /// Milestones sorted by lap (duplicates and laps < 1 dropped).
    var ladder: [BoardMilestone] {
        var seen = Set<Int>()
        return milestones.filter { $0.lap > 0 && seen.insert($0.lap).inserted }.sorted { $0.lap < $1.lap }
    }
}

enum BoardMilestones {
    /// Lap-100 grand prize (skins.json, sellable false, never in a product).
    static let grandSkin = "leg_golden_ladybug"

    /// Index of the milestone the player walks toward (== ladder.count when everything is reached).
    static func nextIndex(_ ladder: [BoardMilestone], laps: Int) -> Int {
        ladder.firstIndex { $0.lap > laps } ?? ladder.count
    }

    /// Progress 0...1 from the previous milestone (or lap 0) to `ladder[index]`.
    static func segmentProgress(_ ladder: [BoardMilestone], laps: Int) -> Double {
        let i = nextIndex(ladder, laps: laps)
        guard i < ladder.count else { return 1 }
        let lo = i > 0 ? ladder[i - 1].lap : 0
        let hi = ladder[i].lap
        guard hi > lo else { return 1 }
        return max(0, min(1, Double(laps - lo) / Double(hi - lo)))
    }

    /// Milestones whose lap is reached and that are neither granted nor held.
    static func due(_ ladder: [BoardMilestone], state s: DiceBoardProgress) -> [BoardMilestone] {
        ladder.filter { $0.lap <= s.laps && !s.milestones.contains($0.lap) && !s.pendingMilestones.contains($0.lap) }
    }
}

// MARK: - LiveEvents: milestones, daily rolls, roll packs

extension LiveEvents {
    func boardMilestoneConfig() -> BoardMilestoneConfig {
        rc.json(.boardMilestones, as: BoardMilestoneConfig.self) ?? .fallback
    }

    func boardMilestones(_ e: LiveEventDef) -> [BoardMilestone] { boardMilestoneConfig().ladder }

    /// The last milestone (lap 100 by default): the grand prize.
    func boardGrandMilestone(_ e: LiveEventDef) -> BoardMilestone? { boardMilestones(e).last }

    /// Free rolls of the first board visit of a UTC day (event param `daily_rolls` wins over RC).
    func boardDailyRolls(_ e: LiveEventDef) -> Int {
        let c = boardMilestoneConfig()
        let days = Int((e.end.timeIntervalSince(e.start) / 86_400).rounded())
        return max(0, e.int("daily_rolls", days > c.longEventDays ? c.dailyRollsLong : c.dailyRolls))
    }

    func boardPackRolls(_ e: LiveEventDef) -> Int { max(1, e.int("pack_rolls", boardMilestoneConfig().packRolls)) }
    func boardPackGems(_ e: LiveEventDef) -> Int { max(1, e.int("pack_gems", boardMilestoneConfig().packGems)) }
    func boardPackLimit(_ e: LiveEventDef) -> Int { max(0, e.int("pack_limit", boardMilestoneConfig().packLimit)) }

    /// Grants today's free rolls once per UTC day. Returns the rolls granted (0 when already claimed).
    @discardableResult
    func claimBoardDailyRolls(_ e: LiveEventDef) -> Int {
        guard e.kind == .board, e.isActive(at: now) else { return 0 }
        startTokenEvent(e)
        let n = boardDailyRolls(e)
        guard n > 0 else { return 0 }
        let day = Int((now.timeIntervalSince1970 / 86_400).rounded(.down))
        guard boardState(e).dailyRollDay != day else { return 0 }
        mutate(e) { q in
            var b = q.board ?? DiceBoardProgress()
            b.dailyRollDay = day
            q.board = b
            q.tokens += n
            q.tokensEarned += n
        }
        Analytics.log(.eventReward(eventId: e.id, tier: "daily_rolls", reward: "rolls:\(n)"))
        return n
    }

    /// Grants every reached milestone that was not granted yet (idempotent: granted laps are saved).
    /// While the clock guard blocks rewards the milestones are held and granted by `claimBoardMilestones`.
    /// Returns the milestones reached by this call.
    @discardableResult
    func grantBoardMilestones(_ e: LiveEventDef) -> [BoardMilestone] {
        guard e.kind == .board else { return [] }
        let due = BoardMilestones.due(boardMilestones(e), state: boardState(e))
        guard !due.isEmpty else { return [] }
        let blocked = rewardsBlocked
        for m in due {
            if blocked {
                mutate(e) { q in
                    var b = q.board ?? DiceBoardProgress()
                    if !b.pendingMilestones.contains(m.lap) { b.pendingMilestones.append(m.lap) }
                    q.board = b
                }
            } else {
                giveBoardMilestone(e, m)
            }
        }
        if blocked { Analytics.log(.errorShown(kind: "clock", code: "tamper")) }
        return due
    }

    /// Milestones held by the clock guard.
    func pendingBoardMilestones(_ e: LiveEventDef) -> [BoardMilestone] {
        let held = boardState(e).pendingMilestones
        return boardMilestones(e).filter { held.contains($0.lap) }
    }

    /// Grants the held milestones once the clock guard is clear. Returns the sum of their bundles.
    @discardableResult
    func claimBoardMilestones(_ e: LiveEventDef) -> RewardBundle {
        guard !rewardsBlocked else { return .empty }
        var total = RewardBundle()
        for m in pendingBoardMilestones(e) {
            giveBoardMilestone(e, m)
            total = total + m.reward
        }
        return total
    }

    private func giveBoardMilestone(_ e: LiveEventDef, _ m: BoardMilestone) {
        guard !boardState(e).milestones.contains(m.lap) else { return }
        let active = e.isActive(at: now)
        mutate(e) { q in
            var b = q.board ?? DiceBoardProgress()
            b.milestones.append(m.lap)
            b.pendingMilestones.removeAll { $0 == m.lap }
            q.board = b
            if active { q.tokens += m.rolls }
        }
        if !m.reward.isEmpty { economy.grant(m.reward, source: .event) }
        Analytics.log(.eventReward(eventId: e.id, tier: "milestone_\(m.lap)", reward: m.reward.summary))
    }
}
