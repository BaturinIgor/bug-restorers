//
//  V2Tests.swift
//  BugRestorersTests
//
//  docs/09 (monetization & economy 2.0) and docs/10 (first 30 minutes): boosters, rescue ladder, bosses,
//  museum, feature reveal, popup queue, onboarding pre-level scenes, photo pixelizer / challenge codec,
//  name filter, Remote Config consistency and the bundled levels (every stored solution replays).
//  In-memory SaveStore everywhere.
//

import XCTest
@testable import BugRestorers

@MainActor
final class V2Tests: XCTestCase {
    var store: SaveStore!
    var rc: RemoteConfigService!
    var economy: Economy!

    override func setUp() async throws {
        try await super.setUp()
        store = SaveStore(fileURL: nil, cloudSync: false)
        rc = RemoteConfigService(useFirebase: false)
        Analytics.isEnabled = false
        let s = store!
        Analytics.stateProvider = { s.state }
        economy = Economy(store: store, rc: rc)
        AppSession.shared.startedAt = Date().addingTimeInterval(-3_600)
    }

    // MARK: Boosters

    func testBoosterUnlockLevelsAndCoinsSales() {
        XCTAssertEqual(economy.boosterUnlockLevel(.ladybug), 6)
        XCTAssertEqual(economy.boosterUnlockLevel(.undo), 13)
        XCTAssertEqual(economy.boosterUnlockLevel(.rainbow), 130)
        store.update { $0.maxLevel = 40 }
        XCTAssertTrue(economy.isBoosterUnlocked(.net))
        XCTAssertFalse(economy.isBoosterUnlocked(.anthill))
        XCTAssertFalse(economy.canBuyWithCoins(.vacuum))
        XCTAssertFalse(economy.canBuyWithCoins(.rainbow))
        XCTAssertTrue(economy.canBuyWithCoins(.xray))
        XCTAssertFalse(economy.freeBoosterPool(maxLevel: 500).contains(.rainbow), "free drops never give Rainbow")
        XCTAssertEqual(economy.freeBoosterPool(maxLevel: 1), [.ladybug])
    }

    func testBoosterInventoryCapOverflowsIntoCoins() {
        store.update { $0.boosters[BoosterID.ladybug.rawValue] = 8 }
        let r = economy.addBoosters(.ladybug, 3, source: .chest)
        XCTAssertEqual(r.added, 1)
        XCTAssertEqual(r.overflow, 2)
        XCTAssertEqual(r.overflowCoins, 50, "2 x booster_overflow_coins 25")
        XCTAssertEqual(economy.boosterCount(.ladybug), 9)
        XCTAssertEqual(economy.coins, 50)
        XCTAssertEqual(economy.lastBoosterOverflow, r)
    }

    func testBoosterUnlockGiftsAreGrantedOnce() {
        store.update { $0.maxLevel = 36 }
        XCTAssertEqual(economy.pendingBoosterGifts, [.net])
        XCTAssertEqual(economy.grantBoosterUnlockGifts(), [.net])
        XCTAssertEqual(economy.boosterCount(.net), 2)
        XCTAssertTrue(economy.pendingBoosterGifts.isEmpty)
        XCTAssertEqual(economy.grantBoosterUnlockGifts(), [])
    }

    // MARK: Rescue ladder

    func testContinueLadderPackagesAndCaps() {
        rc.overrides["gems_continue_prices"] = "[29,59,99]"   // test the ladder logic, not the tuned RC prices
        _ = economy.startLevel(50)
        guard let first = economy.continueOffer(level: 50) else { return XCTFail("offer expected") }
        XCTAssertEqual(first.k, 1)
        XCTAssertEqual(first.package, RescuePackage(charges: 2, ladybugs: 0))
        XCTAssertEqual(first.coinsPrice, 900)
        XCTAssertEqual(first.gemsPrice, 29)
        XCTAssertTrue(first.adAllowed)
        economy.continueWithAd(level: 50)
        guard let second = economy.continueOffer(level: 50) else { return XCTFail("offer expected") }
        XCTAssertEqual(second.k, 2)
        XCTAssertEqual(second.package, RescuePackage(charges: 2, ladybugs: 1))
        XCTAssertNil(second.coinsPrice, "coins only for the 1st continue")
        XCTAssertFalse(second.adAllowed, "a video only for the 1st continue")
        XCTAssertEqual(second.gemsPrice, 59)
        XCTAssertFalse(economy.continueWithCoins(level: 50))
        XCTAssertEqual(economy.continuesThisAttempt, 1)
    }

    func testVideoContinueOnlyOnTheFirstAttemptOfALevel() {
        // Round 9 (RC ads_continue_first_attempt_only): the free video rescue is for the first try of a level;
        // a retry rescues with coins / gems or costs a life.
        _ = economy.startLevel(52)
        XCTAssertEqual(economy.continueOffer(level: 52)?.adAllowed, true)
        _ = economy.startLevel(52)
        XCTAssertEqual(economy.continueOffer(level: 52)?.adAllowed, false, "retry: no video continue")
        XCTAssertEqual(economy.continueOffer(level: 52)?.coinsPrice, 900, "coins still offered on a retry")
        rc.overrides[RCKey.adsContinueFirstAttemptOnly.rawValue] = "false"
        XCTAssertEqual(economy.continueOffer(level: 52)?.adAllowed, true)
        rc.overrides[RCKey.adsContinueFirstAttemptOnly.rawValue] = nil
    }

    func testFirstRescueIsAGiftOnce() {
        _ = economy.startLevel(14)
        XCTAssertTrue(economy.firstRescueFreeAvailable)
        XCTAssertTrue(economy.continueWithGift(level: 14))
        XCTAssertFalse(economy.firstRescueFreeAvailable)
        XCTAssertFalse(economy.continueWithGift(level: 14))
        XCTAssertEqual(economy.continuesThisAttempt, 1)
    }

    // MARK: Bosses

    func testBossLevelsTable() {
        let bosses = (1...500).filter { economy.isBossLevel($0) }
        XCTAssertEqual(bosses.count, 26)
        XCTAssertEqual(Array(bosses.prefix(4)), [30, 45, 75, 100])
        XCTAssertTrue(bosses.contains(220) && bosses.contains(260) && bosses.contains(460))
        XCTAssertEqual(bosses, (1...500).filter { Generator.isBossLevel($0) }, "RC and Game/ tables agree")
    }

    func testBossFirstWinPaysTripleAndBonuses() {
        guard let attempt = economy.startLevel(30) else { return XCTFail("needs lives") }
        let r = economy.completeLevel(level: 30, stars: 3, attempt: attempt, durationSec: 120, hardness: 0)
        XCTAssertTrue(r.isBoss)
        XCTAssertEqual(r.levelCoins, 150, "(20 + 10 x 3) x boss_coins_mult 3")
        XCTAssertEqual(economy.coins, 150 + 50, "+ level_chest of level 30")
        XCTAssertEqual(economy.eventTokens, 1 + 3)
        XCTAssertEqual(r.museumStarsGained, 3 + 1)
        XCTAssertEqual(r.blestkiGained, 5)
        XCTAssertEqual(economy.blestki, 5)
        XCTAssertTrue(r.canDoubleForAd, "x2 for video: 3 stars or a boss")

        let again = economy.completeLevel(level: 30, stars: 3, attempt: 2, durationSec: 100, hardness: 0)
        XCTAssertEqual(again.levelCoins, 0, "replay without a star gain pays nothing (x3 only on the first win)")
        XCTAssertTrue(again.isReplayNoGain)
        XCTAssertFalse(again.canDoubleForAd)
        XCTAssertEqual(again.museumStarsGained, 0)
        XCTAssertEqual(again.blestkiGained, 0)
    }

    func testBossMercyAfterFourFails() {
        // Boss 75 is not in RC `boss_mercy_levels`: the general rule (4 fails in a row, once per boss).
        XCTAssertNil(economy.bossMercyEarlyFails(level: 75))
        for _ in 0..<3 {
            _ = economy.startLevel(75, options: LevelLaunchOptions(freeAttempt: true))
            economy.failLevel(level: 75, options: LevelLaunchOptions(freeAttempt: true))
        }
        XCTAssertEqual(economy.bossFailStreak(level: 75), 3)
        XCTAssertFalse(economy.bossMercyAvailable(level: 75))
        economy.failLevel(level: 75, options: LevelLaunchOptions(freeAttempt: true))
        XCTAssertTrue(economy.bossMercyAvailable(level: 75))
        economy.consumeBossMercy(level: 75)
        XCTAssertFalse(economy.bossMercyAvailable(level: 75), "once per boss")
        XCTAssertFalse(economy.bossMercyAvailable(level: 74), "not a boss")
    }

    /// Round 14 balance pass: bosses 45, 325 and 500 (RC `boss_mercy_levels`) get the mercy charge after the first
    /// fail, on every attempt until the boss is beaten.
    func testEarlyBossMercyAfterFirstFailEveryAttempt() {
        for boss in [45, 325, 500] {
            XCTAssertEqual(economy.bossMercyEarlyFails(level: boss), 1, "default of boss \(boss)")
            XCTAssertFalse(economy.bossMercyAvailable(level: boss), "never on the first attempt")
            let free = LevelLaunchOptions(freeAttempt: true)
            _ = economy.startLevel(boss, options: free)
            economy.failLevel(level: boss, options: free)
            XCTAssertTrue(economy.bossMercyAvailable(level: boss), "after one fail")
            // The 2nd attempt takes the mercy; it stays for the 3rd one.
            var withMercy = LevelLaunchOptions(freeAttempt: true)
            withMercy.bossMercy = true
            let attempt = economy.startLevel(boss, options: withMercy) ?? 2
            XCTAssertTrue(store.state.attempt.bossMercy)
            economy.consumeBossMercy(level: boss)   // GameLauncher calls it again: no duplicate entry
            XCTAssertEqual(store.state.bossMercyUsed.filter { $0 == boss }.count, 1)
            economy.failLevel(level: boss, options: withMercy)
            XCTAssertTrue(economy.bossMercyAvailable(level: boss), "still there on the 3rd attempt")
            // The win resets the fail streak: a replay starts without mercy.
            _ = economy.startLevel(boss, options: withMercy)
            economy.completeLevel(level: boss, stars: 1, attempt: attempt + 1, durationSec: 60, hardness: 2,
                                  options: withMercy)
            XCTAssertEqual(economy.bossFailStreak(level: boss), 0)
            XCTAssertFalse(economy.bossMercyAvailable(level: boss), "no mercy after the win")
        }
    }

    func testEarlyBossMercyFollowsRemoteConfig() {
        // Another boss switched on from the console, with its own number of fails.
        rc.overrides[RCKey.bossMercyLevels.rawValue] = #"{"75":2,"44":1,"100":0,"125":99}"#
        XCTAssertNil(economy.bossMercyEarlyFails(level: 45), "the list replaces the default")
        XCTAssertEqual(economy.bossMercyEarlyFails(level: 75), 2)
        XCTAssertNil(economy.bossMercyEarlyFails(level: 100), "0 fails is out of range: ignored")
        XCTAssertNil(economy.bossMercyEarlyFails(level: 125), "99 is out of range: ignored")
        let free = LevelLaunchOptions(freeAttempt: true)
        economy.failLevel(level: 75, options: free)
        XCTAssertFalse(economy.bossMercyAvailable(level: 75))
        economy.failLevel(level: 75, options: free)
        XCTAssertTrue(economy.bossMercyAvailable(level: 75))
        economy.failLevel(level: 44, options: free)
        XCTAssertFalse(economy.bossMercyAvailable(level: 44), "level 44 is not a boss")
        // Boss 45 is back on the general rule: 4 fails, once.
        for _ in 0..<3 { economy.failLevel(level: 45, options: free) }
        XCTAssertFalse(economy.bossMercyAvailable(level: 45))
        economy.failLevel(level: 45, options: free)
        XCTAssertTrue(economy.bossMercyAvailable(level: 45))
        economy.consumeBossMercy(level: 45)
        XCTAssertFalse(economy.bossMercyAvailable(level: 45), "once per boss")
        // An empty or broken list switches the early mercy off / falls back to the bundled default.
        rc.overrides[RCKey.bossMercyLevels.rawValue] = "{}"
        XCTAssertNil(economy.bossMercyEarlyFails(level: 325))
        rc.overrides[RCKey.bossMercyLevels.rawValue] = "not json"
        XCTAssertEqual(economy.bossMercyEarlyFails(level: 325), 1)
    }

    func testFreeAttemptLosesNoLife() {
        let before = economy.lives
        _ = economy.startLevel(20, options: LevelLaunchOptions(freeAttempt: true))
        economy.failLevel(level: 20, options: LevelLaunchOptions(freeAttempt: true))
        XCTAssertEqual(economy.lives, before)
    }

    // MARK: Blestki

    func testBlestkiAreCollectionStars() {
        economy.earnBlestki(12, source: "test")
        XCTAssertEqual(economy.blestki, 12)
        XCTAssertEqual(economy.collectionStars, 12)
        XCTAssertFalse(economy.spendBlestki(13, item: "x"))
        XCTAssertTrue(economy.spendBlestki(10, item: "x"))
        XCTAssertEqual(economy.blestki, 2)
        XCTAssertEqual(economy.blestkiSourceAmount("boss_first_win"), 5)
        XCTAssertEqual(economy.blestkiSourceAmount("gold_frame"), 2)
    }

    // MARK: Museum

    func testMuseumIntroAndFirstTask() {
        let museum = Museum(store: store, rc: rc, economy: economy)
        store.update { $0.maxLevel = 3 }
        XCTAssertFalse(museum.isUnlocked)
        store.update { $0.maxLevel = 4 }
        XCTAssertTrue(museum.isUnlocked)
        XCTAssertEqual(museum.roomDefs.first?.id, "lobby")
        XCTAssertEqual(museum.roomDefs.first?.taskCosts, [5, 6, 8, 9, 10, 12])
        XCTAssertEqual(museum.currentTask?.isIntro, true)
        museum.performIntro()
        XCTAssertFalse(museum.introTaskPending)

        guard let task = museum.currentTask else { return XCTFail("first lobby task expected") }
        XCTAssertEqual(task.index, 0)
        XCTAssertEqual(task.stars, 5)
        XCTAssertFalse(museum.canPerform(task), "no stars yet")
        economy.earn(.museumStars, 5, source: .level)
        XCTAssertTrue(museum.perform(task, variant: .free2))
        XCTAssertEqual(museum.stars, 0)
        XCTAssertEqual(museum.state("lobby").tasksDone, 1)
        XCTAssertEqual(museum.chosenVariant(task), .free2)
        XCTAssertEqual(Set(museum.ownedVariants(task)), [.free1, .free2])
        XCTAssertTrue(museum.choose(.free1, for: task))

        XCTAssertEqual(museum.luxuryPrice(), 600 + 6 * 4)
        XCTAssertFalse(museum.buyVariant(.luxury, for: task), "no coins")
        economy.earn(.coins, museum.luxuryPrice(), source: .other)
        XCTAssertTrue(museum.buyVariant(.luxury, for: task))
        XCTAssertEqual(museum.chosenVariant(task), .luxury)
        XCTAssertEqual(economy.coins, 0)
    }

    func testFrameTiers() {
        XCTAssertEqual(Museum.frameTier(stars: 3), .none)
        XCTAssertEqual(Museum.frameTier(stars: 4), .wood)
        XCTAssertEqual(Museum.frameTier(stars: 8), .silver)
        XCTAssertEqual(Museum.frameTier(stars: 10), .silver)
        XCTAssertEqual(Museum.frameTier(stars: 11), .gold)
        XCTAssertEqual(Museum.frameTier(stars: 12), .gold)
    }

    func testMuseumStarsFromWins() {
        XCTAssertEqual(economy.grantMuseumStars(level: 5, stars: 2, previousStars: 0, isBoss: false), 2)
        XCTAssertEqual(economy.grantMuseumStars(level: 5, stars: 3, previousStars: 2, isBoss: false), 1, "only the improvement")
        XCTAssertEqual(economy.grantMuseumStars(level: 5, stars: 3, previousStars: 3, isBoss: false), 0)
        XCTAssertEqual(store.state.museum.stars, 3)
    }

    // MARK: Feature reveal

    func testFeatureRevealLevels() {
        let gate = FeatureGate(store: store, rc: rc)
        store.update { $0.maxLevel = 3 }
        XCTAssertTrue(gate.isRevealed(.topBar))
        XCTAssertFalse(gate.isRevealed(.museum))
        XCTAssertEqual(gate.revealLevel(.photo), 22)
        XCTAssertEqual(gate.revealLevel(.gems), 25)
        store.update { $0.maxLevel = 25 }
        XCTAssertTrue(gate.isRevealed(.gems))
        XCTAssertFalse(gate.isRevealed(.pass))
        XCTAssertTrue(gate.revealed(atLevel: 4).contains(.museum))
        XCTAssertEqual(Feature.goldenHallTeaser.rcKey, "golden_hall_teaser")
    }

    // MARK: Popups

    func testPopupQueueOneAtSessionStartAndAfterWin() {
        let q = PopupQueue()
        let offer = PopupRequest(id: "offer_starter", kind: .offer)
        let daily = PopupRequest(id: "daily", kind: .dailyReward)
        XCTAssertEqual(q.sessionStartPopup(candidates: [offer, daily]), daily, "docs/09 7.4 priority")
        XCTAssertNil(q.sessionStartPopup(candidates: [offer]), "popup_session_start_max 1")

        q.enqueue(PopupRequest(id: "feat_museum", kind: .featureUnlock))
        q.enqueue(PopupRequest(id: "pack_1", kind: .pack))
        q.enqueue(PopupRequest(id: "pack_1", kind: .pack))
        XCTAssertEqual(q.pending.count, 2, "dedup by id")
        q.rescueVisible = true
        XCTAssertNil(q.nextAfterWin(), "nothing over the rescue screen")
        q.rescueVisible = false
        XCTAssertEqual(q.nextAfterWin()?.id, "pack_1")
        q.lastResultWasFail = true
        XCTAssertNil(q.nextAfterWin(), "nothing after a fail")
        q.lastResultWasFail = false
        XCTAssertEqual(q.nextAfterWin()?.id, "feat_museum")
        XCTAssertNil(q.nextAfterWin())
    }

    // MARK: Onboarding

    func testFirstHardLevelSceneGrantsItsGiftOnce() {
        let director = OnboardingDirector(store: store, rc: rc, economy: economy)
        guard case .firstHard(let gift)? = director.preLevelScene(level: 13) else {
            return XCTFail("level 13: first hard restoration scene")
        }
        XCTAssertEqual(gift.boosters[BoosterID.magnifier.rawValue], 2)
        let before = economy.boosterCount(.undo)
        director.markPreLevelSceneShown(.firstHard(gift: gift))
        XCTAssertEqual(economy.boosterCount(.undo), before + 2)
        director.markPreLevelSceneShown(.firstHard(gift: gift))
        XCTAssertEqual(economy.boosterCount(.undo), before + 2, "granted once")
        if case .firstHard? = director.preLevelScene(level: 13) { XCTFail("shown once") }
        XCTAssertTrue(director.isQuickWin(level: 1))
        XCTAssertTrue(director.isQuickWin(level: 3))
        XCTAssertFalse(director.isQuickWin(level: 4))
    }

    // MARK: Photo

    func testPhotoPixelizerIsDeterministicAndSmall() {
        let w = 40, h = 30
        var rgba: [UInt8] = []
        for y in 0..<h {
            for x in 0..<w {
                rgba += [UInt8(x * 6), UInt8(y * 8), UInt8((x + y) * 3), 255]
            }
        }
        guard let a = PhotoPixelizer.pixelize(rgba: rgba, width: w, height: h, difficulty: .medium),
              let b = PhotoPixelizer.pixelize(rgba: rgba, width: w, height: h, difficulty: .medium)
        else { return XCTFail("pixelize failed") }
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.width, 27)
        XCTAssertEqual(a.height, 27)
        XCTAssertEqual(a.pixels.count, 27 * 27)
        XCTAssertLessThanOrEqual(a.palette.count, PhotoPixelizer.maxColors)
        XCTAssertTrue(a.pixels.allSatisfy { Int($0) < a.palette.count })
        XCTAssertNil(PhotoPixelizer.pixelize(rgba: [], width: 0, height: 0, difficulty: .easy))

        let levels = PhotoPixelizer.levels(for: a, paintingId: "photo_test")
        XCTAssertEqual(levels.count, 9)
        XCTAssertEqual(levels.map(\.fragment), Array(0..<9))
        XCTAssertTrue(levels.allSatisfy { $0.width == 9 && $0.height == 9 })
    }

    func testPhotoChallengeRoundTripAndLimits() {
        let palette: [RGB] = (0..<12).map { (i: Int) -> RGB in
            let r = Double(i * 20) / 255
            let g = Double(255 - i * 20) / 255
            let b = Double(i * 7) / 255
            return RGB(r: r, g: g, b: b)
        }
        let pixels = (0..<900).map { UInt8($0 % 12) }
        let c = PhotoChallenge(difficulty: .hard, palette: palette, pixels: pixels, senderName: "Мона Лиза",
                               senderMoves: [12, 14, 9, 30, 8, 11, 7, 10, 13])
        XCTAssertLessThanOrEqual(c.payload().count, PhotoChallenge.maxPayloadBytes)
        let s = c.encode()
        XCTAssertFalse(s.contains("=") || s.contains("+") || s.contains("/"), "base64url without padding")
        XCTAssertEqual(PhotoChallenge.decode(s), c)
        let url = c.url(base: "https://bugrestorers.app/r/")
        XCTAssertNotNil(url)
        XCTAssertEqual(url.flatMap(PhotoChallenge.from(url:)), c)

        XCTAssertNil(PhotoChallenge.decode("not base64 !!"))
        XCTAssertNil(PhotoChallenge.decode(String(s.dropLast(4))), "truncated payload")
        var bad = c.payload()
        bad[0] = 99
        XCTAssertNil(PhotoChallenge.decode(Data(bad).base64EncodedString()), "unknown version")
    }

    func testNameFilter() {
        XCTAssertTrue(NameFilter.isAllowed("Anna"))
        XCTAssertTrue(NameFilter.isAllowed("Жучок 7"))
        XCTAssertFalse(NameFilter.isAllowed(""))
        XCTAssertFalse(NameFilter.isAllowed("Anna!"))
        XCTAssertFalse(NameFilter.isAllowed("abcdefghijklmnopq"), "17 characters")
        XCTAssertFalse(NameFilter.isAllowed("Big Shit"))
        XCTAssertEqual(NameFilter.sanitize("  Anna!!  K "), "Anna K")
        XCTAssertEqual(NameFilter.sanitize("fuck"), "")
        XCTAssertTrue(NameFilter.presetNicks.allSatisfy(NameFilter.isAllowed))
    }

    // MARK: Remote Config

    func testEveryRCKeyHasAFallbackAndParses() {
        for key in RCKey.allCases where key != .eventsSchedule {
            XCTAssertNotNil(RCFallbacks.values[key.rawValue], "no fallback for \(key.rawValue)")
        }
        XCTAssertEqual(rc.int(.continueCostCoins), 900)
        XCTAssertEqual(rc.int(.rewardLevelCoinsBase), 20)
        XCTAssertEqual(rc.int(.rewardLevelCoinsPerStar), 10)
        XCTAssertEqual(rc.json(.gemsContinuePrices, as: [Int].self), [45, 89, 139])
        XCTAssertEqual(rc.json(.continuePackages, as: [[Int]].self), [[2, 0], [2, 1], [3, 2]])
        XCTAssertNotNil(rc.json(.dailyRewardCycle, as: [RewardBundle].self))
        XCTAssertEqual(rc.json(.dailyRewardCycle, as: [RewardBundle].self)?.count, 7)
        XCTAssertNotNil(rc.json(.bossLevels, as: BossLevelsConfig.self))
        XCTAssertEqual(rc.object(.levelChest).int("coins", 0), 50)
        XCTAssertEqual(rc.object(.blestkiSources).int("room_done", 0), 10)
    }

    // MARK: Save compatibility

    func testV1SaveDecodesWithV2Defaults() throws {
        let old = #"{"coins":321,"maxLevel":40,"collectionStars":77,"boosters":{"ladybug":2}}"#
        let s = try JSONDecoder().decode(PlayerState.self, from: Data(old.utf8))
        XCTAssertEqual(s.coins, 321)
        XCTAssertEqual(s.collectionStars, 77)
        XCTAssertEqual(s.museum.stars, 0)
        XCTAssertTrue(s.bossFails.isEmpty)
        XCTAssertEqual(s.attempt.continues, 0)
        let again = try JSONDecoder().decode(PlayerState.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(again, s)
    }

    // MARK: Star check parity (round 3)

    /// Golden values from tools/gen_levels.py `three_stars_reachable` (Python) on bundled level 12, the same moves
    /// as the web prototype's node test (/tmp/finish/web_test, fixture level 12, play 1): 3 stars stay reachable for 6
    /// moves, the 7th move (ant at 4,1) loses the star.
    func testStarCheckMatchesPython() {
        let lv = LevelStore.shared.levels[11]
        XCTAssertEqual(lv.id, 12)
        var board = Board(level: lv)
        var charges = lv.typedCharges
        let solver = Solver(board: Board(level: lv), species: lv.squad)
        let moves: [(Species, Int, Int, Bool)] = [
            (.ant, 0, 2, true), (.ant, 1, 0, true), (.longhorn, 1, 4, true), (.ant, 1, 5, true), (.ant, 2, 2, true),
            (.longhorn, 3, 0, true), (.ant, 4, 1, false), (.longhorn, 5, 2, false)]
        for (k, m) in moves.enumerated() {
            let cells = Rules.cellsToEat(board: board, species: m.0, at: Pos(m.1, m.2))
            XCTAssertFalse(cells.isEmpty, "move \(k + 1)")
            let out = Rules.apply(board: &board, cells: cells)
            charges[m.0, default: 0] -= 1
            for sp in out.freedSleepers { charges[sp, default: 0] += 1 }
            XCTAssertEqual(solver.threeStarsReachable(board: board, charges: charges, moves: k + 1, par: lv.par), m.3,
                           "move \(k + 1)")
        }
    }

    // MARK: Bundled levels

    func testBundledLevelsReplayAndBossFlags() {
        let levels = LevelStore.shared.levels
        XCTAssertEqual(levels.count, 1000)
        for lv in levels {
            XCTAssertEqual(lv.isBoss, Generator.isBossLevel(lv.id), "boss flag of level \(lv.id)")
            var board = Board(level: lv)
            var charges = lv.typedCharges
            var moves = 0
            var ok = true
            for m in lv.solutionMoves {
                guard (charges[m.species] ?? 0) > 0 else { ok = false; break }
                let cells = Rules.cellsToEat(board: board, species: m.species, at: m.pos)
                guard !cells.isEmpty else { ok = false; break }
                charges[m.species, default: 0] -= 1
                let out = Rules.apply(board: &board, cells: cells)
                for sp in out.freedSleepers { charges[sp, default: 0] += 1 }
                moves += 1
            }
            XCTAssertTrue(ok && board.isClean, "level \(lv.id): stored solution does not replay")
            XCTAssertEqual(moves, lv.par, "level \(lv.id)")
            let slack = lv.charges.values.reduce(0, +) - lv.par
            XCTAssertGreaterThanOrEqual(slack, 1, "level \(lv.id): slack (boss levels too: charges >= par + 1)")
        }
    }
}
