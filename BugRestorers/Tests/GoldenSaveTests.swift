//
//  GoldenSaveTests.swift
//  BugRestorersTests
//
//  Golden saves: player save files as the released versions wrote them (Tests/Fixtures/save_<version>.json).
//  The save model did not change between 1.0.0 (build 150), 1.0.1 and 1.1.0 (schema 2, every key of that
//  model is in the files), so the three files are three player profiles rather than three formats:
//    1.0.0  a new non-paying player on day 3 (level 14, first cards, first season pass tiers);
//    1.0.1  a mid-game payer (level 87: starter pack, no ads, monthly pass, events, race, greenhouse, photos);
//    1.1.0  a late-game weekly VIP (level 512: full album, golden hall, legendary outfits, board / merge events).
//  The current code must read each of them without resetting a single field, keep every stored value through
//  a save / load cycle, and report nothing as `save_field_fallback`.
//
//  RULES: the fixture files are frozen. Never regenerate or "fix" them to make a test pass: a failure here
//  means the new code would break the progress of living players (make the new field optional / defaulted,
//  or migrate). For a new release add a file written by that release and list it in `versions`.
//

import XCTest
@testable import BugRestorers

@MainActor
final class GoldenSaveTests: XCTestCase {
    private static let versions = ["1_0_0", "1_0_1", "1_1_0"]
    private var tempFiles: [URL] = []

    override func setUp() async throws {
        try await super.setUp()
        Analytics.isEnabled = false
    }

    override func tearDown() async throws {
        for url in tempFiles { try? FileManager.default.removeItem(at: url) }
        tempFiles = []
        try await super.tearDown()
    }

    // MARK: Helpers

    private func fixtureData(_ version: String) throws -> Data {
        let bundle = Bundle(for: GoldenSaveTests.self)
        let name = "save_\(version)"
        // The test bundle's copy; on a simulator the source folder is readable too (same machine).
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/\(name).json")
        let url = bundle.url(forResource: name, withExtension: "json")
            ?? bundle.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")
            ?? (FileManager.default.fileExists(atPath: source.path) ? source : nil)
        return try Data(contentsOf: XCTUnwrap(url, "\(name).json is not in the test bundle"))
    }

    private func load(_ version: String) throws -> PlayerState {
        try XCTUnwrap(SaveStore.decode(try fixtureData(version)), "save \(version) does not decode")
    }

    private func json(_ data: Data) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func date(_ seconds: Double) -> Date { Date(timeIntervalSince1970: seconds) }

    private static func isBool(_ n: NSNumber) -> Bool { CFGetTypeID(n) == CFBooleanGetTypeID() }

    /// Paths where a value of `old` is missing or different in `new` (numbers compared as numbers, 1 ms tolerance
    /// for the fractional ones: dates are stored as seconds). Keys only in `new` are fine: fields added later.
    private func lost(_ old: Any, _ new: Any?, _ path: String) -> [String] {
        guard let new else { return ["\(path): missing after re-encoding"] }
        if let o = old as? [String: Any] {
            guard let n = new as? [String: Any] else { return ["\(path): was an object"] }
            return o.keys.sorted().flatMap { lost(o[$0]!, n[$0], path.isEmpty ? $0 : "\(path).\($0)") }
        }
        if let o = old as? [Any] {
            guard let n = new as? [Any] else { return ["\(path): was an array"] }
            guard o.count == n.count else { return ["\(path): \(o.count) elements became \(n.count)"] }
            return o.indices.flatMap { lost(o[$0], n[$0], "\(path)[\($0)]") }
        }
        if let o = old as? String {
            return (new as? String) == o ? [] : ["\(path): \"\(o)\" became \(new)"]
        }
        if let o = old as? NSNumber {
            guard let n = new as? NSNumber, Self.isBool(o) == Self.isBool(n) else { return ["\(path): \(o) became \(new)"] }
            if Self.isBool(o) { return o.boolValue == n.boolValue ? [] : ["\(path): \(o.boolValue) became \(n.boolValue)"] }
            if !CFNumberIsFloatType(o as CFNumber) && !CFNumberIsFloatType(n as CFNumber) {
                return o.int64Value == n.int64Value ? [] : ["\(path): \(o) became \(n)"]
            }
            return abs(o.doubleValue - n.doubleValue) <= 0.001 ? [] : ["\(path): \(o) became \(n)"]
        }
        return old is NSNull && new is NSNull ? [] : ["\(path): unexpected value \(old)"]
    }

    /// All key paths of a JSON object ("museum.rooms.lobby.tasksDone"; array elements as "[]").
    private func keyPaths(_ value: Any, _ path: String = "") -> Set<String> {
        if let o = value as? [String: Any] {
            var out = Set<String>()
            for (k, v) in o {
                let p = path.isEmpty ? k : "\(path).\(k)"
                out.insert(p)
                out.formUnion(keyPaths(v, p))
            }
            return out
        }
        if let a = value as? [Any] {
            return a.reduce(into: Set<String>()) { $0.formUnion(keyPaths($1, path + "[]")) }
        }
        return []
    }

    // MARK: Every version: decode, nothing reset, nothing lost

    func testEveryGoldenSaveDecodesWithoutAnyFallback() throws {
        for version in Self.versions {
            let (state, fallbacks, schema) = SaveStore.decodeReporting(try fixtureData(version))
            XCTAssertNotNil(state, "save \(version) does not decode")
            XCTAssertEqual(fallbacks, [], "save \(version): these fields were reset to their defaults")
            XCTAssertEqual(schema, 2, "save \(version)")
            XCTAssertEqual(state?.schemaVersion, PlayerState.currentSchemaVersion, "save \(version)")
        }
    }

    func testReencodingKeepsEveryStoredValue() throws {
        for version in Self.versions {
            let data = try fixtureData(version)
            let state = try load(version)
            let encoded = try XCTUnwrap(SaveStore.encode(state))
            let problems = lost(try json(data), try json(encoded), "")
            XCTAssertEqual(problems, [], "save \(version): values lost or changed by decode + encode")
        }
    }

    func testSecondSaveLoadCycleChangesNothing() throws {
        for version in Self.versions {
            let first = try load(version)
            let again = try XCTUnwrap(SaveStore.decode(try XCTUnwrap(SaveStore.encode(first))))
            XCTAssertEqual(again, first, "save \(version): decode(encode(state)) differs from state")
            let third = try XCTUnwrap(SaveStore.decode(try XCTUnwrap(SaveStore.encode(again))))
            XCTAssertEqual(third, first, "save \(version)")
        }
    }

    /// The fixtures hold every key of the save model of their release. Keys the current encoder writes on top
    /// are fields added since then (they must decode from a default: the tests above prove it); the list is
    /// printed for whoever prepares the next golden file.
    func testFixturesCoverTheModelOfTheirRelease() throws {
        // Optional fields that are nil in a profile are absent from its file; the three profiles together cover them.
        var fixtureKeys = Set<String>()
        var currentKeys = Set<String>()
        for version in Self.versions {
            fixtureKeys.formUnion(keyPaths(try json(try fixtureData(version))))
            currentKeys.formUnion(keyPaths(try json(try XCTUnwrap(SaveStore.encode(try load(version))))))
        }
        let dictionaryNoise: (String) -> Bool = { path in
            // keys of id-keyed dictionaries differ per profile, not per model
            ["levelStars.", "levelAttempts.", "album.cards.", "paintingFragments.", "events.", "museum.rooms."].contains { path.hasPrefix($0) }
        }
        let newer = currentKeys.subtracting(fixtureKeys).filter { !dictionaryNoise($0) }.sorted()
        if !newer.isEmpty { print("GoldenSaveTests: fields newer than the 1.1.0 golden save (\(newer.count)): \(newer.joined(separator: ", "))") }
        XCTAssertGreaterThan(fixtureKeys.count, 300, "the golden saves should exercise the whole model")
        for key in ["maxLevel", "coins", "gems", "album.cards", "purchases.processedTransactionIds", "vip.productId", "vip.expiresAt",
                    "events", "monthlyPass.premiumClaimed", "goldenHall.tasks", "league.pending[].reward.board_rolls", "race.bots[].avatar.hue",
                    "tutorialRace.race.finalPlace", "photos.photos[].senderMoves", "greenhouse.plots[].readyAt"] {
            XCTAssertTrue(fixtureKeys.contains(key), "no golden save stores \(key)")
        }
    }

    // MARK: 1.0.0 — new non-paying player

    func testSave100KeepsABeginnersProgress() throws {
        let s = try load("1_0_0")
        XCTAssertEqual(s.playerId, "7C9E6679-7425-40DE-944B-E07FC1F90AE7")
        XCTAssertEqual(s.firstInstallDate.timeIntervalSince1970, 1_797_100_805.25, accuracy: 0.001)
        XCTAssertEqual(s.savedAt.timeIntervalSince1970, 1_797_282_942.5, accuracy: 0.001)
        XCTAssertEqual(s.sessionCount, 6)
        // level
        XCTAssertEqual(s.maxLevel, 14)
        XCTAssertEqual(s.levelStars.count, 13)
        XCTAssertEqual(s.levelStars.values.reduce(0, +), 37)
        XCTAssertEqual(s.levelStars[11], 2)
        XCTAssertEqual(s.levelAttempts, [11: 3, 13: 2, 14: 1])
        XCTAssertEqual(s.levelsCompletedTotal, 13)
        XCTAssertEqual(s.completedPaintings, ["mona_lisa", "starry_night", "sunflowers"])
        XCTAssertEqual(s.paintingFragments["girl_pearl_earring"], [0])
        XCTAssertEqual(s.pendingAttemptLevel, 14)
        XCTAssertTrue(s.tutorialDone)
        // currencies
        XCTAssertEqual(s.coins, 840)
        XCTAssertEqual(s.gems, 20)
        XCTAssertEqual(s.lives, 3)
        XCTAssertEqual(s.collectionStars, 4)
        XCTAssertEqual(s.eventTokens, 35)
        XCTAssertEqual(s.boosters, ["ladybug": 2, "magnifier": 1, "undo": 3])
        XCTAssertEqual(s.pendingPacks, ["common": 1])
        XCTAssertNil(s.unlimitedLivesUntil)
        // cards
        XCTAssertEqual(s.album.seasonId, "spring")
        XCTAssertEqual(s.album.cards, ["sp_garden_1": 1, "sp_garden_2": 2, "sp_garden_4": 1, "sp_meadow_1": 1, "sp_meadow_2": 1])
        XCTAssertEqual(s.album.unseenCards, ["sp_meadow_2"])
        // purchases, VIP
        XCTAssertFalse(s.purchases.noAds)
        XCTAssertEqual(s.purchases.purchaseCount, 0)
        XCTAssertEqual(s.purchases.processedTransactionIds, [])
        XCTAssertNil(s.vip.productId)
        XCTAssertNil(s.vip.expiresAt)
        XCTAssertEqual(s.segment, "nonpayer")
        // events
        let pass = try XCTUnwrap(s.events["pass_2026_12"])
        XCTAssertEqual(pass.type, "pass")
        XCTAssertTrue(pass.joined)
        XCTAssertEqual(pass.progress, 6)
        XCTAssertEqual(pass.winsTowardStamp, 1)
        XCTAssertEqual(pass.claimedTiers, ["free_1", "free_2"])
        XCTAssertEqual(pass.pendingTiers, ["free_3"])
        XCTAssertEqual(pass.tokens, 35)
        XCTAssertFalse(pass.goldTrack)
        XCTAssertNil(s.race)
        // daily systems
        XCTAssertEqual(s.daily.dayKey, "2026-12-14")
        XCTAssertEqual(s.daily.rewardCycleDay, 3)
        XCTAssertEqual(s.daily.lastRewardClaimDayKey, "2026-12-14")
        XCTAssertEqual(s.daily.tasks.map(\.id), ["win_levels_3", "use_boosters_2", "watch_ad_1"])
        XCTAssertEqual(s.daily.tasks.map(\.claimed), [true, false, false])
        XCTAssertEqual(s.daily.tasks[2].rewardTokens, 8)
        XCTAssertEqual(s.daily.ladderClaimedSteps, [0, 1])
        XCTAssertEqual(s.daily.dailyPuzzles["2026-12-14"], DailyPuzzleResult(moves: 7, par: 6, stars: 2, moveLog: ["ant:2,3", "bee:0,1", "ant:4,4"]))
        XCTAssertEqual(s.daily.loginStreak, 3)
        XCTAssertEqual(s.monthlyPass.freeClaimed, [1, 2])
        XCTAssertFalse(s.monthlyPass.premium)
        // the rest of the meta
        XCTAssertEqual(s.settings.language, "ru")
        XCTAssertEqual(s.settings.playerName, "Аня")
        XCTAssertFalse(s.settings.musicOn)
        XCTAssertEqual(s.museum.stars, 9)
        XCTAssertEqual(s.museum.rooms["lobby"]?.tasksDone, 3)
        XCTAssertEqual(s.museum.rooms["lobby"]?.chosen, [0: "free1", 1: "free1", 2: "free1"])
        XCTAssertEqual(s.onboarding.shownBeats, ["topBar", "museumIntro", "att", "today"])
        XCTAssertEqual(s.onboarding.openSummary?.levelsWon, 2)
        XCTAssertEqual(s.fun.storySeen, ["intro", "curator_10"])
        XCTAssertEqual(s.achievementsUnlocked, ["first_win", "levels_10"])
        XCTAssertEqual(s.league.weekStars, 37)
        XCTAssertEqual(s.fame.points, 140)
        XCTAssertEqual(s.attempt.level, 14)
        XCTAssertEqual(s.attempt.adContinues, 1)
        XCTAssertNotNil(s.parcel.claimedAt)
        XCTAssertFalse(s.goldenHall.opened)
    }

    // MARK: 1.0.1 — mid-game payer

    func testSave101KeepsAPayersProgressAndPurchases() throws {
        let s = try load("1_0_1")
        XCTAssertEqual(s.playerId, "3F2504E0-4F89-41D3-9A0C-0305E82C3301")
        // level
        XCTAssertEqual(s.maxLevel, 87)
        XCTAssertEqual(s.levelStars.count, 86)
        XCTAssertEqual(s.levelStars.values.reduce(0, +), 248)
        XCTAssertEqual(s.completedPaintings.count, 21)
        XCTAssertEqual(s.completedHalls, ["lobby"])
        XCTAssertEqual(s.bossFails, [75: 2])
        XCTAssertEqual(s.bossMercyUsed, [45])
        XCTAssertEqual(s.failStreak, 2)
        // currencies
        XCTAssertEqual(s.coins, 6_315)
        XCTAssertEqual(s.gems, 385)
        XCTAssertEqual(s.collectionStars, 212)
        XCTAssertEqual(s.eventTokens, 140)
        XCTAssertEqual(s.boosters, ["ladybug": 5, "magnifier": 3, "undo": 7, "net": 2, "anthill": 1, "xray": 1])
        XCTAssertEqual(s.pendingPacks, ["rare": 2, "gold": 1])
        XCTAssertEqual(try XCTUnwrap(s.unlimitedLivesUntil).timeIntervalSince1970, 1_799_526_427.75, accuracy: 0.001)
        // cards, skins
        XCTAssertEqual(s.album.cards.count, 41)
        XCTAssertEqual(s.album.cards.values.reduce(0, +), 65)
        XCTAssertEqual(s.album.cards["sp_garden_1"], 3)
        XCTAssertEqual(s.album.completedSets, ["garden", "meadow"])
        XCTAssertEqual(s.album.starChestsOpened, 2)
        XCTAssertEqual(s.ownedSkins, ["rare_moss_ant", "rare_honey_bee", "set_royal_guard", "pass_2026_12"])
        XCTAssertEqual(s.equippedSkins["ant"], "rare_moss_ant")
        XCTAssertEqual(s.fun.foil.count, 1)
        // purchases
        XCTAssertTrue(s.purchases.noAds)
        XCTAssertTrue(s.purchases.starterPackBought)
        XCTAssertEqual(s.purchases.purchaseCount, 3)
        XCTAssertEqual(s.purchases.totalSpent, 10.97, accuracy: 0.0001)
        XCTAssertEqual(s.purchases.processedTransactionIds, ["2000000812345671", "2000000812349904", "2000000813001177"])
        XCTAssertEqual(s.purchases.gemPackBonusUsed, ["gems_s"])
        XCTAssertEqual(s.purchases.gemPiggy, 46)
        XCTAssertEqual(s.purchaseLog.map(\.value), [1.99, 3.99, 4.99])
        XCTAssertEqual(s.segment, "payer")
        XCTAssertNil(s.vip.productId)
        // monthly pass (paid) and the yearly album
        XCTAssertTrue(s.monthlyPass.premium)
        XCTAssertEqual(s.monthlyPass.loginDays, 24)
        XCTAssertEqual(s.monthlyPass.freeClaimed, Array(1...23))
        XCTAssertEqual(s.monthlyPass.premiumClaimed, Array(1...21))
        XCTAssertEqual(s.yearAlbum.claimedMilestones, [1])
        // events
        let oldPass = try XCTUnwrap(s.events["pass_2026_12"])
        XCTAssertTrue(oldPass.completed)
        XCTAssertTrue(oldPass.goldTrack)
        XCTAssertEqual(oldPass.claimedTiers.count, 60)
        let pass = try XCTUnwrap(s.events["pass_2027_01"])
        XCTAssertEqual(pass.progress, 11)
        XCTAssertTrue(pass.goldTrack)
        XCTAssertFalse(pass.platinumTrack)
        XCTAssertEqual(pass.pendingTiers, ["free_10", "free_11", "gold_9"])
        XCTAssertEqual(pass.tokens, 140)
        let dig = try XCTUnwrap(s.events["dig_2027_01"]?.dig)
        XCTAssertEqual(dig.floor, 2)
        XCTAssertEqual(dig.brushed.count, 25)
        XCTAssertEqual(dig.collected, Array(0...8))
        XCTAssertEqual(dig.goldenBrushes, 1)
        XCTAssertEqual(dig.hintCell, 12)
        XCTAssertEqual(s.events["dig_2027_01"]?.tokenPacksBought, 1)
        let race = try XCTUnwrap(s.race)
        XCTAssertEqual(race.eventId, "race_2027_01_09")
        XCTAssertEqual(race.goal, 10)
        XCTAssertEqual(race.playerProgress, 4)
        XCTAssertEqual(race.bots.map(\.name), ["Mila", "Oskar", "Yuki", "Leon"])
        XCTAssertEqual(race.bots[2].intervals, [380.0, 372.5, 455.0, 498.5])
        XCTAssertEqual(race.bots[1].avatar.initials, "OS")
        XCTAssertEqual(s.racesWon, 3)
        XCTAssertEqual(s.tutorialRace.race?.finalPlace, 1)
        // daily systems
        XCTAssertEqual(s.daily.rewardStreak, 12)
        XCTAssertEqual(s.daily.bestLoginStreak, 19)
        XCTAssertTrue(s.daily.tasksBonusClaimed)
        XCTAssertEqual(s.daily.tasks.filter(\.claimed).count, 3)
        // meta
        XCTAssertEqual(s.settings.language, "de")
        XCTAssertTrue(s.settings.colorBlindMode)
        XCTAssertEqual(s.museum.rooms["lobby"]?.completed, true)
        XCTAssertEqual(s.museum.rooms["lobby"]?.chosen[3], "premium")
        XCTAssertEqual(s.museum.rooms["renaissance"]?.tasksDone, 4)
        XCTAssertEqual(s.museum.bossBonusLevels, [30, 45, 75])
        XCTAssertEqual(s.museum.goldFramesRewarded.count, 14)
        XCTAssertEqual(s.showcase.dream, "leg_starry_ant")
        XCTAssertEqual(s.jokers.silver, 1)
        XCTAssertEqual(s.photos.photos.count, 2)
        XCTAssertEqual(s.photos.photos[0].seed, 1_311_768_467_463_790_320)
        XCTAssertEqual(s.photos.photos[0].pixels.count, 16)
        XCTAssertEqual(s.photos.photos[1].senderMoves, [8, 9, 10, 12])
        XCTAssertEqual(s.photos.credits, 2)
        XCTAssertEqual(s.weekSeals.seals, 5)
        XCTAssertTrue(s.weekSeals.exclusiveGranted)
        XCTAssertEqual(s.offerHistory.closesInRow, ["fail_streak": 2])
        XCTAssertEqual(s.greenhouse.plots.count, 3)
        XCTAssertEqual(s.greenhouse.plots[0].plant, "tulip")
        XCTAssertTrue(s.greenhouse.plots[2].isEmpty)
        XCTAssertEqual(s.greenhouse.harvests["daisy"], 6)
        XCTAssertEqual(s.greenhouse.nectar, 37)
        XCTAssertEqual(s.league.tier, 2)
        XCTAssertEqual(s.league.pending.first?.reward.coins, 400)
        XCTAssertEqual(s.league.pending.first?.reward.packs, ["rare": 1])
        XCTAssertEqual(s.fame.claimedLevel, 7)
        XCTAssertEqual(s.fun.storySeen.count, 9)
        XCTAssertEqual(s.fun.reviewAskedVersion, "1.0.0")
        XCTAssertEqual(s.achievementsUnlocked.count, 6)
        XCTAssertEqual(s.attempt.boostersPre, ["net"])
    }

    // MARK: 1.1.0 — late-game weekly VIP

    func testSave110KeepsALateGameVIPsProgress() throws {
        let s = try load("1_1_0")
        XCTAssertEqual(s.playerId, "9B2D5E1A-6C77-4B0F-8E31-5A4C0D9F2B10")
        // level
        XCTAssertEqual(s.maxLevel, 512)
        XCTAssertEqual(s.levelStars.count, 511)
        XCTAssertEqual(s.levelStars.values.reduce(0, +), 1_494)
        XCTAssertEqual(s.levelStars[500], 2)
        XCTAssertEqual(s.levelStars[501], 3)
        XCTAssertEqual(s.completedPaintings.count, 127)
        XCTAssertEqual(s.completedHalls, ["lobby", "renaissance", "post_impressionism"])
        XCTAssertEqual(s.firstTryStreak, 5)
        // currencies
        XCTAssertEqual(s.coins, 48_210)
        XCTAssertEqual(s.gems, 2_970)
        XCTAssertEqual(s.collectionStars, 1_840)
        XCTAssertEqual(s.boosters["rainbow"], 2)
        XCTAssertEqual(s.boosters.count, 8)
        XCTAssertEqual(s.pendingPacks, ["gold": 2])
        XCTAssertEqual(s.jokers.silver, 3)
        XCTAssertEqual(s.jokers.gold, 1)
        // cards, skins
        XCTAssertEqual(s.album.cards.count, 108)
        XCTAssertEqual(s.album.cards.values.reduce(0, +), 324)
        XCTAssertTrue(s.album.albumCompleted)
        XCTAssertEqual(s.album.completedSets.count, 12)
        XCTAssertEqual(s.yearUniqueCards.count, 108)
        XCTAssertTrue(s.yearAlbum.finalClaimed)
        XCTAssertEqual(s.ownedSkins.count, 14)
        XCTAssertTrue(s.ownedSkins.contains("leg_faberge_scarab"))
        XCTAssertEqual(s.equippedSkins, ["ant": "leg_starry_ant", "scarab": "leg_faberge_scarab", "bee": "set_royal_empress"])
        XCTAssertEqual(s.fun.foil.count, 3)
        // VIP
        XCTAssertEqual(s.vip.productId, "vip_weekly")
        XCTAssertEqual(try XCTUnwrap(s.vip.expiresAt).timeIntervalSince1970, 1_804_373_299.875, accuracy: 0.001)
        XCTAssertNotNil(s.vip.graceUntil)
        XCTAssertTrue(s.vip.willAutoRenew)
        XCTAssertFalse(s.vip.isTrial)
        XCTAssertTrue(s.vip.trialUsed)
        XCTAssertEqual(s.vip.renewals, 7)
        XCTAssertEqual(s.vip.originalTransactionId, "2000000900000003")
        XCTAssertEqual(s.vip.lastTransactionId, "2000000900000014")
        XCTAssertEqual(s.vip.lastDailyClaimDayKey, "2027-03-02")
        // purchases
        XCTAssertEqual(s.purchases.purchaseCount, 10)
        XCTAssertEqual(s.purchases.processedTransactionIds.count, 14)
        XCTAssertEqual(s.purchases.totalSpent, 55.9, accuracy: 0.0001)
        XCTAssertTrue(s.purchases.pendingPassPlatinum)
        XCTAssertEqual(s.purchases.eventFinishTargetId, "board_2027_02")
        XCTAssertEqual(s.purchases.gemPiggy, 300)
        XCTAssertEqual(s.purchaseLog.count, 10)
        XCTAssertTrue(s.monthlyPass.premium)
        XCTAssertEqual(s.monthlyPass.cycle, 3)
        XCTAssertEqual(s.monthlyPass.premiumCarry, 1)
        // events
        let pass = try XCTUnwrap(s.events["pass_2027_03"])
        XCTAssertTrue(pass.goldTrack)
        XCTAssertTrue(pass.platinumTrack)
        XCTAssertEqual(pass.claimedTiers, ["free_1", "free_2", "gold_1", "gold_2", "platinum_1"])
        XCTAssertEqual(pass.pendingTiers, ["free_3", "gold_3", "platinum_2"])
        let board = try XCTUnwrap(s.events["board_2027_02"]?.board)
        XCTAssertEqual(board.position, 17)
        XCTAssertEqual(board.laps, 7)
        XCTAssertEqual(board.rolls, 9)
        XCTAssertTrue(board.doubleNext)
        XCTAssertEqual(board.milestones, [1, 2, 3])
        XCTAssertEqual(board.pendingMilestones, [4])
        XCTAssertEqual(board.dailyRollDay, 4)
        let merge = try XCTUnwrap(s.events["merge_2027_02"]?.merge)
        XCTAssertEqual(merge.cells.count, 25)
        XCTAssertEqual(merge.cells[6], 303)
        XCTAssertEqual(merge.orders, [3, 7, 9])
        XCTAssertEqual(merge.delivered, 9)
        XCTAssertEqual(merge.points, 420)
        XCTAssertEqual(s.events["dig_2027_01"]?.dig?.collected.count, 40)
        XCTAssertEqual(s.events["dig_2027_01"]?.completed, true)
        XCTAssertEqual(s.race?.finalPlace, 1)
        XCTAssertEqual(s.race?.rewardClaimed, false)
        XCTAssertEqual(s.racesWon, 27)
        // golden hall, showcase
        XCTAssertTrue(s.goldenHall.opened)
        XCTAssertEqual(s.goldenHall.tasks, [0: 1, 1: 0, 2: 1, 3: 0])
        XCTAssertEqual(s.goldenHall.slots.count, 12)
        XCTAssertEqual(s.goldenHall.pedestalSkinId, "leg_faberge_scarab")
        XCTAssertEqual(s.goldenHall.expansions, [1])
        XCTAssertEqual(s.showcase.ownedCosmetics, ["frame_faberge", "pedestal_malachite"])
        XCTAssertEqual(s.showcase.dream, "leg_monet_bee")
        XCTAssertEqual(s.showcase.paintingFrames, ["mona_lisa": "frame_faberge"])
        XCTAssertEqual(s.showcase.pedestal, "pedestal_malachite")
        XCTAssertEqual(s.showcase.tryOns.count, 2)
        // meta
        XCTAssertEqual(s.settings.playerName, "ハル")
        XCTAssertFalse(s.settings.soundOn)
        XCTAssertEqual(s.museum.rooms.count, 4)
        XCTAssertEqual(s.museum.rooms["dutch_golden_age"]?.tasksDone, 5)
        XCTAssertEqual(s.museum.earnedTotal, 1_521)
        XCTAssertEqual(s.museum.cash, 60)
        XCTAssertEqual(s.daily.rewardStreak, 80)
        XCTAssertEqual(s.fame.points, 91_250)
        XCTAssertEqual(s.fame.claimedPrestige, 1)
        XCTAssertEqual(s.greenhouse.plots.count, 5)
        XCTAssertEqual(s.greenhouse.harvestsTotal, 224)
        XCTAssertEqual(s.greenhouse.milestones, [1, 2, 3])
        XCTAssertEqual(s.league.tier, 5)
        XCTAssertEqual(s.league.bestTier, 6)
        XCTAssertEqual(s.league.pending.count, 2)
        XCTAssertEqual(s.fun.storySeen.count, 28)
        XCTAssertEqual(s.fun.lbRewardedWeeks.count, 4)
        XCTAssertEqual(s.attempt.tryOnSkinId, "leg_monet_bee")
        XCTAssertEqual(s.achievementsUnlocked.count, 12)
        // an unclaimed league reward with every kind of prize in it
        let r = try XCTUnwrap(s.league.pending.last?.reward)
        XCTAssertEqual(r.coins, 900)
        XCTAssertEqual(r.gems, 25)
        XCTAssertEqual(r.lives, 1)
        XCTAssertEqual(r.unlimitedLivesMinutes, 30)
        XCTAssertEqual(r.boosters, ["rainbow": 1])
        XCTAssertEqual(r.packs, ["gold": 1])
        XCTAssertEqual(r.stars, 12)
        XCTAssertEqual(r.eventTokens, 40)
        XCTAssertEqual(r.cards, ["sp_garden_4"])
        XCTAssertTrue(r.exclusiveCard)
        XCTAssertEqual(r.skins, ["rare_note_longhorn"])
        XCTAssertEqual(r.blestki, 30)
        XCTAssertEqual(r.jokers, ["silver": 1])
        XCTAssertEqual(r.photos, 1)
        XCTAssertEqual(r.frames, ["frame_vine"])
        XCTAssertEqual(r.decor, "lobby_vase")
        XCTAssertEqual(r.chest, "big")
        XCTAssertEqual(r.weekSeal, 1)
        XCTAssertEqual(r.seeds, ["rose": 2])
        XCTAssertEqual(r.nectar, 10)
        XCTAssertEqual(r.boardRolls, 3)
    }

    // MARK: Through the real save file

    private func tempSaveURL() -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("golden-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        tempFiles.append(dir)
        return dir.appendingPathComponent("save.json")
    }

    func testGoldenSaveSurvivesLoadChangeSaveReloadThroughTheSaveFile() throws {
        for version in Self.versions {
            let expected = try load(version)
            let url = tempSaveURL()
            try fixtureData(version).write(to: url)

            let store = SaveStore(fileURL: url, cloudSync: false)
            XCTAssertEqual(store.state, expected, "save \(version) read from disk")
            XCTAssertEqual(store.pendingDecodeReports, [], "save \(version)")
            let side = url.deletingLastPathComponent()
            XCTAssertFalse(FileManager.default.fileExists(atPath: side.appendingPathComponent("save.corrupt.json").path))
            XCTAssertFalse(FileManager.default.fileExists(atPath: side.appendingPathComponent("save.fallback.json").path))

            // the player plays on: one change, the file is rewritten by the current code
            store.update { $0.coins += 1 }
            let reloaded = SaveStore(fileURL: url, cloudSync: false)
            var want = expected
            want.coins += 1
            want.savedAt = reloaded.state.savedAt
            XCTAssertEqual(reloaded.state, want, "save \(version) after a save by the current code")
            XCTAssertEqual(reloaded.pendingDecodeReports, [])
        }
    }

    func testEconomyReadsTheBalancesOfAGoldenSave() throws {
        let store = SaveStore(fileURL: nil, cloudSync: false)
        store.replace(with: try load("1_1_0"))
        Analytics.stateProvider = { store.state }
        let economy = Economy(store: store, rc: RemoteConfigService(useFirebase: false))
        XCTAssertEqual(economy.balance(.coins), 48_210)
        XCTAssertEqual(economy.balance(.gems), 2_970)
        XCTAssertEqual(economy.blestki, 1_840)
        XCTAssertTrue(economy.ownsSkin("leg_starry_ant"))
        XCTAssertEqual(economy.boosterCount(.undo), 21)
    }

    // MARK: save_field_fallback

    /// The 1.0.1 save with some values replaced by ones the model cannot read.
    private func brokenSave(_ change: (inout [String: Any]) -> Void) throws -> Data {
        var obj = try json(try fixtureData("1_0_1"))
        change(&obj)
        return try JSONSerialization.data(withJSONObject: obj)
    }

    func testAFieldThatDoesNotDecodeFallsBackAloneAndIsReported() throws {
        let data = try brokenSave { obj in
            obj["boosters"] = "seven"                                   // top-level field of another type
            var museum = obj["museum"] as! [String: Any]
            var rooms = museum["rooms"] as! [String: Any]
            var lobby = rooms["lobby"] as! [String: Any]
            lobby["tasksDone"] = "many"                                 // a field deep inside
            rooms["lobby"] = lobby
            museum["rooms"] = rooms
            obj["museum"] = museum
            var daily = obj["daily"] as! [String: Any]
            var tasks = daily["tasks"] as! [[String: Any]]
            tasks[1]["target"] = ["x": 1]                               // inside an array element
            daily["tasks"] = tasks
            obj["daily"] = daily
            var race = obj["race"] as! [String: Any]
            race["bots"] = "none"                                       // a struct without defaults: the whole race goes
            obj["race"] = race
        }
        let (decoded, fallbacks, schema) = SaveStore.decodeReporting(data)
        let s = try XCTUnwrap(decoded, "a broken field must not cost the whole save")
        XCTAssertEqual(schema, 2)
        // the broken fields took their defaults...
        XCTAssertEqual(s.boosters, [:])
        XCTAssertEqual(s.museum.rooms["lobby"]?.tasksDone, 0)
        XCTAssertEqual(s.daily.tasks[1].target, 1)
        XCTAssertNil(s.race)
        // ...everything around them is intact
        XCTAssertEqual(s.coins, 6_315)
        XCTAssertEqual(s.gems, 385)
        XCTAssertEqual(s.maxLevel, 87)
        XCTAssertEqual(s.museum.rooms["lobby"]?.chosen.count, 9)
        XCTAssertEqual(s.museum.rooms["renaissance"]?.tasksDone, 4)
        XCTAssertEqual(s.daily.tasks.map(\.id), ["win_levels_5", "use_boosters_3", "watch_ad_2"])
        XCTAssertEqual(s.purchases.processedTransactionIds.count, 3)
        // and each one is reported with its path
        XCTAssertEqual(Set(fallbacks.map(\.field)), ["boosters", "museum.rooms.lobby.tasksDone", "daily.tasks.#.target", "race"])
        XCTAssertEqual(Set(fallbacks.map(\.reason)), ["type_mismatch"])
    }

    func testAMissingOrNullFieldIsADefaultNotAFallback() throws {
        let data = try brokenSave { obj in
            obj.removeValue(forKey: "gems")           // a field this version of the save never had
            obj["fame"] = NSNull()
            obj.removeValue(forKey: "greenhouse")
        }
        let (decoded, fallbacks, _) = SaveStore.decodeReporting(data)
        let s = try XCTUnwrap(decoded)
        XCTAssertEqual(s.gems, 0)
        XCTAssertEqual(s.fame, FameState())
        XCTAssertEqual(s.greenhouse, GreenhouseState())
        XCTAssertEqual(s.coins, 6_315)
        XCTAssertEqual(fallbacks, [], "absent keys are how old saves look: nothing to report")
    }

    func testAnUnreadableFileIsReportedAsFile() {
        let (decoded, fallbacks, schema) = SaveStore.decodeReporting(Data("not a save".utf8))
        XCTAssertNil(decoded)
        XCTAssertEqual(schema, 0)
        XCTAssertEqual(fallbacks.map(\.field), ["_file"])
        XCTAssertEqual(fallbacks.first?.reason, "corrupted")
    }

    func testFallbacksAreCollectedOnlyWhileASaveIsDecoded() throws {
        // The tolerant helper also decodes Remote Config objects: outside a save decode nothing is recorded.
        let broken = Data(#"{"soundOn":"loud","language":"ru"}"#.utf8)
        let settings = try JSONDecoder().decode(PlayerSettings.self, from: broken)
        XCTAssertTrue(settings.soundOn)
        XCTAssertEqual(settings.language, "ru")
        let (inside, recorded) = SaveDecodeLog.collect { try? JSONDecoder().decode(PlayerSettings.self, from: broken) }
        XCTAssertEqual(inside?.language, "ru")
        XCTAssertEqual(recorded, [SaveFieldFallback(field: "soundOn", reason: "type_mismatch")])
        let (_, after) = SaveDecodeLog.collect { 1 }
        XCTAssertEqual(after, [], "a new collection starts empty")
    }

    func testABrokenArrayIsReportedOncePerField() throws {
        let data = try brokenSave { obj in
            var daily = obj["daily"] as! [String: Any]
            var tasks = daily["tasks"] as! [[String: Any]]
            for i in tasks.indices { tasks[i]["progress"] = "half" }
            daily["tasks"] = tasks
            obj["daily"] = daily
        }
        let (_, fallbacks, _) = SaveStore.decodeReporting(data)
        XCTAssertEqual(fallbacks, [SaveFieldFallback(field: "daily.tasks.#.progress", reason: "type_mismatch")])
    }

    func testSaveStoreKeepsTheOriginalFileAndQueuesTheReport() throws {
        let url = tempSaveURL()
        let data = try brokenSave { $0["boosters"] = 12; $0["ownedSkins"] = "all" }
        try data.write(to: url)
        let store = SaveStore(fileURL: url, cloudSync: false)
        XCTAssertEqual(store.state.coins, 6_315, "the save is still loaded")
        XCTAssertEqual(store.state.boosters, [:])
        XCTAssertEqual(store.state.ownedSkins, [])

        let reports = store.pendingDecodeReports
        XCTAssertEqual(reports.count, 1)
        XCTAssertEqual(reports.first?.source, "local")
        XCTAssertEqual(reports.first?.schema, 2)
        XCTAssertEqual(Set(reports.first?.fallbacks.map(\.field) ?? []), ["boosters", "ownedSkins"])

        // the events the app sends on launch
        let events = SaveStore.fallbackEvents(reports)
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(Set(events.compactMap { $0["field"] as? String }), ["boosters", "ownedSkins"])
        for e in events {
            XCTAssertEqual(e["reason"] as? String, "type_mismatch")
            XCTAssertEqual(e["source"] as? String, "local")
            XCTAssertEqual(e["save_schema"] as? Int, 2)
            XCTAssertEqual(e["fields_total"] as? Int, 2)
        }

        // the untouched original stays next to the save for support, even after the next write
        store.update { $0.coins += 1 }
        let backup = url.deletingLastPathComponent().appendingPathComponent("save.fallback.json")
        XCTAssertEqual(try Data(contentsOf: backup), data)

        // reported once
        store.reportDecodeFallbacks()
        XCTAssertEqual(store.pendingDecodeReports, [])
    }

    func testFallbackEventsAreCappedPerSave() {
        let many = (0..<25).map { SaveFieldFallback(field: "f\($0)", reason: "type_mismatch") }
        let events = SaveStore.fallbackEvents([SaveDecodeReport(source: "cloud", schema: 2, fallbacks: many)])
        XCTAssertEqual(events.count, SaveDecodeReport.maxEventsPerDecode)
        XCTAssertEqual(events.first?["fields_total"] as? Int, 25)
        XCTAssertEqual(events.first?["source"] as? String, "cloud")
    }
}
