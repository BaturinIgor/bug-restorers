//
//  LevelFlowV2.swift
//  GameCore
//
//  docs/09 3 (boss levels), 9.1 (level rewards), docs/10 (try-on, first hard level): launch options,
//  boss streak / mercy, the v2 win (museum stars, boss bonus, unlock gifts, x2 rule) and fail.
//

import Foundation

/// How a level is launched (level-start screen, showcase try-on, replay for stars).
struct LevelLaunchOptions: Equatable {
    /// Skin tried on (docs/10 4.8.3): the attempt is free.
    var tryOnSkinId: String? = nil
    /// Fail / quit does not take a life ("replay for 3 stars", try-on).
    var freeAttempt = false
    /// Boss mercy: +1 charge (offered after `boss_mercy_after_fails` fails in a row, once per boss).
    var bossMercy = false
    /// Pre-level "Net" armed (spent only when it triggers).
    var net = false
    /// Pre-level "Anthill" taken (spent at launch with `useBooster`).
    var anthill = false

    static let none = LevelLaunchOptions()

    /// No life is needed and none is lost.
    var isFree: Bool { freeAttempt || tryOnSkinId != nil }

    /// The Game/ side of the options.
    var preLevelBoosters: PreLevelBoosters {
        PreLevelBoosters(anthill: anthill, net: net, mercy: bossMercy, tryOnSkinId: tryOnSkinId)
    }
}

extension Economy {
    // MARK: Bosses

    /// RC `boss_levels` (30, 45, every 25th from 75, every 40th from 220).
    var bossLevels: BossLevelsConfig {
        rc.json(.bossLevels, as: BossLevelsConfig.self) ?? .standard
    }

    func isBossLevel(_ level: Int) -> Bool { level > 0 && bossLevels.contains(level) }

    func bossFailStreak(level: Int) -> Int { store.state.bossFails[level] ?? 0 }

    /// Round 14 balance pass (reports/balance_r14.md): bosses the human-like bot wins under 20% on the first try
    /// get the mercy charge early. RC `boss_mercy_levels` maps a boss level to the fails in a row after which the
    /// +1 charge is given on EVERY further attempt until the boss is beaten (default {"45":1,"325":1,"500":1}:
    /// the bot then passes on the 2nd-3rd attempt). Nil = the level follows the general rule below.
    /// Entries outside 1...20 are ignored (a typo in the console must not switch the mercy on from attempt 1).
    func bossMercyEarlyFails(level: Int) -> Int? {
        guard level > 0, let map = rc.json(.bossMercyLevels, as: [String: Int].self),
              let n = map[String(level)], (1...20).contains(n) else { return nil }
        return n
    }

    /// After `boss_mercy_after_fails` (4) fails in a row on a boss, once per boss; a boss of
    /// `boss_mercy_levels`: after its own number of fails, on every attempt until it is beaten.
    func bossMercyAvailable(level: Int) -> Bool {
        guard isBossLevel(level) else { return false }
        if let early = bossMercyEarlyFails(level: level) { return bossFailStreak(level: level) >= early }
        return bossFailStreak(level: level) >= max(1, rc.int(.bossMercyAfterFails))
            && !store.state.bossMercyUsed.contains(level)
    }

    func consumeBossMercy(level: Int) {
        guard bossMercyAvailable(level: level) else { return }
        store.update { s in
            if !s.bossMercyUsed.contains(level) { s.bossMercyUsed.append(level) }
            if s.attempt.level == level { s.attempt.bossMercy = true }
        }
    }

    /// docs/10: level 13 (`onboarding.first_hard_level`) is the first "hard restoration" (orange frame);
    /// other levels follow the level file (`difficulty >= 1`) — the caller passes it when known.
    func isHardLevel(_ level: Int, difficulty: Int? = nil) -> Bool {
        if level == rc.object(.onboarding).int("first_hard_level", 13) { return true }
        if let d = difficulty { return d >= 1 }
        return isBossLevel(level)
    }

    // MARK: Launch

    /// Launch with options. A free attempt (try-on, replay for stars) needs no life.
    func startLevel(_ level: Int, options: LevelLaunchOptions) -> Int? {
        var attempt: Int?
        if options.isFree {
            var n = 1
            store.update { s in
                s.levelAttempts[level, default: 0] += 1
                n = s.levelAttempts[level] ?? 1
                s.freeUndosUsed = 0
                s.gemContinuesThisAttempt = 0
            }
            attempt = n
        } else {
            attempt = startLevel(level)
        }
        guard let attempt else { return nil }
        let mercy = options.bossMercy && bossMercyAvailable(level: level)
        store.update { s in
            s.attempt = AttemptState(level: level, freeAttempt: options.isFree, tryOnSkinId: options.tryOnSkinId,
                                     bossMercy: false, net: options.net)
        }
        if mercy { consumeBossMercy(level: level) }
        if options.net && streakNetActive && boosterCount(.net) == 0 {
            logPreLevelBooster(.net, level: level, source: "streak")
        }
        if isBossLevel(level) {
            Analytics.log(.bossStart(level: level, attempt: attempt, boosters: preBoostersLabel(options),
                                     mercy: mercy))
        }
        return attempt
    }

    /// Options of the attempt in progress (v1 callers of completeLevel / failLevel).
    func currentLaunchOptions(level: Int) -> LevelLaunchOptions {
        let a = store.state.attempt
        guard a.level == level else { return .none }
        return LevelLaunchOptions(tryOnSkinId: a.tryOnSkinId, freeAttempt: a.freeAttempt, bossMercy: a.bossMercy,
                                  net: a.net, anthill: a.boostersPre.contains(BoosterID.anthill.rawValue))
    }

    private func preBoostersLabel(_ o: LevelLaunchOptions) -> String {
        var parts: [String] = []
        if o.net { parts.append("net") }
        if o.anthill { parts.append("anthill") }
        return parts.isEmpty ? "none" : parts.joined(separator: ",")
    }

    // MARK: Rewards

    /// Combo bonus coins of one move, capped by RC `combo_bonus_cap` (20).
    func comboBonusCoins(_ raw: Int) -> Int { max(0, min(raw, rc.int(.comboBonusCap))) }

    /// Win with launch options: v1 rewards + docs/09/10 additions.
    @discardableResult
    func completeLevel(level: Int, stars: Int, attempt: Int, durationSec: Int, hardness: Int,
                       options: LevelLaunchOptions) -> LevelWinResult {
        let isBoss = isBossLevel(level)
        let previousStars = store.state.levelStars[level] ?? 0
        let firstWin = previousStars == 0
        let bossFirst = isBoss && firstWin
        var result = completeLevelCore(level: level, stars: stars, attempt: attempt, durationSec: durationSec,
                                       hardness: hardness,
                                       coinsMultiplier: bossFirst ? max(1, rc.int(.bossCoinsMult)) : 1,
                                       extraTokens: bossFirst ? max(0, rc.int(.bossTokens)) : 0)
        result.isBoss = isBoss
        result.isTryOn = options.tryOnSkinId != nil
        // Museum stars: the improvement of the best stars (+ boss bonus on the first win).
        result.museumStarsGained = grantMuseumStars(level: level, stars: result.stars,
                                                    previousStars: previousStars, isBoss: bossFirst)
        if bossFirst {
            let b = blestkiSourceAmount("boss_first_win")
            if b > 0 { earnBlestki(b, source: "boss_first") }
            result.blestkiGained += b
        }
        if isBoss {
            store.update { s in s.bossFails[level] = 0 }
            Analytics.log(.bossWin(level: level, attempt: attempt, boosters: preBoostersLabel(options),
                                   mercy: options.bossMercy || store.state.attempt.bossMercy))
        }
        result.boosterGifts = grantBoosterUnlockGifts()
        // Paid gem piggy bank: every real win (not a try-on) adds gems until it is full (RC gem_piggy).
        if !result.isTryOn { result.piggyGemsAdded = addWinToGemPiggy(stars: result.stars) }
        // Nothing to double on a replay without a star gain (0 level coins).
        result.canDoubleForAd = !result.isReplayNoGain && doubleAvailable(stars: result.stars, isBoss: isBoss)
        return result
    }

    /// Fail / give up with launch options: a free attempt loses no life; bosses count fails in a row.
    func failLevel(level: Int, options: LevelLaunchOptions) {
        if isBossLevel(level) {
            store.update { s in s.bossFails[level, default: 0] += 1 }
            Analytics.log(.bossFail(level: level, attempt: store.state.levelAttempts[level] ?? 1,
                                    boosters: preBoostersLabel(options), mercy: options.bossMercy))
        }
        if options.isFree {
            store.update { s in
                s.firstTryStreak = 0
                s.failStreak += 1
            }
            CoreBus.send(.levelFailed(level: level))
        } else {
            failLevelCore(level: level)
        }
    }

    // MARK: v2 parts of a reward bundle

    /// Grants the v2 keys of a bundle (blestki, jokers, photos, frames, decor, chest, week seal).
    /// `grant(_:source:)` calls it after the v1 parts.
    func grantV2Parts(_ reward: RewardBundle, source: EarnSource) {
        if reward.blestki > 0 { earnBlestki(reward.blestki, source: source.rawValue) }
        for (k, n) in reward.jokers where n > 0 {
            if let kind = JokerKind(rawValue: k) { addJokers(kind, n) }
        }
        if reward.photos > 0 { store.update { $0.photos.credits += reward.photos } }
        if !reward.frames.isEmpty {
            store.update { s in
                for f in reward.frames where !s.showcase.ownedCosmetics.contains(f) { s.showcase.ownedCosmetics.append(f) }
            }
        }
        if let d = reward.decor {
            store.update { s in if !s.museum.decorGifts.contains(d) { s.museum.decorGifts.append(d) } }
        }
        if reward.weekSeal > 0 { addWeekSeals(reward.weekSeal) }
        // Greenhouse seeds / nectar (greenhouse_kit). boardRolls is applied by StoreService (needs the live event).
        let seeds = reward.seeds.filter { $0.value > 0 && GreenhouseCatalog.plant($0.key) != nil }
        if !seeds.isEmpty || reward.nectar > 0 {
            let nectar = max(0, reward.nectar)
            store.update { s in
                for (k, v) in seeds { s.greenhouse.seeds[k, default: 0] += v }
                s.greenhouse.nectar += nectar
            }
            if nectar > 0 {
                Analytics.log(.earnVirtualCurrency(currency: "nectar", value: nectar, source: source.rawValue))
            }
            let seedCount = seeds.values.reduce(0, +)
            if seedCount > 0 {
                Analytics.log(.earnVirtualCurrency(currency: "gh_seeds", value: seedCount, source: source.rawValue))
            }
        }
        if let chest = reward.chest {
            switch chest {
            case "ad_goal": grant(makeGoalChest(), source: source)
            case "ad_chest": grant(adChestContents, source: source)
            default: break
            }
        }
    }

    // MARK: Museum stars (Museum.grantStars delegates here)

    /// Museum stars of a win: the improvement of the level's best stars, +`boss_bonus_stars` on a boss's first win.
    /// Campaign levels only (daily / event / photo levels use id <= 0 or are not routed here).
    @discardableResult
    func grantMuseumStars(level: Int, stars: Int, previousStars: Int, isBoss: Bool) -> Int {
        guard level > 0 else { return 0 }
        var gained = max(0, min(3, stars) - max(0, previousStars))
        let bonus = isBoss && !store.state.museum.bossBonusLevels.contains(level) ? max(0, rc.int(.bossBonusStars)) : 0
        gained += bonus
        guard gained > 0 else { return 0 }
        store.update { s in
            if bonus > 0 { s.museum.bossBonusLevels.append(level) }
        }
        earn(.museumStars, gained, source: isBoss ? .boss : .level)
        return gained
    }

    // MARK: x2 for video (docs/09 4.1)

    /// RC `ads_double_rule` ("3stars_or_boss" / "any") and `ads_double_daily_cap` (2).
    func doubleAvailable(stars: Int, isBoss: Bool) -> Bool {
        let today = DayKey.key(for: Date())
        let used = store.state.daily.dayKey == today ? store.state.daily.doubleToday : 0
        guard used < max(0, rc.int(.adsDoubleDailyCap)) else { return false }
        switch rc.string(.adsDoubleRule) {
        case "any": return true
        default: return stars >= 3 || isBoss
        }
    }

    // "x2" videos are counted by AdsService when a `.doubleReward` video is earned.

    // MARK: Ad goal chest, patron piggy bank, week seals (DailySystems delegates here)

    /// The daily goal chest (RC `ad_goal_chest`: 60 coins + single pack, 50% a random booster).
    func makeGoalChest() -> RewardBundle {
        let cfg = rc.object(.adGoalChest)
        var r = RewardBundle.coins(cfg.int("coins", 60))
        let packs = cfg.intMap("packs")
        for (k, v) in packs where v > 0 { r.packs[k] = v }
        if cfg["packs"] == nil { r.packs[PackType.single.rawValue] = 1 }
        let chance = cfg.double("booster_chance", 0.5)
        let seed = UInt64(truncatingIfNeeded: store.state.daily.adsHistory.values.reduce(0, +) &+ store.state.levelsCompletedTotal)
        if StableRandom.unit(seed) < chance {
            r.boosters[randomFreeBooster(seed: seed &+ 1).rawValue] = 1
        }
        return r
    }

    /// Reward of the patron piggy bank (RC `ad_chest.reward`).
    var adChestContents: RewardBundle {
        rc.object(.adChest).decode("reward", as: RewardBundle.self) ?? (RewardBundle.gems(10) + .pack(.rare))
    }

    var adChestTarget: Int { max(1, rc.object(.adChest).int("seals", 20)) }

    /// Adds week seals (ladder step 12); `ad_week_seals_for_exclusive` (3) in one ISO week -> exclusive card.
    func addWeekSeals(_ n: Int) {
        let week = DayKey.weekKey(for: Date())
        var grantExclusive = false
        store.update { s in
            if s.weekSeals.weekKey != week { s.weekSeals = WeekSealsState(weekKey: week) }
            s.weekSeals.seals += n
            if s.weekSeals.seals >= max(1, self.rc.int(.adWeekSealsForExclusive)) && !s.weekSeals.exclusiveGranted {
                s.weekSeals.exclusiveGranted = true
                grantExclusive = true
            }
        }
        Analytics.log(.adWeekSeal(viewsToday: store.state.daily.adsWatchedToday))
        if grantExclusive { album.grantWeeklyExclusive(source: EarnSource.ad.rawValue) }
    }
}
