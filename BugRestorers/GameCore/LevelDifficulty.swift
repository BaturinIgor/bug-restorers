//
//  LevelDifficulty.swift
//  GameCore
//
//  One source of a campaign level's difficulty label (round-12 review: home said "Play 40 · Normal" from
//  Economy.isBossLevel / isHardLevel while the level-start popup said "Very hard: reward x2" from
//  LevelDef.difficulty). Both screens, the hardness colour and anything that labels a level read it from here.
//  The tier is the level file's `difficulty` (0 / 1 / 2); tier 2 is also what pays x2 coins
//  (Economy.levelRewardCoins, hardness = LevelDef.difficulty). Boss levels keep their own red treatment
//  (LevelDef.isBoss / Economy.isBossLevel) on top of the tier.
//

import Foundation

enum LevelDifficulty: Int, CaseIterable {
    case normal = 0
    case hard = 1
    case veryHard = 2

    /// The tier of a loaded level (its `difficulty`, clamped to 0...2).
    static func of(_ def: LevelDef) -> LevelDifficulty {
        LevelDifficulty(rawValue: min(2, max(0, def.difficulty))) ?? .normal
    }

    /// The tier of campaign level `id`, read from the same level file the game plays.
    static func of(level id: Int) -> LevelDifficulty {
        of(LevelStore.shared.level(max(1, id)))
    }

    /// Very hard levels pay x2 coins.
    var paysDouble: Bool { self == .veryHard }

    /// Short label key ("Normal" / "Hard" / "Very hard").
    var shortKey: String {
        switch self {
        case .normal: return "level.difficulty.normal"
        case .hard: return "level.difficulty.hard"
        case .veryHard: return "level.difficulty.very_hard"
        }
    }

    /// Long label key ("Hard level" / "Very hard: reward x2"); nil on normal levels.
    var longKey: String? {
        switch self {
        case .normal: return nil
        case .hard: return "level.hard_long"
        case .veryHard: return "level.very_hard_long"
        }
    }
}
