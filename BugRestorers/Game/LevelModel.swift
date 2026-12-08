import Foundation

/// One level as stored in `Resources/levels_bugs.json` (a JSON array of these objects).
/// Contract from docs/07-architecture.md, plus the optional `seed` the generator used.
struct LevelDef: Codable, Equatable {
    let id: Int
    let paintingId: String
    let fragment: Int          // 0..3 of the 2x2 split: 0 top-left, 1 top-right, 2 bottom-left, 3 bottom-right
    let width: Int
    let height: Int
    let grime: [Int]           // -1 = none, else colour; row-major
    let layers: [Int]
    let special: [String]      // "none" / "sleeper:ant" / "crumb" / "frame" / "varnish"
    let charges: [String: Int] // species.rawValue -> charges (no ladybug)
    let par: Int
    let solution: [[Int]]      // [speciesIndex, r, c] in an optimal order
    let difficulty: Int        // 0 normal, 1 hard, 2 very hard
    let newMechanic: String?   // tutorial key: ant, ladybug, longhorn, undo, bee, caterpillar, double, sleeper, crumb, frame, scarab, varnish,
                               // and on 201+: lock, resin, arrow, mold, bridge, tunnel
    var seed: Int? = nil       // generator seed (informational)
    // Levels 201+ (spec 02 section 4.1). Optional keys: absent in levels 1-200 and in older files (decoded as nil).
    var locks: [[Int]]? = nil      // [keyFlat, lockFlat, lockFlat...] per key
    var resin: [Int]? = nil        // flat indices of resin cells
    var arrows: [[Int]]? = nil     // [flat, direction 0 up / 1 right / 2 down / 3 left]
    var mold: [Int]? = nil         // flat indices of mould cells
    var bridges: [[Int]]? = nil    // [flat, second colour] of two-tone cells
    var tunnels: [[Int]]? = nil    // [flatA, flatB] pairs of tunnel cells (clean cells)
    /// docs/09 section 3: true on the 26 boss levels (JSON key "boss"; absent elsewhere and in older files).
    var boss: Bool? = nil

    /// Boss level ("Трудная реставрация", red frame): the JSON flag.
    var isBoss: Bool { boss ?? false }

    /// Typed charges; unknown keys are ignored.
    var typedCharges: [Species: Int] {
        var out: [Species: Int] = [:]
        for (k, v) in charges {
            if let s = Species(rawValue: k) { out[s] = v }
        }
        return out
    }

    /// Species shown in the squad bar, in `Species.allCases` order.
    var squad: [Species] { Species.playable.filter { charges[$0.rawValue] != nil } }

    /// Typed solution moves; malformed entries are skipped.
    var solutionMoves: [(species: Species, pos: Pos)] {
        solution.compactMap { m -> (species: Species, pos: Pos)? in
            guard m.count == 3, let s = Species(index: m[0]) else { return nil }
            return (s, Pos(m[1], m[2]))
        }
    }

    /// Painting index in `PaintingStore.paintings` for campaign level ids (painting k = levels 4k+1..4k+4).
    static func paintingIndex(forLevel id: Int) -> Int { max(0, id - 1) / 4 }
    static func fragment(forLevel id: Int) -> Int { max(0, id - 1) % 4 }
}

/// Loads `levels_bugs.json` from the main bundle. Never crashes: a missing/corrupt file or a
/// level id beyond the file falls back to the deterministic `Generator` (same algorithm as the tools).
final class LevelStore {
    static let shared = LevelStore()

    private(set) var levels: [LevelDef] = []
    private(set) var loadError: String?

    init(bundle: Bundle = .main, resource: String = "levels_bugs") {
        if let url = bundle.url(forResource: resource, withExtension: "json"),
           let data = try? Data(contentsOf: url) {
            do {
                levels = try LevelStore.decode(data)
            } catch {
                loadError = "levels_bugs.json: \(error)"
            }
        } else {
            loadError = "levels_bugs.json not found in bundle"
        }
        levels.sort { $0.id < $1.id }
    }

    /// Accepts a top-level array or an object {"levels": [...]}.
    static func decode(_ data: Data) throws -> [LevelDef] {
        let dec = JSONDecoder()
        if let arr = try? dec.decode([LevelDef].self, from: data) { return arr }
        struct Wrapper: Decodable { let levels: [LevelDef] }
        return try dec.decode(Wrapper.self, from: data).levels
    }

    var count: Int { levels.count }

    /// Stored level, or a generated one (ids > stored count, broken file). `paintingIds` is used for the
    /// fallback's paintingId (pass `PaintingStore.shared.paintings.map(\.id)`).
    func level(_ id: Int, paintingIds: [String] = []) -> LevelDef {
        if id >= 1, id <= levels.count, levels[id - 1].id == id, LevelStore.isValid(levels[id - 1]) {
            return levels[id - 1]
        }
        if let lv = levels.first(where: { $0.id == id }), LevelStore.isValid(lv) { return lv }
        return LevelStore.generatedLevel(id, paintingIds: paintingIds)
    }

    static func generatedLevel(_ id: Int, paintingIds: [String]) -> LevelDef {
        let idx = LevelDef.paintingIndex(forLevel: id)
        let pid = paintingIds.isEmpty ? "painting_\(idx)" : paintingIds[idx % paintingIds.count]
        let params = Generator.params(forLevel: max(1, id))
        var seed = UInt64(max(1, id)) &* 7919
        for k in 0..<10 {
            if let lv = Generator.makeLevel(id: id, paintingId: pid, fragment: LevelDef.fragment(forLevel: id),
                                            params: params, seed: seed) {
                return lv
            }
            seed = seed &+ UInt64(1_000_003) &* UInt64(k + 1)
        }
        // Last resort: a trivial 6x6 level with one ant segment.
        var grime = [Int](repeating: -1, count: 36)
        var layers = [Int](repeating: 0, count: 36)
        for c in 1...4 { grime[2 * 6 + c] = 0; layers[2 * 6 + c] = 1 }
        return LevelDef(id: id, paintingId: pid, fragment: LevelDef.fragment(forLevel: id), width: 6, height: 6,
                        grime: grime, layers: layers, special: [String](repeating: "none", count: 36),
                        charges: ["ant": 2], par: 1, solution: [[0, 2, 2]], difficulty: 0, newMechanic: nil, seed: nil)
    }

    /// Structural sanity check (array sizes, solution shape).
    static func isValid(_ lv: LevelDef) -> Bool {
        let n = lv.width * lv.height
        let inRange = { (i: Int) in i >= 0 && i < n }
        let mechOK = (lv.locks ?? []).allSatisfy { $0.count >= 2 && $0.allSatisfy(inRange) }
            && (lv.resin ?? []).allSatisfy(inRange) && (lv.mold ?? []).allSatisfy(inRange)
            && (lv.arrows ?? []).allSatisfy { $0.count == 2 && inRange($0[0]) }
            && (lv.bridges ?? []).allSatisfy { $0.count == 2 && inRange($0[0]) }
            && (lv.tunnels ?? []).allSatisfy { $0.count == 2 && $0.allSatisfy(inRange) }
        return lv.width > 0 && lv.height > 0 && lv.grime.count == n && lv.layers.count == n
            && lv.special.count == n && lv.solution.allSatisfy { $0.count == 3 } && mechOK
    }
}
