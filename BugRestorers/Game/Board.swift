import Foundation

struct Pos: Hashable, Codable {
    var r: Int
    var c: Int
    init(r: Int, c: Int) { self.r = r; self.c = c }
    init(_ r: Int, _ c: Int) { self.r = r; self.c = c }
}

enum SpecialCell: String, Codable {
    case none, sleeper, crumb, frame, varnish
}

struct Cell: Codable, Equatable {
    var grime: Int?          // grime colour 0..5, nil = clean
    var layers: Int          // 0, 1, 2
    var special: SpecialCell
    var sleeperSpecies: Species?

    init(grime: Int? = nil, layers: Int = 0, special: SpecialCell = .none, sleeperSpecies: Species? = nil) {
        self.grime = grime
        self.layers = layers
        self.special = special
        self.sleeperSpecies = sleeperSpecies
    }

    var isClean: Bool { grime == nil }
    var isFrame: Bool { special == .frame }

    /// Parses a LevelDef special string: "none" / "sleeper:ant" / "crumb" / "frame" / "varnish".
    static func parseSpecial(_ s: String) -> (SpecialCell, Species?) {
        if s.hasPrefix("sleeper:") {
            let sp = Species(rawValue: String(s.dropFirst("sleeper:".count)))
            return (.sleeper, sp ?? .ant)
        }
        return (SpecialCell(rawValue: s) ?? .none, nil)
    }

    /// Inverse of `parseSpecial`.
    var specialString: String {
        if special == .sleeper { return "sleeper:" + (sleeperSpecies ?? .ant).rawValue }
        return special.rawValue
    }
}

/// Mechanics of levels 201+ (spec 02 section 4.1), per cell (flat index), static during play.
/// Mirrors `Mech` in tools/gen_levels.py. A board without any of them has `Board.mech == nil` and plays by the
/// rules of levels 1-200, unchanged.
struct Mechanics: Codable, Equatable {
    /// -1, or the flat index of the key that keeps this lock cell shut (key: same colour, same group).
    var lockKey: [Int]
    /// Resin: a ray stops right after eating it; the caterpillar does not spread from it.
    var resin: [Bool]
    /// -1, or 0...3 (up, right, down, left): a ray that enters the cell turns that way.
    var arrow: [Int]
    /// Mould cell: a move that eats part of a mould patch but not all of it hardens the rest (+1 layer).
    var mold: [Bool]
    /// -1, or the second colour of a two-tone cell (rays / caterpillar of either colour pass; cannot be tapped).
    var grime2: [Int]
    /// -1, or the flat index of the paired tunnel cell (a clean cell, never grime).
    var tunnel: [Int]

    init(count n: Int) {
        lockKey = [Int](repeating: -1, count: n)
        resin = [Bool](repeating: false, count: n)
        arrow = [Int](repeating: -1, count: n)
        mold = [Bool](repeating: false, count: n)
        grime2 = [Int](repeating: -1, count: n)
        tunnel = [Int](repeating: -1, count: n)
    }

    /// From the optional LevelDef keys; nil when the level has none of them. Out-of-range entries are skipped.
    init?(level lv: LevelDef) {
        let n = max(0, lv.width * lv.height)
        let any = !(lv.locks ?? []).isEmpty || !(lv.resin ?? []).isEmpty || !(lv.arrows ?? []).isEmpty
            || !(lv.mold ?? []).isEmpty || !(lv.bridges ?? []).isEmpty || !(lv.tunnels ?? []).isEmpty
        guard any, n > 0 else { return nil }
        self.init(count: n)
        let ok = { (i: Int) in i >= 0 && i < n }
        for row in lv.locks ?? [] where row.count >= 2 && ok(row[0]) {
            for j in row.dropFirst() where ok(j) { lockKey[j] = row[0] }
        }
        for i in lv.resin ?? [] where ok(i) { resin[i] = true }
        for a in lv.arrows ?? [] where a.count == 2 && ok(a[0]) && (0...3).contains(a[1]) { arrow[a[0]] = a[1] }
        for i in lv.mold ?? [] where ok(i) { mold[i] = true }
        for b in lv.bridges ?? [] where b.count == 2 && ok(b[0]) && b[1] >= 0 { grime2[b[0]] = b[1] }
        for t in lv.tunnels ?? [] where t.count == 2 && ok(t[0]) && ok(t[1]) && t[0] != t[1] {
            tunnel[t[0]] = t[1]
            tunnel[t[1]] = t[0]
        }
    }

    /// LevelDef keys (nil = key absent), the inverse of `init?(level:)`; same layout as the Python `Mech.to_json`.
    var levelKeys: (locks: [[Int]]?, resin: [Int]?, arrows: [[Int]]?, mold: [Int]?, bridges: [[Int]]?, tunnels: [[Int]]?) {
        let n = lockKey.count
        var byKey: [Int: [Int]] = [:]
        for i in 0..<n where lockKey[i] >= 0 { byKey[lockKey[i], default: []].append(i) }
        let locks = byKey.keys.sorted().map { [$0] + byKey[$0]! }
        let res = (0..<n).filter { resin[$0] }
        let arr = (0..<n).filter { arrow[$0] >= 0 }.map { [$0, arrow[$0]] }
        let mo = (0..<n).filter { mold[$0] }
        let br = (0..<n).filter { grime2[$0] >= 0 }.map { [$0, grime2[$0]] }
        let tu = (0..<n).filter { tunnel[$0] > $0 }.map { [$0, tunnel[$0]] }
        return (locks.isEmpty ? nil : locks, res.isEmpty ? nil : res, arr.isEmpty ? nil : arr,
                mo.isEmpty ? nil : mo, br.isEmpty ? nil : br, tu.isEmpty ? nil : tu)
    }
}

/// W x H grid, row-major (`index = r * width + c`).
/// Specials stay on a cell after its grime is gone; UI shows sleeper/crumb/varnish only while `grime != nil`.
struct Board: Codable, Equatable {
    let width: Int
    let height: Int
    var cells: [Cell]
    /// Levels 201+ only (locks, resin, arrows, mould, two-tone cells, tunnels); nil = rules of levels 1-200.
    var mech: Mechanics?

    init(width: Int, height: Int, cells: [Cell]? = nil, mech: Mechanics? = nil) {
        self.width = width
        self.height = height
        self.cells = cells ?? Array(repeating: Cell(), count: width * height)
        self.mech = mech.flatMap { $0.lockKey.count == width * height ? $0 : nil }
    }

    /// Builds the starting board of a level. Malformed arrays are padded/clipped safely.
    init(level: LevelDef) {
        let n = max(0, level.width * level.height)
        var cells: [Cell] = []
        cells.reserveCapacity(n)
        for i in 0..<n {
            let g = i < level.grime.count ? level.grime[i] : -1
            let l = i < level.layers.count ? level.layers[i] : 0
            let (sp, sl) = Cell.parseSpecial(i < level.special.count ? level.special[i] : "none")
            if g >= 0 && sp != .frame {
                cells.append(Cell(grime: g, layers: max(1, l), special: sp, sleeperSpecies: sl))
            } else {
                cells.append(Cell(grime: nil, layers: 0, special: sp, sleeperSpecies: sl))
            }
        }
        self.init(width: max(0, level.width), height: max(0, level.height), cells: cells, mech: Mechanics(level: level))
    }

    func inBounds(_ p: Pos) -> Bool { p.r >= 0 && p.c >= 0 && p.r < height && p.c < width }

    func index(_ p: Pos) -> Int { p.r * width + p.c }

    func pos(_ index: Int) -> Pos { Pos(index / width, index % width) }

    subscript(_ p: Pos) -> Cell {
        get { cells[index(p)] }
        set { cells[index(p)] = newValue }
    }

    /// Number of cells that still have grime.
    var grimeLeft: Int { cells.reduce(0) { $0 + ($1.grime == nil ? 0 : 1) } }

    /// Total remaining layers (a 2-layer cell counts 2).
    var layersLeft: Int { cells.reduce(0) { $0 + ($1.grime == nil ? 0 : $1.layers) } }

    var isClean: Bool { grimeLeft == 0 }

    /// All positions, row-major.
    var allPositions: [Pos] { (0..<(width * height)).map { pos($0) } }

    // MARK: mechanics (levels 201+); all false / nil without `mech`

    /// Lock cell whose key still has grime: nobody but the ladybug eats it, rays and the caterpillar stop before it.
    func isLocked(_ i: Int) -> Bool {
        guard let m = mech, i >= 0, i < m.lockKey.count else { return false }
        let k = m.lockKey[i]
        return k >= 0 && k < cells.count && cells[k].grime != nil
    }

    /// Key cell of at least one lock (drawn while it has grime).
    func isKey(_ i: Int) -> Bool { mech?.lockKey.contains(i) ?? false }

    /// Second colour of a two-tone cell (nil if none).
    func secondColor(_ i: Int) -> Int? {
        guard let m = mech, i >= 0, i < m.grime2.count, m.grime2[i] >= 0 else { return nil }
        return m.grime2[i]
    }

    /// Paired tunnel cell (nil if `i` is not a tunnel).
    func tunnelPartner(_ i: Int) -> Int? {
        guard let m = mech, i >= 0, i < m.tunnel.count, m.tunnel[i] >= 0 else { return nil }
        return m.tunnel[i]
    }
}
