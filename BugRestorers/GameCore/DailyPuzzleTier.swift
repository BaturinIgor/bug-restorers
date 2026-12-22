//
//  DailyPuzzleTier.swift
//  GameCore
//
//  Round 14: the puzzle of the day opens on level 25 (RC `ui_reveal_levels.daily_puzzle`, was 60). The classic
//  puzzle is generated like levels 61-80 (8x8, four species, doubles, a sleeper), and a player on level 25 has
//  met neither the caterpillar nor the doubles. So the puzzle has junior tiers: the same date seed with the
//  parameters of a level the player has already passed. From level 62 on everybody gets the classic puzzle
//  ("the same for everyone"), and only that one goes to the Game Center leaderboard.
//

import Foundation

enum DailyPuzzleTier: Int, CaseIterable {
    /// 7x7, ant + longhorn + bee (campaign levels 21-30).
    case threeBugs = 28
    /// 8x8, four species, no doubles (levels 31-40).
    case fourBugs = 38
    /// 8x8, four species, doubles (levels 41-60). 52, not 50: every fifth level is a hard one with fewer spare moves.
    case doubles = 52
    /// The classic puzzle (levels 61-80): the same for everyone, ranked.
    case classic = 62

    /// Campaign level whose generator parameters the tier uses.
    var paramsLevel: Int { rawValue }

    /// Only the classic puzzle is the same for all players: its result goes to the leaderboard.
    var isRanked: Bool { self == .classic }

    /// Tier of a player whose next campaign level is `maxLevel`: a mechanic counts once its intro level
    /// (31 caterpillar, 41 doubles, 61 sleeper) is passed.
    static func tier(maxLevel: Int) -> DailyPuzzleTier {
        switch maxLevel {
        case ..<32: return .threeBugs
        case ..<42: return .fourBugs
        case ..<62: return .doubles
        default: return .classic
        }
    }

    /// Generator parameters: the tier's level without the intro, the guest and the saw-tooth difficulty.
    var params: GenParams {
        var p = Generator.legacyParams(forLevel: paramsLevel)
        p.difficulty = 0
        p.introduce = nil
        p.guest = nil
        return p
    }

    /// The puzzle of `date` for this tier (id 0, painting chosen by the caller). The classic tier is exactly
    /// `Generator.dailyLevel(date:paintingId:)`.
    func level(date: Date, paintingId: String) -> LevelDef? {
        if self == .classic { return Generator.dailyLevel(date: date, paintingId: paintingId) }
        var seed = Generator.dailySeed(for: date) &+ UInt64(paramsLevel) &* 104_729
        for _ in 0..<5 {
            if let lv = Generator.makeLevel(id: 0, paintingId: paintingId, fragment: 0, params: params, seed: seed) {
                return lv
            }
            seed = seed &+ 1_000_003
        }
        return nil
    }
}
