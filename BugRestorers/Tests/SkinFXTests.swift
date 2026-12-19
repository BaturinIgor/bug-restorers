//
//  SkinFXTests.swift
//  BugRestorersTests
//
//  Dec 19 (Igor: paid skins must live through their painted art only): no blink pose swap, every legendary
//  keeps its own particle motion on the board, halo colours come from the skin palette, and the optional
//  painted FX art is looked up by skin id.
//

import Combine
import XCTest
@testable import BugRestorers

@MainActor
final class SkinFXTests: XCTestCase {

    func testIdlePoseNeverSwapsFrames() {
        for t in stride(from: 0.0, to: 20, by: 0.01) {
            XCTAssertEqual(BugSprites.idlePose(t, seed: 3), "master", "blink frame swap at t=\(t)")
        }
    }

    func testSignatureLegendariesMoveDifferently() throws {
        let ids = ["leg_starry_ant", "leg_clockwork_longhorn", "leg_crystal_dragonfly", "leg_phoenix_caterpillar",
                   "leg_faberge_scarab"]
        var trails: [String: FXMotion] = [:]
        for id in ids {
            let skin = try XCTUnwrap(SkinCatalog.skin(id), id)
            let trail = try XCTUnwrap(skin.slots.trail, id)
            trails[id] = FXMotion(trail)
        }
        XCTAssertEqual(trails["leg_starry_ant"], .orbit)
        XCTAssertEqual(trails["leg_clockwork_longhorn"], .fall)
        XCTAssertEqual(trails["leg_crystal_dragonfly"], .twinkle)
        XCTAssertEqual(trails["leg_phoenix_caterpillar"], .rise)
        XCTAssertEqual(trails["leg_faberge_scarab"], .fall)
        // Clockwork and Fabergé share a falling motion but differ by palette (brass vs jewel colours).
        XCTAssertNotEqual(SkinCatalog.skin("leg_clockwork_longhorn")?.palette, SkinCatalog.skin("leg_faberge_scarab")?.palette)
    }

    func testGlowColourIsFromThePalette() throws {
        for id in ["leg_starry_ant", "leg_phoenix_caterpillar", "leg_crystal_dragonfly"] {
            let skin = try XCTUnwrap(SkinCatalog.skin(id))
            XCTAssertTrue(skin.palette.contains(SkinFX.glowHex(skin)), id)
        }
        // starry ant glows in its star yellow, not in the dark night blue
        XCTAssertEqual(SkinFX.glowHex(SkinCatalog.skin("leg_starry_ant")), "#F4D35E")
        XCTAssertEqual(SkinFX.glowHex(nil), "#F6D88A")
    }

    func testPaintedFXArtIsOptional() {
        // No Gemini FX art in the bundle yet: lookups fall back (nil) instead of drawing anything in code.
        let skin = SkinCatalog.skin("leg_phoenix_caterpillar")
        if !UIKitArt.has("fx_leg_phoenix_caterpillar_bit") {
            XCTAssertNil(SkinFX.fxArt(skin, "bit"))
        }
        XCTAssertNil(SkinFX.fxArt(nil, "bit"))
    }

    func testSkinWithoutOwnArtUsesTheSpeciesSprite() throws {
        let skin = try XCTUnwrap(SkinCatalog.skin("rare_moss_ant"))
        let sp = SkinPainter.sprite(species: .ant, art: skin.art, skin: skin)
        if BugSprites.has("ant") { XCTAssertEqual(sp?.id, "ant") }
    }

    func testDatedIdsStripNumericSuffixes() {
        XCTAssertEqual(BugSprites.datedIds("myth_leonardo_2027_12"),
                       ["myth_leonardo_2027_12", "myth_leonardo_2027", "myth_leonardo"])
        XCTAssertEqual(BugSprites.datedIds("rare_moss_ant"), ["rare_moss_ant"])
        XCTAssertEqual(BugSprites.datedIds("2027"), ["2027"])
    }

    /// Review round 13: the old version used `rare_moss_ant`, which has no art, so it passed without the species
    /// guard. `leg_starry_ant` has its own sprite: drawn on the ant, never on another species.
    func testSkinArtOnlyOnItsOwnSpecies() throws {
        let skin = try XCTUnwrap(SkinCatalog.skin("leg_starry_ant"))
        XCTAssertTrue(BugSprites.has("leg_starry_ant"), "the starry ant has painted art")
        XCTAssertEqual(BugSprites.id(species: .ant, skin: skin), "leg_starry_ant")
        XCTAssertNil(BugSprites.id(species: .bee, skin: skin), "a skin's art never on another species")
        if BugSprites.has("bee") {
            XCTAssertEqual(SkinPainter.sprite(species: .bee, art: skin.art, skin: skin)?.id, "bee")
        }
        // Mythic Leonardo (all species): its own art on its primary species, the species sprite on the others.
        if let leo = SkinCatalog.skin("myth_leonardo_2027"), BugSprites.has("bee") {
            XCTAssertEqual(SkinPainter.sprite(species: .bee, art: leo.art, skin: leo)?.id, "bee")
        }
    }

    /// Review round 13: a legendary / mythic on sale must have its own painted sprite (otherwise it is the plain
    /// species with a hue turn for 900 gems). Art-pending ones are held back from the showcase until the art is in.
    func testEveryPurchasableLegendaryHasItsOwnSprite() {
        let store = SaveStore(fileURL: nil, cloudSync: false)
        let rc = RemoteConfigService(useFirebase: false)
        Analytics.isEnabled = false
        Analytics.stateProvider = { store.state }
        let economy = Economy(store: store, rc: rc)
        let showcase = Showcase(store: store, rc: rc, economy: economy)
        showcase.nowOverride = showcase.launchDate.addingTimeInterval(3 * 365 * 86_400)   // every month released
        let legends = showcase.items.filter { $0.kind == .skin && $0.rarity >= .legendary }
        XCTAssertFalse(legends.isEmpty, "some legendary is on sale")
        for item in legends {
            XCTAssertTrue(BugSprites.datedIds(item.id).contains { BugSprites.has($0) }, "\(item.id) is sold without its own art")
        }
        if let hero = showcase.hero {
            XCTAssertTrue(BugSprites.datedIds(hero.id).contains { BugSprites.has($0) }, "legend of the week \(hero.id) has no art")
        }
        for s in SkinCatalog.all where s.sellable && s.rarity >= .legendary {
            XCTAssertEqual(SkinCatalog.saleBlocked(s), !BugSprites.datedIds(s.id).contains { BugSprites.has($0) }, s.id)
        }
    }
}

/// Review round 13: the update 1.1 menu hop picks at most one home button.
@MainActor
final class BadgesHopTests: XCTestCase {

    func testRestoreReadyWinsTheHop() {
        let b = Badges(store: SaveStore(fileURL: nil, cloudSync: false))
        b.setHomeMovers(todayShown: true, restoreReady: true)
        XCTAssertEqual(b.hopPlace(), .museumTask, "a ready restoration is the one hopping button")
        b.setHomeMovers(todayShown: false, restoreReady: true)
        XCTAssertEqual(b.hopPlace(), .museumTask)
    }

    func testHiddenTodayNeverHops() {
        let b = Badges(store: SaveStore(fileURL: nil, cloudSync: false))
        b.setHomeMovers(todayShown: false, restoreReady: false)
        let place = b.hopPlace()
        XCTAssertNotEqual(place, .today, "Today is not on screen (locked hall)")
        XCTAssertNotEqual(place, .museumTask, "nothing to restore")
        if let place {
            XCTAssertTrue([.events, .shop].contains(place))
            XCTAssertGreaterThan(b.claimable(place), 0, "only a place with something to claim hops")
        }
    }

    func testOrderIsTodayEventsShop() {
        let b = Badges(store: SaveStore(fileURL: nil, cloudSync: false))
        b.setHomeMovers(todayShown: true, restoreReady: false)
        guard let place = b.hopPlace() else { return }
        let order: [BadgePlace] = [.today, .events, .shop]
        let idx = order.firstIndex(of: place) ?? 99
        for earlier in order.prefix(idx) {
            XCTAssertEqual(b.claimable(earlier), 0, "\(earlier) comes before \(place)")
        }
    }

    func testSetHomeMoversPublishesOnlyOnChange() {
        let b = Badges(store: SaveStore(fileURL: nil, cloudSync: false))
        b.setHomeMovers(todayShown: true, restoreReady: false)
        var changes = 0
        let sub = b.objectWillChange.sink { _ in changes += 1 }
        b.setHomeMovers(todayShown: true, restoreReady: false)
        XCTAssertEqual(changes, 0, "same values: no redraw of the home screen")
        b.setHomeMovers(todayShown: true, restoreReady: true)
        XCTAssertGreaterThan(changes, 0)
        sub.cancel()
    }
}

/// Review round 13: the idle nudge has an RC switch and stays off on later, hard and boss levels.
@MainActor
final class IdleHintGateTests: XCTestCase {

    private func allowed(level: Int, hard: Bool = false, boss: Bool = false, enabled: Bool = true,
                         shown: Bool = false, max: Int = 30) -> Bool {
        Hint.idleAllowed(enabled: enabled, levelNumber: level, maxLevel: max, hard: hard, boss: boss,
                         shownThisAttempt: shown)
    }

    func testEarlyNormalLevelGetsTheNudge() {
        XCTAssertTrue(allowed(level: 1))
        XCTAssertTrue(allowed(level: 30))
    }

    func testAfterMaxLevelNoNudge() {
        XCTAssertFalse(allowed(level: 31))
        XCTAssertFalse(allowed(level: 120))
        XCTAssertTrue(allowed(level: 40, max: 50), "the last level comes from RC")
    }

    func testHardBossDailyNoNudge() {
        XCTAssertFalse(allowed(level: 13, hard: true), "hard / very hard level")
        XCTAssertFalse(allowed(level: 20, boss: true), "boss level")
        XCTAssertFalse(allowed(level: 0), "daily / event level (id 0)")
    }

    func testSwitchAndOncePerAttempt() {
        XCTAssertFalse(allowed(level: 5, enabled: false), "RC idle_hint_enabled = false")
        XCTAssertFalse(allowed(level: 5, shown: true), "at most once per attempt")
    }

    func testRemoteConfigDefaults() {
        let rc = RemoteConfigService(useFirebase: false)
        XCTAssertTrue(rc.bool(.idleHintEnabled))
        XCTAssertEqual(rc.int(.idleHintMaxLevel), 30)
        XCTAssertEqual(rc.int(.idleHintDelaySec), 10)
    }
}
