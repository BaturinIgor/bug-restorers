import Foundation

// Deterministic level generator. Line-by-line port of tools/gen_levels.py (`generate`, `_try_once`,
// `_finish`, `_shape`, `_cut`, `_neighbour_colours`, `_group_size_with`, `frame_cells`, `params_for_level`).
// Every RNG call happens in the same order as in Python, and par / solution / base charges come from the
// same solver (Solver.swift), so the same params + seed give the same level (Tests/GeneratorTests.swift).
// If you change anything here, change the Python file too and refresh the golden tests.

struct SplitMix64 {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Uniform-ish in 0..<n (modulo, exactly as Python). n must be > 0.
    mutating func int(_ n: Int) -> Int { Int(next() % UInt64(n)) }
}

extension SplitMix64 {
    init(seed: UInt64) { self.init(state: seed) }
}

/// Generator parameters (Python dict returned by `params_for_level`). Densities and touchPct are integer percents.
struct GenParams: Equatable {
    var width: Int
    var height: Int
    var species: [Species]
    var piecesMin: Int
    var piecesMax: Int
    /// Spare charges on top of the optimal solution (never below 1).
    var slack: Int
    var densityMin: Int
    var densityMax: Int
    var colors: Int
    /// Chance (percent) that a piece is laid touching a same-colour piece (0 on levels 1-7).
    var touchPct: Int = 0
    /// Levels >= 4: one big bee / caterpillar / scarab piece, and the optimal solution must eat >= 10 cells in one move.
    var combo = false
    /// Guest bug (levels 4-20: caterpillar): lays only the combo piece, makes at most one move in the optimal
    /// solution and gets exactly that charge (no slack). nil = no guest.
    var guest: Species?
    /// Bug introduced on this level (1, 11, 21, 31, 121): always gets at least one charge.
    var introduce: Species?
    var doublesMin = 0
    var doublesMax = 0
    var sleepersMin = 0
    var sleepersMax = 0
    var crumbsMin = 0
    var crumbsMax = 0
    var varnishMin = 0
    var varnishMax = 0
    var frameShape = 0
    var difficulty = 0
    // Levels 201+ (spec 02 section 4.1): counts per mechanic; all 0 below 201 (no RNG draw, no `Mechanics`).
    var locksMin = 0
    var locksMax = 0
    var resinMin = 0
    var resinMax = 0
    var arrowsMin = 0
    var arrowsMax = 0
    var moldMin = 0
    var moldMax = 0
    var bridgesMin = 0
    var bridgesMax = 0
    var tunnelsMin = 0
    var tunnelsMax = 0

    var hasMechanics: Bool { locksMax > 0 || resinMax > 0 || arrowsMax > 0 || moldMax > 0 || bridgesMax > 0 || tunnelsMax > 0 }
}

extension GeneratedLevel {
    /// LevelDef with the optional keys of levels 201+ filled from `mech`.
    func levelDef(id: Int, paintingId: String, fragment: Int, newMechanic: String? = nil, seed: Int? = nil) -> LevelDef {
        let k = mech?.levelKeys
        return LevelDef(id: id, paintingId: paintingId, fragment: fragment, width: width, height: height,
                        grime: grime, layers: layers, special: special, charges: charges, par: par,
                        solution: solution, difficulty: difficulty, newMechanic: newMechanic, seed: seed,
                        locks: k?.locks, resin: k?.resin, arrows: k?.arrows, mold: k?.mold, bridges: k?.bridges,
                        tunnels: k?.tunnels)
    }
}

/// Output of `Generator.generate` (no id / painting yet).
struct GeneratedLevel: Equatable {
    var width: Int
    var height: Int
    var grime: [Int]
    var layers: [Int]
    var special: [String]
    var charges: [String: Int]
    var par: Int
    var solution: [[Int]]
    var difficulty: Int
    /// Levels 201+ only.
    var mech: Mechanics? = nil
}

enum Generator {
    static let maxAttempts = 40
    static let placeTries = 300
    static let fillerFails = 6
    /// A touching piece may not grow its same-colour group beyond this many cells.
    static let maxComp = 24
    /// "Glutton!" size; levels >= `comboFrom` need such a move in the optimal solution.
    static let comboMin = 10
    /// First level with a combo piece (levels 1-3 are the tutorial).
    static let comboFrom = 4
    /// Levels where a guest caterpillar lays the combo piece before any combo bug is unlocked.
    static let guestLevels = 4...20

    // MARK: difficulty table (spec section 6) + saw-tooth

    private struct Band {
        let first: Int, last: Int, size: Int, species: [Species]
        let pMin: Int, pMax: Int, slack: Int, dMin: Int, dMax: Int, colors: Int, touch: Int
    }

    private static let allFive: [Species] = [.ant, .longhorn, .bee, .caterpillar, .scarab]
    private static let four: [Species] = [.ant, .longhorn, .bee, .caterpillar]

    private static let bands: [Band] = [
        Band(first: 1, last: 7, size: 6, species: [.ant], pMin: 3, pMax: 5, slack: 3, dMin: 40, dMax: 55, colors: 4, touch: 0),
        Band(first: 8, last: 10, size: 6, species: [.ant], pMin: 3, pMax: 5, slack: 3, dMin: 40, dMax: 55, colors: 4, touch: 10),
        Band(first: 11, last: 20, size: 7, species: [.ant, .longhorn], pMin: 5, pMax: 7, slack: 3, dMin: 50, dMax: 60, colors: 4, touch: 15),
        Band(first: 21, last: 30, size: 7, species: [.ant, .longhorn, .bee], pMin: 5, pMax: 7, slack: 3, dMin: 55, dMax: 65, colors: 5, touch: 20),
        Band(first: 31, last: 40, size: 8, species: four, pMin: 7, pMax: 9, slack: 2, dMin: 60, dMax: 70, colors: 5, touch: 30),
        Band(first: 41, last: 60, size: 8, species: four, pMin: 8, pMax: 10, slack: 2, dMin: 65, dMax: 75, colors: 6, touch: 35),
        Band(first: 61, last: 80, size: 8, species: four, pMin: 8, pMax: 10, slack: 2, dMin: 70, dMax: 80, colors: 6, touch: 40),
        Band(first: 81, last: 100, size: 9, species: four, pMin: 9, pMax: 11, slack: 2, dMin: 70, dMax: 80, colors: 6, touch: 40),
        Band(first: 101, last: 120, size: 9, species: four, pMin: 10, pMax: 12, slack: 1, dMin: 70, dMax: 85, colors: 6, touch: 40),
        Band(first: 121, last: 140, size: 9, species: allFive, pMin: 10, pMax: 12, slack: 1, dMin: 75, dMax: 85, colors: 6, touch: 40),
        Band(first: 141, last: 200, size: 10, species: allFive, pMin: 11, pMax: 14, slack: 1, dMin: 75, dMax: 90, colors: 6, touch: 40),
        Band(first: 201, last: 500, size: 10, species: allFive, pMin: 11, pMax: 14, slack: 1, dMin: 75, dMax: 90, colors: 6, touch: 40),
    ]

    static let newMechanic: [Int: String] = [1: "ant", 4: "guest_caterpillar", 6: "ladybug", 11: "longhorn", 15: "undo", 21: "bee", 31: "caterpillar",
                                             41: "double", 61: "sleeper", 81: "crumb", 101: "frame", 121: "scarab", 141: "varnish",
                                             201: "lock", 251: "resin", 301: "arrow", 351: "mold", 401: "bridge", 451: "tunnel",
                                             // 501-951: first level of each mechanic-pair block (Python NEW_MECHANIC)
                                             501: "lock+arrow", 551: "resin+mold", 601: "bridge+tunnel", 651: "lock+mold",
                                             701: "arrow+tunnel", 751: "resin+bridge", 801: "mold+tunnel", 851: "lock+bridge",
                                             901: "arrow+resin", 951: "lock+tunnel"]

    /// Number of campaign levels shipped in levels_bugs.json.
    static let levelCount = 1000

    /// Mechanics of levels 201+, a new one every 50 levels (Python `MECH_BANDS`).
    enum Mechanic: String, CaseIterable {
        case lock, resin, arrow, mold, bridge, tunnel
    }
    static let mechanicBands: [(first: Int, mechanic: Mechanic)] =
        [(201, .lock), (251, .resin), (301, .arrow), (351, .mold), (401, .bridge), (451, .tunnel)]
    /// Levels 501+ (Python `MECH_PAIRS`): every 50 levels a new pair of mechanics, both on every level of the
    /// block (first with its own count, second with the "back" count); cycles past level 1000.
    static let pairsFrom = 501
    static let mechanicPairs: [(Mechanic, Mechanic)] =
        [(.lock, .arrow), (.resin, .mold), (.bridge, .tunnel), (.lock, .mold), (.arrow, .tunnel),
         (.resin, .bridge), (.mold, .tunnel), (.lock, .bridge), (.arrow, .resin), (.lock, .tunnel)]
    static func mechanicPair(forLevel levelId: Int) -> (Mechanic, Mechanic) {
        mechanicPairs[((levelId - pairsFrom) / 50) % mechanicPairs.count]
    }
    /// Count (min, max) on the band's own levels / when it comes back on an even level of a later band.
    static func mechanicCount(_ m: Mechanic, back: Bool) -> (Int, Int) {
        switch m {
        case .lock: return back ? (1, 1) : (1, 2)
        case .resin: return back ? (1, 2) : (2, 4)
        case .arrow: return back ? (1, 2) : (2, 3)
        case .mold: return back ? (1, 1) : (1, 2)
        case .bridge: return back ? (1, 2) : (2, 3)
        case .tunnel: return (1, 1)
        }
    }

    /// Python `mechanics_for_level`: the band's mechanic on every level, plus on even levels one earlier 201+
    /// mechanic in rotation. Empty below 201.
    static func mechanics(forLevel levelId: Int) -> [(mechanic: Mechanic, min: Int, max: Int)] {
        if levelId >= pairsFrom {
            let (a, b) = mechanicPair(forLevel: levelId)
            let ca = mechanicCount(a, back: false), cb = mechanicCount(b, back: true)
            return [(mechanic: a, min: ca.0, max: ca.1), (mechanic: b, min: cb.0, max: cb.1)]
        }
        let own = mechanicBands.indices.filter { mechanicBands[$0].first <= levelId }
        guard let k = own.last else { return [] }
        let m = mechanicBands[k].mechanic
        let c = mechanicCount(m, back: false)
        var out = [(mechanic: m, min: c.0, max: c.1)]
        let prev = mechanicBands[..<k].map(\.mechanic)
        if !prev.isEmpty && levelId % 2 == 0 {
            let b = prev[(levelId / 2) % prev.count]
            let cb = mechanicCount(b, back: true)
            out.append((mechanic: b, min: cb.0, max: cb.1))
        }
        return out
    }

    // MARK: levels 201+ (Dec 2026 curve; Python CURVE_TIERS / curve_role / _params_curve)

    /// (first, last, piecesMin, piecesMax, slack of a normal level); last nil = open end. Levels past `levelCount`
    /// are generated here without seed tuning, so their tier is a bit milder than the bundled 501-1000 one.
    private static let curveTiers: [(first: Int, last: Int?, pMin: Int, pMax: Int, slack: Int)] = [
        (first: 201, last: 300, pMin: 11, pMax: 12, slack: 3),
        (first: 301, last: 400, pMin: 12, pMax: 13, slack: 2),
        (first: 401, last: 500, pMin: 13, pMax: 14, slack: 2),
        (first: 501, last: 1000, pMin: 13, pMax: 14, slack: 2),
        (first: 1001, last: nil, pMin: 12, pMax: 13, slack: 2),
    ]

    /// Saw-tooth role of a level 201+ (first match wins).
    enum CurveRole: String {
        case boss, veryHard = "very_hard", hard, breather, ramp, normal
    }

    static func curveRole(_ id: Int) -> CurveRole {
        if isBossLevel(id) { return .boss }
        if id % 10 == 0 { return .veryHard }
        if id % 5 == 0 { return .hard }
        if isBossLevel(id - 1) || isBossLevel(id - 2) || (isBossLevel(id - 3) && (id - 3) % 50 == 0) { return .breather }
        if isBossLevel(id + 1) || isBossLevel(id + 2) { return .ramp }
        return .normal
    }

    /// Parameters for campaign level `levelId` (1-based): 1-200 from the band table, 201+ from the tier curve with
    /// the saw-tooth roles (every 10th very hard: slack 1 +3 pieces; every other 5th hard: slack - 1, +2 pieces;
    /// bosses; breather after a boss: slack + 1, -2 pieces; ramp before it: +1 piece). Spare charges never below 1.
    static func params(forLevel levelId: Int) -> GenParams {
        guard levelId > 200 else { return legacyParams(forLevel: levelId) }
        var p = legacyParams(forLevel: levelId)
        let t = curveTiers.first(where: { $0.first <= levelId && levelId <= ($0.last ?? Int.max) })
            ?? curveTiers[curveTiers.count - 1]
        p.piecesMin = t.pMin
        p.piecesMax = t.pMax
        p.slack = t.slack
        p.difficulty = 0
        switch curveRole(levelId) {
        case .boss, .veryHard:
            p.difficulty = 2
            p.piecesMin += 3; p.piecesMax += 3
            p.slack = 1
        case .hard:
            p.difficulty = 1
            p.piecesMin += 2; p.piecesMax += 2
            p.slack = max(1, p.slack - 1)
        case .breather:
            p.piecesMin -= 2; p.piecesMax -= 2
            p.slack += 1
        case .ramp:
            p.piecesMin += 1; p.piecesMax += 1
        case .normal:
            break
        }
        return p
    }

    /// Parameters of the 500-level build (Python `params_legacy`; ids past 200 use the last band). Levels 1-200
    /// and the bundled boss levels 201-500 were generated with these.
    static func legacyParams(forLevel levelId: Int) -> GenParams {
        let b = bands.first(where: { $0.first <= levelId && levelId <= $0.last }) ?? bands[bands.count - 1]
        var p = GenParams(width: b.size, height: b.size, species: b.species, piecesMin: b.pMin, piecesMax: b.pMax,
                          slack: b.slack, densityMin: b.dMin, densityMax: b.dMax, colors: b.colors)
        p.touchPct = b.touch
        p.combo = levelId >= comboFrom
        if guestLevels.contains(levelId) { p.guest = .caterpillar }
        p.introduce = Species.playable.first { $0.unlockLevel == levelId }
        if levelId >= 41 {
            (p.doublesMin, p.doublesMax) = levelId <= 60 ? (1, 2) : (1, 3)
        }
        if levelId >= 61 {
            (p.sleepersMin, p.sleepersMax) = (1, 1)
        }
        if levelId >= 81 {
            (p.crumbsMin, p.crumbsMax) = (1, 3)
        }
        if levelId >= 101 && levelId <= 120 {
            p.frameShape = (levelId - 101) % 10 + 1
        } else if levelId > 120 && levelId % 3 == 0 {
            p.frameShape = (levelId / 3) % 10 + 1
        }
        if levelId >= 141 {
            (p.varnishMin, p.varnishMax) = levelId <= 200 ? (1, 2) : (0, 1)
        }
        for m in mechanics(forLevel: levelId) {
            switch m.mechanic {
            case .lock: (p.locksMin, p.locksMax) = (m.min, m.max)
            case .resin: (p.resinMin, p.resinMax) = (m.min, m.max)
            case .arrow: (p.arrowsMin, p.arrowsMax) = (m.min, m.max)
            case .mold: (p.moldMin, p.moldMax) = (m.min, m.max)
            case .bridge: (p.bridgesMin, p.bridgesMax) = (m.min, m.max)
            case .tunnel: (p.tunnelsMin, p.tunnelsMax) = (m.min, m.max)
            }
        }
        if levelId <= 3 {
            p.piecesMin = 3; p.piecesMax = 3
            p.densityMin = 0; p.densityMax = 40
        }
        // Saw-tooth. Slack never goes below 1.
        if levelId % 20 == 0 {
            p.difficulty = 2
            p.piecesMin += 3; p.piecesMax += 3
            p.slack = 1
        } else if levelId % 5 == 0 && levelId > 10 {
            p.difficulty = 1
            p.piecesMin += 2; p.piecesMax += 2
            p.slack = max(1, p.slack - 1)
        } else if levelId % 5 == 1 && levelId > 11 {
            p.slack += 1
        }
        return p
    }

    /// Daily puzzle (spec 9): 8x8, 4 species, like levels 61-80, no saw-tooth.
    static func dailyParams() -> GenParams {
        var p = legacyParams(forLevel: 62)
        p.difficulty = 0
        p.introduce = nil
        p.guest = nil
        return p
    }

    /// Daily seed = yyyymmdd of the given date in the given calendar (default: Gregorian, UTC).
    static func dailySeed(for date: Date, timeZone: TimeZone = TimeZone(identifier: "UTC")!) -> UInt64 {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return UInt64((c.year ?? 2026) * 10000 + (c.month ?? 1) * 100 + (c.day ?? 1))
    }

    // MARK: frame shapes

    /// Frame cells (flat indices, sorted) for shape 1...10; 0 or unknown = none. Every shape has frame cells
    /// inside the playing area ("bars"): pieces laid across them are cut, so no ray can cross.
    static func frameCells(shape: Int, width w: Int, height h: Int) -> [Int] {
        var s = Set<Int>()
        func add(_ r: Int, _ c: Int) {
            if r >= 0 && r < h && c >= 0 && c < w { s.insert(r * w + c) }
        }
        func cornersTri(_ k: Int, top: Bool = true, bottom: Bool = true) {
            for r in 0..<h {
                for c in 0..<w {
                    if top && (r + c < k || r + (w - 1 - c) < k) { add(r, c) }
                    if bottom && ((h - 1 - r) + c < k || (h - 1 - r) + (w - 1 - c) < k) { add(r, c) }
                }
            }
        }
        let mr = h / 2, mc = w / 2
        switch shape {
        case 1: cornersTri(2); for d in -1...1 { add(mr + d, mc) }
        case 2: for (dr, dc) in [(0, 0), (-1, 0), (1, 0), (0, -1), (0, 1)] { add(mr + dr, mc + dc) }
        case 3: cornersTri(3); for d in -1...1 { add(mr, mc + d) }
        case 4: for d in 0...1 { add(d, mc); add(h - 1 - d, mc); add(mr, d); add(mr, w - 1 - d) }
        case 5: for dr in -1...1 { for dc in -1...1 { add(mr + dr, mc + dc) } }
        case 6: cornersTri(4, top: true, bottom: false); for d in 1...3 { add(h - d, mc) }
        case 7: for d in -1...1 { add(mr + d, 2); add(mr + d, w - 3) }
        case 8:
            for r in 0...1 {
                for c in 0...1 { add(r, c); add(r, w - 1 - c); add(h - 1 - r, c); add(h - 1 - r, w - 1 - c) }
            }
            add(mr, mc)
        case 9: cornersTri(2); for d in -1...1 { add(mr + d, mc + d) }
        case 10:
            cornersTri(4, top: false, bottom: true)
            add(0, mc); add(0, 0); add(0, w - 1)
            add(mr - 1, mc); add(mr, mc)
        default: break
        }
        return s.sorted()
    }

    // MARK: generation

    private struct Piece {
        var species: Species
        var cells: [Int]   // flat, shape order
        var color: Int
    }

    /// One attempt before solving (Python `_try_once` result).
    private struct Pending {
        var grime: [Int]
        var layers: [Int]
        var special: [SpecialCell]
        var sleeper: [Species?]
        var interesting: Bool
        var slackRolls: [Int]
        var mech: Mechanics?
    }

    private static let bfsDirs = [(-1, 0), (0, 1), (1, 0), (0, -1)]  // up, right, down, left

    /// Random piece shape as (r, c) cells. `big` = the combo piece (bee/scarab arms 2-3, caterpillar 10-13).
    private static func shape(_ rng: inout SplitMix64, _ species: Species, _ w: Int, _ h: Int, big: Bool = false) -> [(Int, Int)] {
        switch species {
        case .ant:
            let L = 2 + rng.int(4)
            let r = rng.int(h)
            let c = rng.int(w - L + 1)
            return (0..<L).map { (r, c + $0) }
        case .longhorn:
            let L = 2 + rng.int(4)
            let c = rng.int(w)
            let r = rng.int(h - L + 1)
            return (0..<L).map { (r + $0, c) }
        case .bee, .scarab:
            let r = rng.int(h)
            let c = rng.int(w)
            var cells = [(r, c)]
            for ray in species.rays {
                let L = (big ? 2 : 1) + rng.int(2)
                for k in 1...L { cells.append((r + ray.dr * k, c + ray.dc * k)) }
            }
            return cells
        case .caterpillar:
            let r = rng.int(h)
            let c = rng.int(w)
            let target = big ? 10 + rng.int(4) : 4 + rng.int(5)
            var cells = [(r, c)]
            var seen = Set<Int>([r * 1000 + c])
            var guardCount = 0
            while cells.count < target && guardCount < 80 {
                guardCount += 1
                let a = cells[rng.int(cells.count)]
                let d = bfsDirs[rng.int(4)]
                let nr = a.0 + d.0, nc = a.1 + d.1
                if nr >= 0 && nr < h && nc >= 0 && nc < w && !seen.contains(nr * 1000 + nc) {
                    seen.insert(nr * 1000 + nc)
                    cells.append((nr, nc))
                }
            }
            return cells
        case .ladybug:
            return []  // never requested
        }
    }

    private static func range(_ rng: inout SplitMix64, _ lo: Int, _ hi: Int) -> Int {
        if hi <= lo { return lo }
        return lo + rng.int(hi - lo + 1)
    }

    private static let placeOrder: [Species: Int] = [.scarab: 0, .bee: 1, .caterpillar: 2, .longhorn: 3, .ant: 4, .ladybug: 5]

    /// One attempt (all RNG draws); nil if a base piece could not be placed.
    private static func tryOnce(_ p: GenParams, _ rng: inout SplitMix64) -> Pending? {
        let w = p.width, h = p.height, n = w * h
        let species = p.species
        guard w > 0, h > 0, !species.isEmpty, p.colors > 0 else { return nil }
        var grime = [Int](repeating: -1, count: n)
        var layers = [Int](repeating: 0, count: n)
        var special = [SpecialCell](repeating: .none, count: n)
        var sleeper = [Species?](repeating: nil, count: n)
        for i in frameCells(shape: p.frameShape, width: w, height: h) { special[i] = .frame }
        let playable = special.filter { $0 != .frame }.count

        // 1. piece list
        let nPieces = range(&rng, p.piecesMin, p.piecesMax)
        var plist: [Species] = []
        for k in 0..<max(0, nPieces) {
            plist.append(k < species.count ? species[k] : species[rng.int(species.count)])
        }
        plist.sort { (placeOrder[$0] ?? 9) < (placeOrder[$1] ?? 9) }
        var bigSpecies: Species?
        if p.combo {
            // on levels 4-20 the guest lays the combo piece
            let pool = species + (p.guest.map { [$0] } ?? [])
            let cands = [Species.bee, .caterpillar, .scarab].filter { pool.contains($0) }
            if !cands.isEmpty {
                bigSpecies = cands[rng.int(cands.count)]
            }
        }

        var pieces: [Piece] = []
        var filled = 0

        /// Shape without frame cells; nil if off the board, overlapping grime, or < 2 cells left.
        func cut(_ cells: [(Int, Int)]) -> [Int]? {
            var out: [Int] = []
            for (r, c) in cells {
                if r < 0 || c < 0 || r >= h || c >= w { return nil }
                let i = r * w + c
                if grime[i] >= 0 { return nil }
                if special[i] != .frame { out.append(i) }
            }
            return out.count >= 2 ? out : nil
        }

        func neighbourColours(_ flat: [Int]) -> [Int] {
            let own = Set(flat)
            var cols = Set<Int>()
            for i in flat {
                let r = i / w, c = i % w
                for dr in -1...1 {
                    for dc in -1...1 {
                        let nr = r + dr, nc = c + dc
                        if nr >= 0 && nr < h && nc >= 0 && nc < w {
                            let j = nr * w + nc
                            if !own.contains(j) && grime[j] >= 0 { cols.insert(grime[j]) }
                        }
                    }
                }
            }
            return cols.sorted()
        }

        func groupSize(_ flat: [Int], _ col: Int) -> Int {
            let own = Set(flat)
            var seen = own
            var stack = flat
            while let i = stack.popLast() {
                let r = i / w, c = i % w
                for dr in -1...1 {
                    for dc in -1...1 {
                        let nr = r + dr, nc = c + dc
                        if nr >= 0 && nr < h && nc >= 0 && nc < w {
                            let j = nr * w + nc
                            if !seen.contains(j) && (own.contains(j) || grime[j] == col) {
                                seen.insert(j)
                                stack.append(j)
                            }
                        }
                    }
                }
            }
            return seen.count
        }

        func commit(_ sp: Species, _ flat: [Int], _ col: Int) {
            for i in flat { grime[i] = col; layers[i] = 1 }
            pieces.append(Piece(species: sp, cells: flat, color: col))
            filled += flat.count
        }

        func place(_ sp: Species, big: Bool = false) -> Bool {
            var toucher = false
            if p.touchPct > 0 && !pieces.isEmpty && !big {
                toucher = rng.int(100) < p.touchPct
            }
            if toucher {
                for _ in 0..<placeTries {
                    guard let flat = cut(shape(&rng, sp, w, h)) else { continue }
                    let cols = neighbourColours(flat)
                    if cols.isEmpty { continue }
                    let col = cols[rng.int(cols.count)]
                    if groupSize(flat, col) <= maxComp {
                        commit(sp, flat, col)
                        return true
                    }
                }
            }
            for _ in 0..<placeTries {
                let flat = cut(shape(&rng, sp, w, h, big: big))
                let col = rng.int(p.colors)
                guard let f = flat, !(big && f.count < comboMin) else { continue }
                if groupSize(f, col) == f.count {   // no same-colour neighbour
                    commit(sp, f, col)
                    return true
                }
            }
            return false
        }

        // 2. base pieces (combo piece first)
        if let bs = bigSpecies, !place(bs, big: true) { return nil }
        for sp in plist {
            if !place(sp) { return nil }
        }
        // 3. filler up to the minimum density
        var fails = 0
        while filled * 100 < p.densityMin * playable && fails < fillerFails {
            if !place(species[rng.int(species.count)]) { fails += 1 }
        }

        // 7. interestingness of the shapes (before specials)
        var interesting = true
        if species.count >= 2 && !pieces.isEmpty {
            var counts: [Species: Int] = [:]
            for pc in pieces { counts[pc.species, default: 0] += 1 }
            if (counts.values.max() ?? 0) * 100 > 70 * pieces.count { interesting = false }
        }

        // 4. doubles: whole pieces get 2 layers
        let nDouble = min(range(&rng, p.doublesMin, p.doublesMax), pieces.count)
        var cand = Array(0..<pieces.count)
        for _ in 0..<max(0, nDouble) {
            let k = cand.remove(at: rng.int(cand.count))
            for i in pieces[k].cells { layers[i] = 2 }
        }
        // varnish: one inner cell of an ant / longhorn run (>= 3 cells)
        let nVarnish = range(&rng, p.varnishMin, p.varnishMax)
        cand = pieces.indices.filter { (pieces[$0].species == .ant || pieces[$0].species == .longhorn) && pieces[$0].cells.count >= 3 }
        for _ in 0..<max(0, min(nVarnish, cand.count)) {
            let k = cand.remove(at: rng.int(cand.count))
            let cells = pieces[k].cells
            special[cells[1 + rng.int(cells.count - 2)]] = .varnish
        }
        // 4b. levels 201+: locks, resin, arrows, mould, two-tone cells, tunnels
        var taken = Set<Int>()
        var mech: Mechanics?
        if p.hasMechanics {
            var m = Mechanics(count: n)
            placeMechanics(p, &rng, w: w, h: h, grime: grime, layers: layers, special: special,
                           pieces: pieces.map(\.cells), taken: &taken, mech: &m)
            mech = m
        }
        // 5. sleepers (species of a random piece) and crumbs (not on a mechanic cell)
        let nSleep = range(&rng, p.sleepersMin, p.sleepersMax)
        cand = (0..<n).filter { grime[$0] >= 0 && special[$0] == .none && !taken.contains($0) }
        for _ in 0..<max(0, min(nSleep, cand.count)) {
            let i = cand.remove(at: rng.int(cand.count))
            special[i] = .sleeper
            sleeper[i] = pieces[rng.int(pieces.count)].species
        }
        let nCrumb = range(&rng, p.crumbsMin, p.crumbsMax)
        for _ in 0..<max(0, min(nCrumb, cand.count)) {
            let i = cand.remove(at: rng.int(cand.count))
            special[i] = .crumb
        }
        // slack rolls, mapped onto the species of the optimal solution in `finish`
        var rolls: [Int] = []
        for _ in 0..<max(0, p.slack) { rolls.append(rng.int(1 << 16)) }
        return Pending(grime: grime, layers: layers, special: special, sleeper: sleeper,
                       interesting: interesting, slackRolls: rolls, mech: mech)
    }

    /// Sorted 8-connected group of the cells with the primary colour of cell `i` (Python `_colour_group`).
    private static func colourGroup(_ i: Int, w: Int, h: Int, grime: [Int]) -> [Int] {
        let col = grime[i]
        var seen = Set<Int>([i])
        var stack = [i]
        while let j = stack.popLast() {
            let r = j / w, c = j % w
            for dr in -1...1 {
                for dc in -1...1 {
                    let nr = r + dr, nc = c + dc
                    if nr >= 0 && nr < h && nc >= 0 && nc < w {
                        let k = nr * w + nc
                        if !seen.contains(k) && grime[k] == col {
                            seen.insert(k)
                            stack.append(k)
                        }
                    }
                }
            }
        }
        return seen.sorted()
    }

    /// Levels 201+ (Python `_place_mechanics`): locks, resin, arrows, mould, two-tone cells, tunnels, in this
    /// order; each draws its count with `range`, so nothing is drawn when a mechanic is off. Cells used by a
    /// mechanic go into `taken`.
    private static func placeMechanics(_ p: GenParams, _ rng: inout SplitMix64, w: Int, h: Int, grime: [Int],
                                       layers: [Int], special: [SpecialCell], pieces: [[Int]],
                                       taken: inout Set<Int>, mech m: inout Mechanics) {
        let n = w * h
        func free(_ i: Int) -> Bool { grime[i] >= 0 && special[i] == .none && !taken.contains(i) }
        func nb4(_ i: Int) -> [(d: Int, j: Int)] {
            let r = i / w, c = i % w
            var out: [(d: Int, j: Int)] = []
            for (d, dir) in bfsDirs.enumerated() {
                let nr = r + dir.0, nc = c + dir.1
                if nr >= 0 && nr < h && nc >= 0 && nc < w { out.append((d: d, j: nr * w + nc)) }
            }
            return out
        }
        // locks: an inner cell of a piece (>= 3 cells); its key: a cell of the same colour group, >= 2 cells away
        let nLock = range(&rng, p.locksMin, p.locksMax)
        var cand = pieces.indices.filter { pieces[$0].count >= 3 }
        for _ in 0..<max(0, nLock) {
            if cand.isEmpty { break }
            let cells = pieces[cand.remove(at: rng.int(cand.count))]
            let lock = cells[1 + rng.int(cells.count - 2)]
            if !free(lock) { continue }
            let lr = lock / w, lc = lock % w
            let keys = colourGroup(lock, w: w, h: h, grime: grime).filter {
                free($0) && max(abs($0 / w - lr), abs($0 % w - lc)) >= 2
            }
            if keys.isEmpty { continue }
            let key = keys[rng.int(keys.count)]
            m.lockKey[lock] = key
            taken.insert(lock)
            taken.insert(key)
        }
        // resin: cells with >= 2 same-colour 4-neighbours
        let nResin = range(&rng, p.resinMin, p.resinMax)
        var cells = (0..<n).filter { i in free(i) && nb4(i).filter { grime[$0.j] == grime[i] }.count >= 2 }
        for _ in 0..<max(0, min(nResin, cells.count)) {
            let i = cells.remove(at: rng.int(cells.count))
            m.resin[i] = true
            taken.insert(i)
        }
        // arrows: (cell, direction) with a same-colour neighbour that way and one at a right angle
        let nArrow = range(&rng, p.arrowsMin, p.arrowsMax)
        var arrows: [(i: Int, d: Int)] = []
        for i in 0..<n where free(i) {
            let same = Set(nb4(i).filter { grime[$0.j] == grime[i] }.map(\.d))
            for d in same.sorted() where same.contains((d + 1) % 4) || same.contains((d + 3) % 4) {
                arrows.append((i: i, d: d))
            }
        }
        for _ in 0..<max(0, nArrow) {
            if arrows.isEmpty { break }
            let a = arrows[rng.int(arrows.count)]
            m.arrow[a.i] = a.d
            taken.insert(a.i)
            arrows.removeAll { $0.i == a.i }
        }
        // mould: whole pieces (>= 3 cells, 1 layer, no special / mechanic on them)
        let nMold = range(&rng, p.moldMin, p.moldMax)
        cand = pieces.indices.filter { k in pieces[k].count >= 3 && pieces[k].allSatisfy { free($0) && layers[$0] == 1 } }
        for _ in 0..<max(0, min(nMold, cand.count)) {
            let pc = pieces[cand.remove(at: rng.int(cand.count))]
            if !pc.allSatisfy({ free($0) }) { continue }
            for i in pc {
                m.mold[i] = true
                taken.insert(i)
            }
        }
        // two-tone cells: 1 layer, a same-colour 4-neighbour and a 4-neighbour of another colour (2nd colour)
        let nBridge = range(&rng, p.bridgesMin, p.bridgesMax)
        var bridges: [(i: Int, others: [Int])] = []
        for i in 0..<n where free(i) && layers[i] == 1 {
            let nb = nb4(i)
            let own = nb.contains { grime[$0.j] == grime[i] }
            let others = Set(nb.compactMap { grime[$0.j] >= 0 && grime[$0.j] != grime[i] ? grime[$0.j] : nil }).sorted()
            if own && !others.isEmpty { bridges.append((i: i, others: others)) }
        }
        for _ in 0..<max(0, min(nBridge, bridges.count)) {
            let b = bridges.remove(at: rng.int(bridges.count))
            if !free(b.i) { continue }
            m.grime2[b.i] = b.others[rng.int(b.others.count)]
            taken.insert(b.i)
        }
        // tunnels: clean cells A, B (not frame, not next to another tunnel), direction d: grime of colour col at
        // A - d and at B + d, in two different groups
        let nTunnel = range(&rng, p.tunnelsMin, p.tunnelsMax)
        for _ in 0..<max(0, nTunnel) {
            var group = [Int](repeating: -1, count: n)
            for i in 0..<n where grime[i] >= 0 && group[i] < 0 {
                for j in colourGroup(i, w: w, h: h, grime: grime) { group[j] = i }
            }
            func openCell(_ t: Int) -> Bool {
                if grime[t] >= 0 || special[t] != .none || m.tunnel[t] >= 0 { return false }
                let r = t / w, c = t % w
                for dr in -1...1 {
                    for dc in -1...1 {
                        let nr = r + dr, nc = c + dc
                        if nr >= 0 && nr < h && nc >= 0 && nc < w && m.tunnel[nr * w + nc] >= 0 { return false }
                    }
                }
                return true
            }
            var ins: [Int: [(a: Int, x: Int)]] = [:]   // key: direction * 64 + colour
            for a in 0..<n where openCell(a) {
                for (d, x) in nb4(a) where grime[x] >= 0 && m.grime2[x] < 0 {
                    ins[((d + 2) % 4) * 64 + grime[x], default: []].append((a: a, x: x))
                }
            }
            var pairs = Set<Int>()
            for (key, lst) in ins {
                let d = key / 64, col = key % 64
                let outs = ins[((d + 2) % 4) * 64 + col] ?? []
                for (a, x) in lst {
                    for (t, y) in outs {
                        let far = max(abs(a / w - t / w), abs(a % w - t % w)) >= 3
                        if a != t && far && group[x] != group[y] { pairs.insert(min(a, t) * n + max(a, t)) }
                    }
                }
            }
            if pairs.isEmpty { break }
            let sorted = pairs.sorted()
            let pick = sorted[rng.int(sorted.count)]
            let a = pick / n, t = pick % n
            m.tunnel[a] = t
            m.tunnel[t] = a
        }
    }

    /// Solves a pending attempt: (level, has a >= 10-cell move in the solution); nil if the solver gave up.
    /// With a guest bug the solution may use it at most once (Python `_finish`).
    private static func finish(_ p: GenParams, _ pend: Pending) -> (GeneratedLevel, Bool)? {
        let w = p.width, h = p.height, n = w * h
        let board = makeBoard(w, h, pend.grime, pend.layers, pend.special, pend.sleeper, pend.mech)
        var guest = p.guest
        if let g = guest, p.species.contains(g) { guest = nil }
        let solver = Solver(board: board, species: p.species + (guest.map { [$0] } ?? []))
        let best: (par: Int, usage: [Int], solution: [[Int]])
        if let g = guest {
            // the guest may make at most one move: par / solution under that cap (other bugs unlimited)
            var cap = [Int](repeating: 0, count: Solver.playN)
            let total = pend.layers.reduce(0, +)
            for s in p.species where s.index < Solver.playN { cap[s.index] = total }
            cap[g.index] = 1
            guard let sol = try? solver.bestWith(board, charges: cap) else { return nil }
            var usage = [Int](repeating: 0, count: Solver.playN)
            for m in sol { usage[m[0]] += 1 }
            best = (sol.count, usage, sol)
        } else {
            guard let b = try? solver.bestUnlimited(board) else { return nil }
            best = b
        }
        var charges: [String: Int] = [:]
        for s in p.species { charges[s.rawValue] = best.usage[s.index] }
        var rolls = pend.slackRolls
        // the bug introduced on this level always gets a charge (the first slack charge if the solution skips it)
        if let intro = p.introduce, charges[intro.rawValue] == 0, !rolls.isEmpty {
            rolls.removeFirst()
            charges[intro.rawValue] = 1
        }
        var used = p.species.filter { best.usage[$0.index] > 0 }
        if used.isEmpty { used = p.species }
        for roll in rolls {
            charges[used[roll % used.count].rawValue, default: 0] += 1
        }
        // the guest gets exactly what the optimal solution uses (0 or 1), never slack
        if let g = guest { charges[g.rawValue] = best.usage[g.index] }
        // bugs without charges are not part of the level (not shown in the squad)
        charges = charges.filter { $0.value > 0 }
        // combo: biggest move of the solution, replayed on the board
        var b = board
        var biggest = 0
        for m in best.solution {
            guard let sp = Species(index: m[0]) else { continue }
            let e = Rules.cellsToEat(board: b, species: sp, at: Pos(m[1], m[2]))
            biggest = max(biggest, e.count)
            Rules.apply(board: &b, cells: e)
        }
        var specialStrings: [String] = []
        specialStrings.reserveCapacity(n)
        for i in 0..<n {
            specialStrings.append(pend.special[i] == .sleeper ? "sleeper:" + (pend.sleeper[i] ?? .ant).rawValue : pend.special[i].rawValue)
        }
        let lv = GeneratedLevel(width: w, height: h, grime: pend.grime, layers: pend.layers, special: specialStrings,
                                charges: charges, par: best.par, solution: best.solution, difficulty: p.difficulty,
                                mech: pend.mech)
        return (lv, biggest >= comboMin)
    }

    private static func makeBoard(_ w: Int, _ h: Int, _ grime: [Int], _ layers: [Int],
                                  _ special: [SpecialCell], _ sleeper: [Species?], _ mech: Mechanics?) -> Board {
        var cells: [Cell] = []
        cells.reserveCapacity(w * h)
        for i in 0..<(w * h) {
            cells.append(Cell(grime: grime[i] >= 0 ? grime[i] : nil, layers: layers[i], special: special[i], sleeperSpecies: sleeper[i]))
        }
        return Board(width: w, height: h, cells: cells, mech: mech)
    }

    /// Deterministic: one SplitMix64 stream for all attempts. The first attempt that is interesting and (if
    /// `combo`) has a >= 10-cell move in its optimal solution; else the first solvable attempt; nil if none.
    static func generate(params p: GenParams, seed: UInt64) -> GeneratedLevel? {
        var rng = SplitMix64(seed: seed)
        var fallback: GeneratedLevel?
        for _ in 0..<maxAttempts {
            guard let pend = tryOnce(p, &rng) else { continue }
            if !(pend.interesting || fallback == nil) { continue }
            guard let res = finish(p, pend) else { continue }
            let (lv, combo) = res
            if pend.interesting && (combo || !p.combo) { return lv }
            if fallback == nil { fallback = lv }
        }
        return fallback
    }

    /// Generates a full LevelDef (daily puzzle, events, fallback for missing campaign levels).
    static func makeLevel(id: Int, paintingId: String, fragment: Int, params: GenParams, seed: UInt64) -> LevelDef? {
        guard let g = generate(params: params, seed: seed) else { return nil }
        return g.levelDef(id: id, paintingId: paintingId, fragment: fragment, newMechanic: newMechanic[id],
                          seed: seed <= UInt64(Int.max) ? Int(seed) : nil)
    }

    /// Daily puzzle for a date (id 0, painting chosen by the caller).
    static func dailyLevel(date: Date, paintingId: String) -> LevelDef? {
        let p = dailyParams()
        var seed = dailySeed(for: date)
        for _ in 0..<5 {
            if let lv = makeLevel(id: 0, paintingId: paintingId, fragment: 0, params: p, seed: seed) { return lv }
            seed = seed &+ 1_000_003
        }
        return nil
    }
}
