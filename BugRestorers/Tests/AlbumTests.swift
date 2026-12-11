//
//  AlbumTests.swift
//  BugRestorersTests
//
//  Packs (sizes, odds, guarantees, gold block, double event), duplicates -> stars,
//  set / album completion, star chest, species levels, equip, season reset,
//  and validation of the bundled cards_bugs.json.
//

import XCTest
@testable import BugRestorers

@MainActor
final class AlbumTests: XCTestCase {
    var store: SaveStore!
    var rc: RemoteConfigService!
    var economy: Economy!
    var album: Album!

    static let rarities = [1, 1, 1, 1, 2, 2, 3, 4, 5]

    /// 2 sets x 9 cards + 2 weekly exclusives + 2 Winter Tale exclusives (no week).
    static func makeFile() -> CardsFile {
        var cards: [CardDef] = []
        let species = ["ant", "longhorn", "bee", "caterpillar", "scarab", "ant", "longhorn", "bee", "ant"]
        for set in ["s1", "s2"] {
            for i in 0..<9 {
                cards.append(CardDef(id: "\(set)_\(i)", setId: set, species: species[i], rarity: rarities[i],
                                     nameEn: "Card \(i)", nameRu: "Карта \(i)", factEn: "", factRu: "",
                                     art: CardArt.placeholder))
            }
        }
        for w in 1...2 {
            cards.append(CardDef(id: "wk_\(w)", setId: "weekly", species: "bee", rarity: 5, nameEn: "Weekly \(w)",
                                 nameRu: "Неделя \(w)", factEn: "", factRu: "", art: CardArt.placeholder,
                                 exclusive: true, week: w))
        }
        for w in 1...2 {
            cards.append(CardDef(id: "wt_\(w)", setId: Album.winterSetId, species: "ant", rarity: 5, nameEn: "Winter \(w)",
                                 nameRu: "Зима \(w)", factEn: "", factRu: "", art: CardArt.placeholder,
                                 exclusive: true, bg: "winter_garden"))
        }
        let sets = ["s1", "s2"].map {
            CardSetDef(id: $0, nameEn: $0, nameRu: $0, color: "#FFFFFF", symbol: "leaf.fill", reward: .coins(500))
        }
        return CardsFile(season: "spring", seasonNameEn: "Spring", seasonNameRu: "Весна", sets: sets, cards: cards)
    }

    override func setUp() async throws {
        try await super.setUp()
        store = SaveStore(fileURL: nil, cloudSync: false)
        rc = RemoteConfigService(useFirebase: false)
        rc.overrides[RCKey.albumSeasonId.rawValue] = "spring"
        // 8-week season that started yesterday: week 1, far from the gold block.
        rc.overrides[RCKey.albumSeasonEnd.rawValue] = ISODate.string(Date().addingTimeInterval(55 * 86_400))
        Analytics.isEnabled = false
        let s = store!
        Analytics.stateProvider = { s.state }
        economy = Economy(store: store, rc: rc)
        album = Album(store: store, rc: rc, economy: economy, file: AlbumTests.makeFile())
        album.rng = CoreRNG(seed: 42)
        album.doubleCardsActive = { false }
        economy.album = album
    }

    // MARK: Packs

    func testPackSizes() {
        XCTAssertEqual(album.openPack(.single, source: "test").cards.count, 1)
        XCTAssertEqual(album.openPack(.common, source: "test").cards.count, 3)
        XCTAssertEqual(album.openPack(.rare, source: "test").cards.count, 4)
        XCTAssertEqual(album.openPack(.gold, source: "test").cards.count, 6)
    }

    func testDoubleCardsEventDoublesPacks() {
        album.doubleCardsActive = { true }
        XCTAssertEqual(album.drawCards(.common).count, 6)
        XCTAssertEqual(album.drawCards(.gold).count, 12)
    }

    func testRareAndGoldGuarantees() {
        for _ in 0..<300 {
            XCTAssertTrue(album.drawCards(.rare).contains { $0.rarity >= 3 }, "rare pack must contain a 3+ star card")
            XCTAssertTrue(album.drawCards(.gold).contains { $0.rarity >= 4 }, "gold pack must contain a 4+ star card")
        }
    }

    func testExclusivesNeverDropFromPacks() {
        for _ in 0..<300 {
            XCTAssertFalse(album.drawCards(.gold).contains { $0.exclusive })
        }
    }

    func testOddsTableMatchesConfig() {
        let table = album.oddsTable(for: .common)
        XCTAssertEqual(table.map { $0.rarity }, [1, 2, 3, 4, 5])
        XCTAssertEqual(table.reduce(0) { $0 + $1.percent }, 100, accuracy: 0.001)
        XCTAssertEqual(table[0].percent, 50, accuracy: 0.001)
        XCTAssertEqual(table[4].percent, 2, accuracy: 0.001)
    }

    func testRarityDistributionRoughlyFollowsOdds() {
        var counts = [Int](repeating: 0, count: 6)
        let n = 20_000
        for _ in 0..<n {
            for c in album.drawCards(.single) { counts[c.rarity] += 1 }
        }
        XCTAssertEqual(Double(counts[1]) / Double(n), 0.50, accuracy: 0.02)
        XCTAssertEqual(Double(counts[2]) / Double(n), 0.28, accuracy: 0.02)
        XCTAssertEqual(Double(counts[5]) / Double(n), 0.02, accuracy: 0.005)
    }

    func testGoldBlockInLastDaysOfSeason() {
        rc.overrides[RCKey.albumSeasonEnd.rawValue] = ISODate.string(Date().addingTimeInterval(3 * 86_400))
        XCTAssertTrue(album.isGoldBlocked())
        for _ in 0..<500 {
            XCTAssertFalse(album.drawCards(.common).contains { $0.rarity >= 4 }, "no gold cards from common packs")
            XCTAssertFalse(album.drawCards(.single).contains { $0.rarity >= 4 })
        }
        XCTAssertEqual(album.oddsTable(for: .common)[3].percent, 0)
        XCTAssertTrue(album.drawCards(.gold).contains { $0.rarity >= 4 }, "gold packs keep their guarantee")

        rc.overrides[RCKey.albumSeasonEnd.rawValue] = ISODate.string(Date().addingTimeInterval(10 * 86_400))
        XCTAssertFalse(album.isGoldBlocked())
    }

    func testPendingPackOpening() {
        economy.grant(.pack(.rare), source: .chest)
        XCTAssertEqual(album.nextPendingPack, .rare)
        let r = album.openPendingPack(.rare)
        XCTAssertEqual(r?.cards.count, 4)
        XCTAssertNil(album.openPendingPack(.rare))
        XCTAssertNil(album.nextPendingPack)
    }

    // MARK: Duplicates, sets, album

    func testDuplicatesBecomeStars() {
        let first = album.grantCard("s1_7", source: "test")      // 4 stars
        XCTAssertEqual(first?.isNew, true)
        XCTAssertEqual(first?.starsGained, 0)
        let dup = album.grantCard("s1_7", source: "test")
        XCTAssertEqual(dup?.isNew, false)
        XCTAssertEqual(dup?.starsGained, 4)
        XCTAssertEqual(economy.collectionStars, 4)
        XCTAssertEqual(album.copies(of: "s1_7"), 2)
        XCTAssertNil(album.grantCard("nope", source: "test"))
    }

    func testSetCompletionGrantsRewardOnce() {
        for i in 0..<8 { album.grantCard("s1_\(i)", source: "test") }
        XCTAssertFalse(album.isSetComplete("s1"))
        XCTAssertEqual(economy.coins, 0)
        album.grantCard("s1_8", source: "test")
        XCTAssertTrue(album.isSetComplete("s1"))
        XCTAssertEqual(store.state.album.completedSets, ["s1"])
        XCTAssertEqual(economy.coins, 500)
        album.grantCard("s1_8", source: "test")
        XCTAssertEqual(economy.coins, 500, "set reward is granted once")
        XCTAssertEqual(economy.gems, rc.int(.gemsAlbumSet), "a set also gives gems (gems_album_set) once")
    }

    func testReconcileRecordsSetsCompletedOutsidePacks() {
        // Cards written straight into the save (older saves, the screenshot seed): no record, no reward yet.
        store.update { s in for i in 0..<9 { s.album.cards["s2_\(i)"] = 1 } }
        XCTAssertTrue(album.isSetComplete("s2"))
        XCTAssertEqual(store.state.album.completedSets, [])
        XCTAssertEqual(album.reconcileCompletedSets(), ["s2"])
        XCTAssertEqual(store.state.album.completedSets, ["s2"])
        XCTAssertEqual(economy.coins, 0, "reconcile only records, it pays nothing")
        XCTAssertEqual(album.reconcileCompletedSets(), [], "idempotent")
        let gc = GameCenterService(store: store)
        XCTAssertEqual(gc.progress(.firstSet), 1, "the First set achievement counts it")
    }

    func testSetCompletionSignalsYearAlbum() {
        let passes = Passes(store: store, rc: rc, economy: economy)
        for i in 0..<9 { album.grantCard("s1_\(i)", source: "test") }
        XCTAssertEqual(passes.yearSetsDone, 1, "CoreSignal.setCompleted feeds the yearly album")
        XCTAssertEqual(store.state.yearAlbum.completedSets, ["spring:s1"])
    }

    func testAlbumCompletionGrantsGems() {
        for set in ["s1", "s2"] { for i in 0..<9 { album.grantCard("\(set)_\(i)", source: "test") } }
        XCTAssertEqual(economy.gems, rc.int(.gemsAlbumSet) * 2 + rc.int(.gemsAlbumComplete))
    }

    func testStarChestTimerSkipForGems() {
        XCTAssertNil(album.starChestSkipCostGems(), "no timer running")
        store.update { $0.album.lastStarChestAt = Date().addingTimeInterval(-3_600) }
        XCTAssertEqual(album.starChestSkipCostGems(), 23 * rc.int(.gemsStarChestSkipPerHour), "23 started hours left")
        XCTAssertFalse(album.skipStarChestTimerWithGems(), "no gems")
        economy.earn(.gems, 200, source: .other)
        XCTAssertTrue(album.skipStarChestTimerWithGems())
        XCTAssertNil(album.starChestAvailableAt)
    }

    func testAlbumCompletion() {
        for set in ["s1", "s2"] { for i in 0..<9 { album.grantCard("\(set)_\(i)", source: "test") } }
        XCTAssertTrue(album.isAlbumComplete)
        XCTAssertEqual(album.progress, 1, accuracy: 0.0001)
        XCTAssertTrue(store.state.album.profileFrames.contains("frame_spring"))
        XCTAssertEqual(economy.coins, 500 * 2 + album.albumCompleteReward.coins)
        XCTAssertEqual(economy.pendingPackCount(.gold), album.albumCompleteReward.packCount(.gold))
    }

    func testWeeklyExclusive() {
        let r = album.grantWeeklyExclusive(source: "ad_ladder")
        XCTAssertEqual(r?.card.id, "wk_1", "first season week gives the first exclusive")
        XCTAssertEqual(album.grantEventExclusive(source: "event")?.card.id, "wk_2")
        XCTAssertEqual(album.uniqueOwnedCount, 0, "exclusives are not part of album progress")
    }

    func testWinterTaleCardsAreEventOnly() {
        XCTAssertEqual(album.weeklyExclusives.map { $0.id }, ["wk_1", "wk_2"], "winter cards never enter the ad rotation")
        XCTAssertEqual(album.winterExclusives.map { $0.id }, ["wt_1", "wt_2"])
        // Late in the season the weekly pick stays on the last weekly card.
        XCTAssertEqual(album.weeklyExclusive(now: Date().addingTimeInterval(50 * 86_400))?.id, "wk_2")
        // A non-winter event gives weekly exclusives only.
        XCTAssertEqual(album.grantEventExclusive(source: "event")?.card.id, "wk_1")
        // A winter-themed event prefers an unowned Winter Tale card.
        XCTAssertEqual(album.grantEventExclusive(source: "event", theme: EventCalendar.winterTheme)?.card.id, "wt_1")
        XCTAssertEqual(album.grantEventExclusive(source: "event", theme: EventCalendar.winterTheme)?.card.id, "wt_2")
        // All winter cards owned: falls back to the weekly ones.
        XCTAssertEqual(album.grantEventExclusive(source: "event", theme: EventCalendar.winterTheme)?.card.id, "wk_2")
        XCTAssertEqual(album.card(id: "wt_1")?.bgImageName, "card_bg_winter_garden")
        XCTAssertEqual(album.card(id: "wk_1")?.bgImageName, "card_bg_weekly")
    }

    func testExclusiveCardThroughEconomyGrant() {
        var reward = RewardBundle()
        reward.exclusiveCard = true
        economy.grant(reward, source: .ad)
        XCTAssertTrue(album.isOwned("wk_1"))
    }

    // MARK: Star chest

    func testStarChest() {
        economy.earn(.stars, 299, source: .album)
        XCTAssertFalse(album.canOpenStarChest(.small))
        economy.earn(.stars, 1, source: .album)
        XCTAssertTrue(album.canOpenStarChest(.small))
        XCTAssertFalse(album.canOpenStarChest(.big))
        let reward = album.openStarChest(.small)
        XCTAssertNotNil(reward)
        XCTAssertEqual(economy.collectionStars, 0)
        XCTAssertEqual(economy.pendingPackCount(.rare), 1)
        economy.earn(.stars, 900, source: .album)
        XCTAssertNil(album.openStarChest(.big), "only one chest per 24 h")
        XCTAssertNotNil(album.starChestAvailableAt)
        store.update { $0.album.lastStarChestAt = Date().addingTimeInterval(-86_401) }
        XCTAssertNotNil(album.openStarChest(.big))
        XCTAssertEqual(economy.pendingPackCount(.gold), 1)
        XCTAssertEqual(economy.collectionStars, 100)
    }

    // MARK: Species levels & looks

    func testSpeciesLevelThresholds() {
        let expected: [(Int, Int)] = [(0, 1), (2, 1), (3, 2), (5, 2), (6, 3), (9, 3), (10, 4), (14, 4), (15, 5), (40, 5)]
        for (n, lvl) in expected {
            XCTAssertEqual(Album.speciesLevel(forUniqueCount: n), lvl, "unique \(n)")
        }
    }

    func testBonusChargeSpecies() {
        XCTAssertNil(album.bonusChargeSpecies(among: ["ant", "bee"]))
        // 6 unique ants -> level 3.
        for id in ["s1_0", "s1_5", "s1_8", "s2_0", "s2_5", "s2_8"] { album.grantCard(id, source: "test") }
        XCTAssertEqual(album.speciesLevel("ant"), 3)
        XCTAssertEqual(album.bonusChargeSpecies(among: ["ant", "bee"]), "ant")
        XCTAssertNil(album.bonusChargeSpecies(among: ["bee", "longhorn"]))
        rc.overrides[RCKey.speciesBonusEnabled.rawValue] = "false"
        XCTAssertNil(album.bonusChargeSpecies(among: ["ant"]))
    }

    func testEquipRequiresOwnership() {
        XCTAssertFalse(album.equip("s1_1"))
        album.grantCard("s1_1", source: "test")
        XCTAssertTrue(album.equip("s1_1"))
        XCTAssertEqual(album.equippedCard(for: "longhorn")?.id, "s1_1")
        XCTAssertNotNil(album.equippedArt(for: "longhorn"))
        XCTAssertNil(album.equippedArt(for: "bee"))
    }

    func testEquipExclusiveSkin() throws {
        let id = "vip_2027_02"
        let skin = try XCTUnwrap(SkinCatalog.skin(id))
        XCTAssertFalse(album.equipSkin(id), "not owned")
        economy.grant(.skin(id), source: .vip)
        XCTAssertTrue(album.equipSkin(id))
        XCTAssertEqual(album.equippedArt(for: skin.species), skin.art)
        XCTAssertNil(album.equippedCard(for: skin.species))
    }

    func testUnseenBadges() {
        album.grantCard("s2_3", source: "test")
        XCTAssertEqual(album.unseenCount, 1)
        album.markSeen("s2_3")
        XCTAssertEqual(album.unseenCount, 0)
    }

    func testSeasonChangeResetsProgress() {
        album.grantCard("s1_0", source: "test")
        XCTAssertTrue(album.isOwned("s1_0"))
        rc.overrides[RCKey.albumSeasonId.rawValue] = "summer"
        album.ensureSeason()
        XCTAssertFalse(album.isOwned("s1_0"))
        XCTAssertEqual(store.state.album.seasonId, "summer")
    }

    // MARK: Bundled content

    func testBundledCardsFileIsValid() throws {
        guard let file = Album.loadBundleFile() else {
            throw XCTSkip("cards_bugs.json is not in the test host bundle")
        }
        let regular = file.cards.filter { !$0.exclusive }
        let exclusive = file.cards.filter { $0.exclusive }
        XCTAssertEqual(file.sets.count, 12)
        XCTAssertEqual(regular.count, 108)
        XCTAssertEqual(exclusive.count, 12, "8 weekly + 4 Winter Tale")
        XCTAssertEqual(exclusive.filter { $0.setId == Album.winterSetId }.count, 4)
        XCTAssertTrue(exclusive.filter { $0.setId == Album.winterSetId }.allSatisfy { $0.week == nil && $0.bg != nil })
        XCTAssertEqual(Set(file.cards.map { $0.id }).count, file.cards.count, "card ids are unique")
        let validSpecies: Set<String> = ["ant", "longhorn", "bee", "caterpillar", "scarab", "ladybug"]
        for set in file.sets {
            let cards = regular.filter { $0.setId == set.id }
            XCTAssertEqual(cards.count, 9, set.id)
            XCTAssertEqual(cards.map { $0.rarity }.sorted(), AlbumTests.rarities, set.id)
        }
        for c in file.cards {
            XCTAssertTrue(validSpecies.contains(c.species), c.id)
            XCTAssertNotNil(CardPattern(rawValue: c.art.pattern), c.id)
            XCTAssertNotNil(CardEyes(rawValue: c.art.eyes), c.id)
            XCTAssertNotNil(CardAccessory(rawValue: c.art.accessory), c.id)
            XCTAssertFalse(c.factEn.isEmpty, c.id)
            XCTAssertFalse(c.factRu.isEmpty, c.id)
        }
    }

    // MARK: Dec 9: common pack incomplete-set guarantee, first season shown as Winter

    func testCommonPackAlwaysHasACardOfAnIncompleteSet() {
        // s1 complete: every common pack must bring at least one s2 card.
        store.update { s in for i in 0..<9 { s.album.cards["s1_\(i)"] = 1 } }
        XCTAssertTrue(album.isSetComplete("s1"))
        XCTAssertFalse(album.isSetComplete("s2"))
        for _ in 0..<500 {
            XCTAssertTrue(album.drawCards(.common).contains { $0.setId == "s2" }, "common pack: a card of an unfinished set")
        }
        // Single packs are unchanged (no guarantee): they still draw s1 cards sometimes.
        var singleS1 = 0
        for _ in 0..<300 where album.drawCards(.single).first?.setId == "s1" { singleS1 += 1 }
        XCTAssertGreaterThan(singleS1, 0)
        // Every set done: no-op, still 3 cards.
        store.update { s in for i in 0..<9 { s.album.cards["s2_\(i)"] = 1 } }
        XCTAssertEqual(album.drawCards(.common).count, 3)
    }

    func testIncompleteSetGuaranteeRespectsTheGoldBlock() {
        store.update { s in for i in 0..<9 { s.album.cards["s1_\(i)"] = 1 } }
        rc.overrides[RCKey.albumSeasonEnd.rawValue] = ISODate.string(Date().addingTimeInterval(3 * 86_400))
        XCTAssertTrue(album.isGoldBlocked())
        for _ in 0..<300 {
            let cards = album.drawCards(.common)
            XCTAssertFalse(cards.contains { $0.rarity >= 4 })
            XCTAssertTrue(cards.contains { $0.setId == "s2" })
        }
    }

    func testFirstSeasonIsWinterThemedAndEndsFebruary8() {
        rc.overrides[RCKey.albumSeasonEnd.rawValue] = nil
        XCTAssertEqual(rc.string(.albumSeasonId), "spring", "season id stays stable (persisted progress)")
        XCTAssertEqual(album.seasonEnd, ISODate.parse("2027-02-08T00:00:00Z"))
        XCTAssertEqual(album.seasonStart, ISODate.parse("2026-12-14T00:00:00Z"), "8 weeks")
        XCTAssertEqual(album.displayTheme?.theme, "winter")
        XCTAssertFalse(album.seasonName.isEmpty)
        XCTAssertNotEqual(album.seasonName, "Spring")
        // A later season that reuses the id shows its own content name.
        rc.overrides[RCKey.albumSeasonEnd.rawValue] = "2027-05-31T00:00:00Z"
        XCTAssertNil(album.displayTheme)
    }
}
