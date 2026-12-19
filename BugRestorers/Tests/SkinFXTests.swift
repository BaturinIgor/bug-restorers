//
//  SkinFXTests.swift
//  BugRestorersTests
//
//  Dec 19 (Igor: paid skins must live through their painted art only): no blink pose swap, every legendary
//  keeps its own particle motion on the board, halo colours come from the skin palette, and the optional
//  painted FX art is looked up by skin id.
//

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

    func testSkinArtOnlyOnItsOwnSpecies() throws {
        let skin = try XCTUnwrap(SkinCatalog.skin("rare_moss_ant"))
        let other: Species = skin.species == Species.ant.rawValue ? .bee : .ant
        XCTAssertNil(BugSprites.id(species: other, skin: skin))
        let sp = SkinPainter.sprite(species: other, art: skin.art, skin: skin)
        if BugSprites.has(other.rawValue) { XCTAssertEqual(sp?.id, other.rawValue) }
    }
}
