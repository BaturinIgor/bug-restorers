//
//  Boosters.swift
//  GameCore
//
//  docs/09 2.1 + docs/10 change 7: eight boosters, unlock levels, coin / gem prices, stock cap with
//  overflow to coins, unlock gifts, free random drops (never Rainbow) and the streak Net.
//  Booster *rules* (what they do on the board) live in Game/ (GameSession, BoostersV2.swift).
//

import Foundation

/// What `addBoosters` did: `added` went to the stock, `overflow` was over the cap and became coins.
struct BoosterAddResult: Equatable {
    var booster: BoosterID
    var added: Int
    var overflow: Int
    var overflowCoins: Int
}

extension Economy {
    // MARK: Unlocks

    /// RC `booster_unlock_levels` (undo / magnifier 13, net 35, anthill 45, xray 70, vacuum 90, rainbow 130).
    func boosterUnlockLevel(_ b: BoosterID) -> Int {
        let map = rc.json(.boosterUnlockLevels, as: [String: Int].self) ?? [:]
        if let v = map[b.rawValue] { return max(1, v) }
        switch b {
        case .ladybug: return 6
        case .undo, .magnifier: return 13
        case .net: return 35
        case .anthill: return 45
        case .xray: return 70
        case .vacuum: return 90
        case .rainbow: return 130
        }
    }

    /// The booster can be used / bought (the player reached its unlock level).
    func isBoosterUnlocked(_ b: BoosterID) -> Bool { store.state.maxLevel >= boosterUnlockLevel(b) }

    var unlockedBoosters: [BoosterID] { BoosterID.allCases.filter { isBoosterUnlocked($0) } }

    /// Vacuum and Rainbow are sold only for gems (docs/09 2.1).
    func canBuyWithCoins(_ b: BoosterID) -> Bool { boosterPrice(b) > 0 }

    // MARK: Stock

    /// Stock cap per booster (RC `booster_inventory_cap`, 9).
    var boosterInventoryCap: Int { max(1, rc.int(.boosterInventoryCap)) }

    /// Adds boosters to the stock up to the cap; the surplus becomes `booster_overflow_coins` each.
    @discardableResult
    func addBoosters(_ b: BoosterID, _ n: Int, source: EarnSource) -> BoosterAddResult {
        guard n > 0 else { return BoosterAddResult(booster: b, added: 0, overflow: 0, overflowCoins: 0) }
        let room = max(0, boosterInventoryCap - boosterCount(b))
        let added = min(room, n)
        let overflow = n - added
        let perItem = max(0, rc.int(.boosterOverflowCoins))
        if added > 0 { earn(.booster(b), added, source: source) }
        let result = BoosterAddResult(booster: b, added: added, overflow: overflow, overflowCoins: overflow * perItem)
        if overflow > 0 {
            if result.overflowCoins > 0 { earn(.coins, result.overflowCoins, source: .refund) }
            lastBoosterOverflow = result
        }
        return result
    }

    /// Buys boosters into the stock for coins (shop / level start). False if not sold for coins or coins are short.
    @discardableResult
    func buyBoosterWithCoins(_ b: BoosterID, count: Int = 1) -> Bool {
        let n = max(1, count)
        let price = boosterPrice(b)
        guard price > 0, isBoosterUnlocked(b) else { return false }
        guard boosterCount(b) + n <= boosterInventoryCap else { return false }
        guard spend(.coins, price * n, item: "booster_\(b.rawValue)") else { return false }
        addBoosters(b, n, source: .exchange)
        return true
    }

    // MARK: Free drops

    /// Boosters a free drop can give at `maxLevel`: unlocked ones, never Rainbow (docs/09 2.1).
    /// Before any booster is unlocked the pool is the ladybug.
    func freeBoosterPool(maxLevel: Int) -> [BoosterID] {
        let pool = BoosterID.allCases.filter { $0 != .rainbow && maxLevel >= boosterUnlockLevel($0) }
        return pool.isEmpty ? [.ladybug] : pool
    }

    /// A random unlocked booster for a free drop ("random" in rewards, chests, packs).
    func randomFreeBooster(seed: UInt64) -> BoosterID {
        let pool = freeBoosterPool(maxLevel: store.state.maxLevel)
        return pool[StableRandom.index(seed, count: pool.count)]
    }

    // MARK: Unlock gifts

    /// New boosters (not the three legacy ones) unlocked whose gift was not granted yet.
    var pendingBoosterGifts: [BoosterID] {
        BoosterID.allCases.filter {
            !BoosterID.legacy.contains($0) && isBoosterUnlocked($0) && !store.state.boosterGiftsGiven.contains($0.rawValue)
        }
    }

    /// Grants `booster_unlock_gift` (2) of every newly unlocked booster. The Anthill unlocks on 45, so its gift
    /// arrives with the win of level 44 (docs/09 2.1). Called by `completeLevel`.
    @discardableResult
    func grantBoosterUnlockGifts() -> [BoosterID] {
        let gifts = pendingBoosterGifts
        guard !gifts.isEmpty else { return [] }
        let n = max(0, rc.int(.boosterUnlockGift))
        store.update { s in s.boosterGiftsGiven.append(contentsOf: gifts.map(\.rawValue)) }
        for b in gifts where n > 0 {
            addBoosters(b, n, source: .gift)
            Analytics.log(.boosterPre(booster: b.rawValue, level: store.state.maxLevel, source: "gift"))
        }
        return gifts
    }

    // MARK: Pre-level boosters

    /// Max pre-level boosters per launch (RC `level_start_max_boosters`).
    var levelStartMaxBoosters: Int { max(0, rc.int(.levelStartMaxBoosters)) }

    /// The Net is spent only when it actually saved a star (`GameSession.netTriggered`). The streak Net is free.
    func consumeNet(level: Int) {
        if store.state.attempt.level == level, store.state.attempt.boostersPre.contains("streak_net") { return }
        guard boosterCount(.net) > 0 else { return }
        spend(.booster(.net), 1, item: "booster_net")
        Analytics.log(.boosterUsed(level: level, booster: BoosterID.net.rawValue, moveIndex: 0, source: "owned"))
        CoreBus.send(.boosterUsed(.net))
    }

    /// Logs `booster_pre` (source: inv / coins / gems / gift / streak) and remembers it for boss analytics.
    func logPreLevelBooster(_ b: BoosterID, level: Int, source: String) {
        store.update { s in
            if s.attempt.level == level { s.attempt.boostersPre.append(source == "streak" ? "streak_" + b.rawValue : b.rawValue) }
        }
        Analytics.log(.boosterPre(booster: b.rawValue, level: level, source: source))
    }

    /// 3 first-try wins in a row: a free Net on the next launch (replaces v1's free ladybug).
    var streakNetActive: Bool { store.state.firstTryStreak >= 3 }

    /// Win-streak tiers (first-try wins in a row). Each tier adds a free gift on the next campaign launch:
    /// 1 (3+ wins) Net, 2 (6+) + Anthill, 3 (10+) + 1 Ladybug charge. A fail or a give-up burns the streak,
    /// a rescue keeps it (same attempt) -> the rescue screen warns "your streak will burn".
    static let streakTierThresholds = [3, 6, 10]

    var streakTier: Int { Self.streakTier(for: store.state.firstTryStreak) }

    static func streakTier(for streak: Int) -> Int { streakTierThresholds.filter { streak >= $0 }.count }

    /// Anthill / Ladybug are gift MOMENTS, not a permanent buff (economy sim, docs/09 §12): the Anthill comes on
    /// the launch at streak 6 and then every 12th win (6, 18, 30...), the Ladybug at 10 and every 10th (10, 20, 30...).
    /// The Net stays on from 3 wins. Without this the bot needed help only 1 in 1.8 wins after level 60 (imba).
    /// Round 5: halved from every 6th / 5th: streak gifts covered all booster demand, coin booster buys were dead.
    static let streakAnthillEvery = 12
    static let streakLadybugEvery = 10

    static func streakGiftsAnthill(for streak: Int) -> Bool {
        streak >= streakTierThresholds[1] && (streak - streakTierThresholds[1]) % streakAnthillEvery == 0
    }

    static func streakGiftsLadybug(for streak: Int) -> Bool {
        streak >= streakTierThresholds[2] && (streak - streakTierThresholds[2]) % streakLadybugEvery == 0
    }

    /// The nearest streak value >= `streak` at which the Anthill / Ladybug gift comes (panel label).
    static func nextAnthillStreak(from streak: Int) -> Int { nextMoment(streak, start: streakTierThresholds[1], every: streakAnthillEvery) }
    static func nextLadybugStreak(from streak: Int) -> Int { nextMoment(streak, start: streakTierThresholds[2], every: streakLadybugEvery) }

    private static func nextMoment(_ streak: Int, start: Int, every: Int) -> Int {
        guard streak > start, every > 0 else { return start }
        let k = (streak - start + every - 1) / every
        return start + k * every
    }

    /// Wins still needed for the next tier (nil at the top tier).
    var winsToNextStreakTier: Int? {
        let s = store.state.firstTryStreak
        return Self.streakTierThresholds.first { $0 > s }.map { $0 - s }
    }
}
