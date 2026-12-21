//
//  MotionR14Tests.swift
//  BugRestorersTests
//
//  Round 14, workstream "motion" (heat, animation, sound engine, art instead of code):
//  - the sound engine pauses after silence (`EngineIdle`);
//  - shell colours of sprites are baked once (`BugSprites.hueRotated` / `tintedImage`), no filter per frame;
//  - "Fewer effects" (PlayerSettings.lessEffects) and Remote Config `juice_v11` switch the live effects;
//  - frames / pedestals without painted art are neither sold nor given as fame prizes; "Golden family" is shown
//    in a painted frame; a new frame PNG is picked up by measuring its opening;
//  - small pure helpers of the win / fail screens and of the idle nudge.
//

import SwiftUI
import UIKit
import XCTest
@testable import BugRestorers

@MainActor
final class MotionR14Tests: XCTestCase {

    // MARK: Sound engine idle

    func testEnginePausesOnlyAfterSilence() {
        var idle = EngineIdle()
        idle.noteSound(now: 100, duration: 1.5)
        XCTAssertGreaterThan(idle.pauseIn(now: 100), 0, "a sound is playing")
        XCTAssertGreaterThan(idle.pauseIn(now: 101.5 + EngineIdle.idleSeconds - 0.1), 0, "not quiet long enough yet")
        XCTAssertLessThanOrEqual(idle.pauseIn(now: 101.5 + EngineIdle.idleSeconds), 0, "quiet for the whole idle time")
    }

    func testLaterShortSoundDoesNotCutALongOne() {
        var idle = EngineIdle()
        idle.noteSound(now: 10, duration: 3)       // fanfare until 13
        idle.noteSound(now: 10.5, duration: 0.03)  // a click during it
        XCTAssertEqual(idle.quietAt, 13, accuracy: 0.0001)
        idle.noteSound(now: 20, duration: 0)       // warm-up only
        XCTAssertEqual(idle.quietAt, 20, accuracy: 0.0001)
        XCTAssertEqual(idle.pauseIn(now: 20), EngineIdle.idleSeconds, accuracy: 0.0001)
    }

    func testIdleTimeIsAFewSeconds() {
        XCTAssertGreaterThanOrEqual(EngineIdle.idleSeconds, 3)
        XCTAssertLessThanOrEqual(EngineIdle.idleSeconds, 5)
    }

    // MARK: Baked hue variants

    private func solid(_ color: UIColor, size: Int = 4) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { ctx in
            color.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
        }
    }

    /// RGBA of the pixel at (x, y), premultiplied, 0...255.
    private func pixel(_ image: UIImage, _ x: Int = 0, _ y: Int = 0) -> [Int] {
        guard let cg = image.cgImage else { return [] }
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        px.withUnsafeMutableBytes { buf in
            let ctx = CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8,
                                bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
            ctx?.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        let i = (y * cg.width + x) * 4
        return [Int(px[i]), Int(px[i + 1]), Int(px[i + 2]), Int(px[i + 3])]
    }

    func testHueMatrixIsIdentityAtZeroAndKeepsGrey() {
        let m = BugSprites.hueMatrix(degrees: 0)
        let identity: [Double] = [1, 0, 0, 0, 1, 0, 0, 0, 1]
        for (a, b) in zip(m, identity) { XCTAssertEqual(a, b, accuracy: 0.0001) }
        // every row sums to 1 at any angle: a grey pixel stays the same grey
        for deg in [30.0, 120, -75, 180] {
            let k = BugSprites.hueMatrix(degrees: deg)
            for row in 0..<3 { XCTAssertEqual(k[row * 3] + k[row * 3 + 1] + k[row * 3 + 2], 1, accuracy: 0.002, "\(deg)") }
        }
    }

    func testHueRotatedTurnsRedTowardsGreenAndKeepsAlpha() throws {
        let red = solid(UIColor(red: 1, green: 0, blue: 0, alpha: 1))
        let turned = try XCTUnwrap(BugSprites.hueRotated(red, degrees: 120))
        let p = pixel(turned)
        XCTAssertEqual(p.count, 4)
        XCTAssertGreaterThan(p[1], p[0], "green leads after a 120 degree turn")
        XCTAssertGreaterThan(p[1], p[2])
        XCTAssertEqual(p[3], 255, "alpha untouched")
        XCTAssertEqual(turned.size, red.size)

        let same = try XCTUnwrap(BugSprites.hueRotated(red, degrees: 0))
        let q = pixel(same)
        XCTAssertEqual(q[0], 255, accuracy: 2)
        XCTAssertEqual(q[1], 0, accuracy: 2)
        XCTAssertEqual(q[2], 0, accuracy: 2)
    }

    func testHueRotatedLeavesTransparentPixelsEmpty() throws {
        let clear = solid(UIColor(red: 1, green: 0, blue: 0, alpha: 0))
        let turned = try XCTUnwrap(BugSprites.hueRotated(clear, degrees: 90))
        XCTAssertEqual(pixel(turned), [0, 0, 0, 0])
        // premultiplied: no channel above alpha
        let half = solid(UIColor(red: 1, green: 0.2, blue: 0, alpha: 0.5))
        let p = pixel(try XCTUnwrap(BugSprites.hueRotated(half, degrees: 200)))
        XCTAssertLessThanOrEqual(p[0], p[3])
        XCTAssertLessThanOrEqual(p[1], p[3])
        XCTAssertLessThanOrEqual(p[2], p[3])
    }

    func testHueCacheKeyIsSpeciesPoseAndWholeDegrees() {
        XCTAssertEqual(BugSprites.hueKey(.degrees(0.3)), 0)
        XCTAssertEqual(BugSprites.hueKey(.degrees(359.6)), 0)
        XCTAssertEqual(BugSprites.hueKey(.degrees(270)), -90)
        XCTAssertEqual(BugSprites.hueKey(.degrees(-190)), 170)
        XCTAssertEqual(BugSprites.tintedCacheKey(id: "ant", pose: "run_0", hue: .degrees(41.6)), "ant_run_0@42")
        XCTAssertNotEqual(BugSprites.tintedCacheKey(id: "ant", pose: "master", hue: .degrees(42)),
                          BugSprites.tintedCacheKey(id: "bee", pose: "master", hue: .degrees(42)))
        XCTAssertLessThanOrEqual(BugSprites.tintedCostLimit, 16 * 1_024 * 1_024, "the cache is bounded")
        XCTAssertGreaterThan(BugSprites.tintedCountLimit, 30, "room for every visitor look of a hall")
    }

    func testVisitorLooksBakeFromTheBundledSprites() throws {
        try XCTSkipUnless(BugSprites.has("ant"), "sprites are not in the test bundle")
        for i in 0..<8 {
            let (art, species) = VisitorModel.art(i)
            guard BugSprites.has(species.rawValue) else { continue }
            let hue = BugSprites.hueShift(species: species, art: art)
            XCTAssertNotNil(BugSprites.tintedImage(species.rawValue, pose: "master", hue: hue), "visitor \(i)")
            XCTAssertNotNil(BugSprites.tintedImage(species.rawValue, pose: "run_0", hue: hue), "visitor \(i) walking")
        }
        XCTAssertNil(BugSprites.tintedImage("no_such_bug", pose: "master", hue: .degrees(40)))
        // dropping the cache (memory warning) loses nothing: the frame is made again
        BugSprites.dropTinted()
        XCTAssertNotNil(BugSprites.tintedImage("ant", pose: "master", hue: .degrees(40)))
    }

    // MARK: Fewer effects + juice_v11

    func testLessEffectsIsSavedAndOffInOldSaves() throws {
        XCTAssertFalse(PlayerSettings().lessEffects)
        let old = #"{"settings":{"soundOn":false,"colorBlindMode":true}}"#
        let s = try JSONDecoder().decode(PlayerState.self, from: Data(old.utf8))
        XCTAssertFalse(s.settings.lessEffects, "a 1.1.0 save has no such field")
        XCTAssertTrue(s.settings.colorBlindMode)

        var settings = PlayerSettings()
        settings.lessEffects = true
        let back = try JSONDecoder().decode(PlayerSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertTrue(back.lessEffects)
        XCTAssertEqual(back, settings)
    }

    func testLessEffectsPausesDecorLikeAHotDevice() {
        XCTAssertFalse(Perf.decorOff(hot: false, lessEffects: false))
        XCTAssertTrue(Perf.decorOff(hot: true, lessEffects: false))
        XCTAssertTrue(Perf.decorOff(hot: false, lessEffects: true))
    }

    func testJuiceSwitch() {
        let rc = RemoteConfigService(useFirebase: false)
        XCTAssertTrue(rc.bool(.juiceV11), "juice_v11 is on by default")
        XCTAssertEqual(RCKey.juiceV11.fallback, "true")
        XCTAssertTrue(LiveJuice.allowed(remote: true, lessEffects: false))
        XCTAssertFalse(LiveJuice.allowed(remote: false, lessEffects: false), "RC kill switch")
        XCTAssertFalse(LiveJuice.allowed(remote: true, lessEffects: true), "Settings: fewer effects")
    }

    // MARK: Cosmetics without art

    func testCosmeticsWithoutArtAreNotSold() {
        for c in SkinCatalog.cosmetics where c.kind == .frame || c.kind == .pedestal {
            let own = ShowcaseArt.hasOwnArt(id: c.id, kind: c.kind)
            XCTAssertEqual(SkinCatalog.saleBlocked(c), c.sellable && !own, c.id)
        }
        let golden = SkinCatalog.cosmetic("frame_golden_family")
        XCTAssertNotNil(golden)
        if let golden { XCTAssertFalse(SkinCatalog.saleBlocked(golden), "a gift of the photo pack, never blocked") }

        let store = SaveStore(fileURL: nil, cloudSync: false)
        let rc = RemoteConfigService(useFirebase: false)
        Analytics.isEnabled = false
        Analytics.stateProvider = { store.state }
        let economy = Economy(store: store, rc: rc)
        let showcase = Showcase(store: store, rc: rc, economy: economy)
        showcase.nowOverride = showcase.launchDate.addingTimeInterval(3 * 365 * 86_400)   // every month released
        let onSale = showcase.items.filter { $0.kind == .frame || $0.kind == .pedestal }
        if UIKitArt.has("sc_faberge") {
            XCTAssertTrue(onSale.contains { $0.id.contains("faberge") }, "a painted frame stays on sale")
        }
        for item in onSale {
            XCTAssertTrue(ShowcaseArt.hasOwnArt(id: item.id, kind: item.kind), "\(item.id) is sold without painted art")
        }
        for id in MuseumFame.frameIds {
            XCTAssertTrue(ShowcaseArt.hasOwnArt(id: id, kind: .frame), "\(id) is a fame prize without painted art")
        }
    }

    func testArtFileNamesOfPendingCosmetics() {
        XCTAssertEqual(ShowcaseArt.frameArtName("frame_stained"), "sc_stained")
        XCTAssertEqual(ShowcaseArt.frameArtName("frame_vine"), "sc_vine")
        XCTAssertEqual(ShowcaseArt.frameArtName("frame_golden_family"), "sc_golden_family")
        XCTAssertEqual(ShowcaseArt.pedestalArtName("pedestal_musicbox"), "sc_musicbox")
        XCTAssertEqual(ShowcaseArt.pedestalArtName("pedestal_cloud"), "sc_cloud")
        XCTAssertNil(ShowcaseArt.frameArtName("frame_unknown"))
        // every frame / pedestal of the catalog has a file name to wait for
        for c in SkinCatalog.cosmetics {
            if c.kind == .frame { XCTAssertNotNil(ShowcaseArt.frameArtName(c.id), c.id) }
            if c.kind == .pedestal { XCTAssertNotNil(ShowcaseArt.pedestalArtName(c.id), c.id) }
        }
    }

    func testGoldenFamilyIsShownInAPaintedFrame() throws {
        try XCTSkipUnless(UIKitArt.has("sc_golden_family") || UIKitArt.has(ShowcaseArt.goldStandIn),
                          "UI art is not in the test bundle")
        let art = try XCTUnwrap(ShowcaseArt.frame("frame_golden_family"), "never the code-drawn frame")
        XCTAssertTrue(art.name == "sc_golden_family" || art.name == ShowcaseArt.goldStandIn)
        XCTAssertGreaterThan(art.opening.width, 0.3)
        XCTAssertGreaterThan(art.opening.height, 0.3)
        XCTAssertLessThanOrEqual(art.opening.maxX, 1.01)
        XCTAssertLessThanOrEqual(art.opening.maxY, 1.01)
        XCTAssertNil(ShowcaseArt.frame(nil))
    }

    func testOpeningOfAFramePNGIsMeasured() throws {
        // 100 x 100: an opaque frame around a transparent opening x 20..<80, y 30..<70
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100), format: format).image { ctx in
            UIColor.brown.setFill()
            ctx.fill(CGRect(x: 5, y: 5, width: 90, height: 90))
            ctx.cgContext.clear(CGRect(x: 20, y: 30, width: 60, height: 40))
        }
        let hole = try XCTUnwrap(ShowcaseArt.centreHole(of: try XCTUnwrap(image.cgImage)))
        XCTAssertEqual(hole.minX, 0.20, accuracy: 0.011)
        XCTAssertEqual(hole.minY, 0.30, accuracy: 0.011)
        XCTAssertEqual(hole.width, 0.60, accuracy: 0.011)
        XCTAssertEqual(hole.height, 0.40, accuracy: 0.011)

        // a picture with an opaque centre, or with nothing around the centre, is not a frame
        let full = solid(.brown, size: 20)
        XCTAssertNil(ShowcaseArt.centreHole(of: try XCTUnwrap(full.cgImage)))
        let empty = solid(UIColor(white: 0, alpha: 0), size: 20)
        XCTAssertNil(ShowcaseArt.centreHole(of: try XCTUnwrap(empty.cgImage)))
    }

    func testFramesWithArtHaveAnOpening() {
        for id in ["frame_faberge", "frame_cherubs", "frame_aurora", "frame_stained", "frame_vine"] {
            guard let name = ShowcaseArt.frameArtName(id), UIKitArt.has(name) else { continue }
            let art = ShowcaseArt.frame(id)
            XCTAssertNotNil(art, "\(id): the PNG is bundled, so the frame must be painted")
            XCTAssertEqual(art?.name, name)
        }
    }

    // MARK: Small pure helpers

    func testGlintBrightness() {
        XCTAssertEqual(PaintedGlint.brightness(nil, sweep: 0.9), 0, "invisible between twinkles")
        XCTAssertEqual(PaintedGlint.brightness(0, sweep: 0.9), 0, accuracy: 0.0001)
        XCTAssertEqual(PaintedGlint.brightness(0.45, sweep: 0.9), 1, accuracy: 0.0001)
        XCTAssertEqual(PaintedGlint.brightness(0.9, sweep: 0.9), 0, accuracy: 0.0001)
        XCTAssertEqual(PaintedGlint.brightness(2, sweep: 0.9), 0)
    }

    func testWinChestProgress() {
        let p = WinChestStrip.progress(level: 7, every: 10)
        XCTAssertEqual(p?.done, 7)
        XCTAssertEqual(p?.left, 3)
        XCTAssertEqual(WinChestStrip.progress(level: 11, every: 10)?.left, 9)
        XCTAssertEqual(WinChestStrip.progress(level: 19, every: 10)?.left, 1)
        XCTAssertNil(WinChestStrip.progress(level: 10, every: 10), "the chest itself was just opened")
        XCTAssertNil(WinChestStrip.progress(level: 5, every: 1))
        XCTAssertNil(WinChestStrip.progress(level: 0, every: 10))
    }

    func testFailScreenHasOneLeadButton() {
        XCTAssertTrue(FailView.coinsLead(near: true, hasCoinsPrice: true, freeGift: false))
        XCTAssertFalse(FailView.coinsLead(near: false, hasCoinsPrice: true, freeGift: false), "not a near miss")
        XCTAssertFalse(FailView.coinsLead(near: true, hasCoinsPrice: false, freeGift: false), "no coin price: the IAP leads")
        XCTAssertFalse(FailView.coinsLead(near: true, hasCoinsPrice: true, freeGift: true), "the free gift is the offer")
    }

    func testIdleTimerRestartsWhenTheAppComesBack() {
        let playing = IdleKey(touch: 3, moves: 5, animating: false, playing: true, hint: false, blocked: false, active: true)
        let background = IdleKey(touch: 3, moves: 5, animating: false, playing: true, hint: false, blocked: false, active: false)
        XCTAssertNotEqual(playing, background, "leaving for the background cancels the sleeping idle task")
        XCTAssertEqual(playing, IdleKey(touch: 3, moves: 5, animating: false, playing: true, hint: false, blocked: false,
                                        active: true))
    }

    func testShortSeriesNotEndlessLoops() {
        XCTAssertEqual(SmallGroupPulse.halfBeats % 2, 1, "an odd count ends on the lit rest state")
        XCTAssertLessThanOrEqual(SmallGroupPulse.halfBeats, 7)
        XCTAssertLessThanOrEqual(MechanicIntroView.demoLoops, 3)
        XCTAssertEqual(ExitWatch.sampleInterval, 5)
        XCTAssertGreaterThan(LegendaryFrameOverlay.stillTime, 0)
    }
}
