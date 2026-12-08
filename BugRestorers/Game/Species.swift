import Foundation

/// Bug species. Case order == `Species.allCases` order == `speciesIndex` used in `LevelDef.solution`
/// (0 ant, 1 longhorn, 2 bee, 3 caterpillar, 4 scarab, 5 ladybug). Do not reorder.
enum Species: String, Codable, CaseIterable, Identifiable {
    case ant, longhorn, bee, caterpillar, scarab, ladybug

    var id: String { rawValue }

    /// Index in `allCases` (used in `LevelDef.solution`).
    var index: Int { Species.allCases.firstIndex(of: self)! }

    /// Species for a solution index; nil when out of range.
    init?(index: Int) {
        guard index >= 0, index < Species.allCases.count else { return nil }
        self = Species.allCases[index]
    }

    /// Species that appear in levels as charges (ladybug is a booster).
    static let playable: [Species] = [.ant, .longhorn, .bee, .caterpillar, .scarab]

    /// Ray directions (dr, dc) in animation order. Caterpillar uses BFS, ladybug eats one cell.
    var rays: [(dr: Int, dc: Int)] {
        switch self {
        case .ant: return [(0, -1), (0, 1)]                          // left, right
        case .longhorn: return [(-1, 0), (1, 0)]                     // up, down
        case .bee: return [(-1, 1), (-1, -1), (1, 1), (1, -1)]       // NE, NW, SE, SW
        case .scarab: return [(0, -1), (0, 1), (-1, 0), (1, 0)]      // left, right, up, down
        case .caterpillar, .ladybug: return []
        }
    }

    /// Ant and longhorn cannot eat varnish (spec section 4).
    var eatsVarnish: Bool {
        switch self {
        case .ant, .longhorn: return false
        case .bee, .caterpillar, .scarab, .ladybug: return true
        }
    }

    /// Campaign level where the species is introduced (ladybug: booster from level 6).
    var unlockLevel: Int {
        switch self {
        case .ant: return 1
        case .longhorn: return 11
        case .bee: return 21
        case .caterpillar: return 31
        case .scarab: return 121
        case .ladybug: return 6
        }
    }

    /// Key prefix for Localizable.xcstrings: "species.<raw>.name", "species.<raw>.rule".
    var nameKey: String { "species.\(rawValue).name" }
    var ruleKey: String { "species.\(rawValue).rule" }
}
