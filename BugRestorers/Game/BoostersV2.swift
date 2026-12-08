import Foundation

// docs/09 sections 1.1, 2, 3: value types of the v2 boosters, "Save the attempt" and boss levels.
// GameSession implements the rules (GameSession.swift, "v2 boosters" / "v2 Save the attempt").

/// Pre-level boosters and launch flags of one attempt (`GameSession.init(... preBoosters:)`).
struct PreLevelBoosters: Equatable {
    /// "Anthill": +1 charge to each of the 2 species the level uses most (`GameSession.speciesByUse`).
    var anthill = false
    /// "Net": a win in `par + 1` moves gives 3 stars (only without "Save the attempt"); spent only when it triggers.
    var net = false
    /// Boss mercy: +1 charge to the most used species (after `boss_mercy_after_fails` fails in a row, once).
    var mercy = false
    /// Skin tried on in this attempt (docs/10 4.8.3); drawn by the UI, no effect on rules.
    var tryOnSkinId: String? = nil

    static let none = PreLevelBoosters()
    /// RC `anthill_charges` (2). The session gives one charge per entry of the species ranking.
    static var anthillCharges = 2
}

/// "X-ray magnifier" result: up to 2 optimal moves in order.
struct XRayResult: Equatable {
    let moves: [HintMove]
    /// Even an optimal finish misses 3 stars now ("Звезда уже ушла: лучший путь к победе такой").
    let threeStarsLost: Bool
}

/// One "Save the attempt" package: extra bug charges (spread by the game) + ladybugs. RC `continue_packages`.
struct RescuePackage: Codable, Equatable {
    var charges: Int
    var ladybugs: Int

    init(charges: Int, ladybugs: Int) {
        self.charges = charges
        self.ladybugs = ladybugs
    }

    /// From the RC pair `[charges, ladybugs]`.
    init?(pair: [Int]) {
        guard let c = pair.first else { return nil }
        self.init(charges: max(0, c), ladybugs: max(0, pair.count > 1 ? pair[1] : 0))
    }

    /// docs/09 1.1: +2; +2 and a ladybug; +3 and 2 ladybugs.
    static let defaults: [RescuePackage] = [RescuePackage(charges: 2, ladybugs: 0),
                                            RescuePackage(charges: 2, ladybugs: 1),
                                            RescuePackage(charges: 3, ladybugs: 2)]
}

/// Header numbers of the rescue screen.
struct RescueInfo: Equatable {
    let cellsLeft: Int
    let totalCells: Int
    /// 0...100, rounded down.
    let pctCleared: Int
    /// "Almost! N cells left!" (<= rescue_near_cells cells or <= rescue_near_pct % of the level).
    let near: Bool
}

/// RC `boss_levels`: {"fixed":[30,45],"every":25,"from":75,"extra_every":40,"extra_from":220}.
struct BossLevelsConfig: Codable, Equatable {
    var fixed: [Int] = [30, 45]
    var every: Int = 25
    var from: Int = 75
    var extraEvery: Int = 40
    var extraFrom: Int = 220

    enum CodingKeys: String, CodingKey {
        case fixed, every, from
        case extraEvery = "extra_every"
        case extraFrom = "extra_from"
    }

    init(fixed: [Int] = [30, 45], every: Int = 25, from: Int = 75, extraEvery: Int = 40, extraFrom: Int = 220) {
        self.fixed = fixed
        self.every = every
        self.from = from
        self.extraEvery = extraEvery
        self.extraFrom = extraFrom
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        fixed = (try? c.decode([Int].self, forKey: .fixed)) ?? [30, 45]
        every = (try? c.decode(Int.self, forKey: .every)) ?? 25
        from = (try? c.decode(Int.self, forKey: .from)) ?? 75
        extraEvery = (try? c.decode(Int.self, forKey: .extraEvery)) ?? 40
        extraFrom = (try? c.decode(Int.self, forKey: .extraFrom)) ?? 220
    }

    static let standard = BossLevelsConfig()

    func contains(_ level: Int) -> Bool {
        guard level > 0 else { return false }
        if fixed.contains(level) { return true }
        if every > 0, level >= from, (level - from) % every == 0 { return true }
        if extraEvery > 0, level >= extraFrom, (level - extraFrom) % extraEvery == 0 { return true }
        return false
    }

    func levels(upTo n: Int) -> [Int] { (1...max(1, n)).filter { contains($0) } }
}

extension Generator {
    /// docs/09 section 3: the 26 boss levels of 1-500 (30, 45, every 25th from 75, every 40th from 220).
    static func isBossLevel(_ id: Int) -> Bool { BossLevelsConfig.standard.contains(id) }
}
