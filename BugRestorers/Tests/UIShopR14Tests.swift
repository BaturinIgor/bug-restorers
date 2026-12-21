//
//  UIShopR14Tests.swift
//  BugRestorersTests
//
//  Round 14, workstream "uishop": the small pieces of layout logic behind the VIP plan cards, the achievements
//  grid, the album cards, the level-start rule bubble, the 501+ mechanic pairs and the skin preview.
//

import XCTest
@testable import BugRestorers

@MainActor
final class UIShopR14Tests: XCTestCase {

    // MARK: VIP plan price

    func testPricePartsSplitAmountAndPeriod() {
        let year = VIPView.priceParts("$49.99 / year")
        XCTAssertEqual(year.amount, "$49.99")
        XCTAssertEqual(year.period, "/ year")
        let ru = VIPView.priceParts("4 990,00 ₽ / год")
        XCTAssertEqual(ru.amount, "4 990,00 ₽")
        XCTAssertEqual(ru.period, "/ год")
        // No separator: the line stays whole (nothing is lost).
        let bare = VIPView.priceParts("$4.99")
        XCTAssertEqual(bare.amount, "$4.99")
        XCTAssertNil(bare.period)
        XCTAssertEqual(VIPView.priceParts(" / ").amount, " / ")
    }

    // MARK: Achievements grid

    func testAchievementRowsNeverLeaveALoneTile() {
        XCTAssertEqual(AchievementGridLayout.rowSizes(count: 0, columns: 3), [])
        XCTAssertEqual(AchievementGridLayout.rowSizes(count: 1, columns: 3), [1])
        XCTAssertEqual(AchievementGridLayout.rowSizes(count: 3, columns: 3), [3])
        XCTAssertEqual(AchievementGridLayout.rowSizes(count: 4, columns: 3), [2, 2])
        XCTAssertEqual(AchievementGridLayout.rowSizes(count: 5, columns: 3), [3, 2])
        XCTAssertEqual(AchievementGridLayout.rowSizes(count: 6, columns: 3), [3, 3])
        XCTAssertEqual(AchievementGridLayout.rowSizes(count: 7, columns: 3), [3, 2, 2])
        XCTAssertEqual(AchievementGridLayout.rowSizes(count: 9, columns: 3), [3, 3, 3])
        XCTAssertEqual(AchievementGridLayout.rowSizes(count: 10, columns: 3), [3, 3, 2, 2])
        for n in 0...40 {
            let rows = AchievementGridLayout.rowSizes(count: n, columns: 3)
            XCTAssertEqual(rows.reduce(0, +), n, "tiles lost for \(n)")
            XCTAssertFalse(rows.contains { $0 > 3 || $0 < 1 }, "bad row for \(n)")
            if n > 1 { XCTAssertNotEqual(rows.last, 1, "lone tile for \(n)") }
        }
        // Every category of the game fits the rule.
        for c in AchievementCategory.allCases {
            let rows = AchievementGridLayout.rowSizes(count: c.achievements.count, columns: 3)
            XCTAssertEqual(rows.reduce(0, +), c.achievements.count)
        }
    }

    // MARK: Text helpers

    func testReadableLinesBreakOnSoftHyphen() {
        XCTAssertFalse(ReadableLines.breakable("Meesterrestaurateur"))
        XCTAssertTrue(ReadableLines.breakable("Meester\u{00AD}restaurateur"))
        XCTAssertTrue(ReadableLines.breakable("Большая галерея"))
        XCTAssertTrue(ReadableLines.breakable("Мастер-реставратор"))
    }

    func testAlbumCardNameNeedsTwelvePoints() {
        // The name font is width * 0.105: it is drawn only from the width where that is 12 pt.
        XCTAssertFalse(CardView.showsName(width: 83))
        XCTAssertFalse(CardView.showsName(width: 100))
        XCTAssertTrue(CardView.showsName(width: 160))
        XCTAssertTrue(CardView.showsName(width: 220))
        XCTAssertGreaterThanOrEqual(CardView.nameMinWidth * 0.105, 12)
    }

    // MARK: Level start

    func testRuleBubbleTailPointsAtTheTappedTile() {
        // 4 tiles of 70 pt with 6 pt gaps, centred in 283 pt (iPhone SE popup): row = 298 > 283, tiles shrink.
        let w: CGFloat = 283
        let tile = (w - 18) / 4
        XCTAssertEqual(LevelStartSquadRow.tileCenterX(index: 0, count: 4, width: w), tile / 2, accuracy: 0.01)
        XCTAssertEqual(LevelStartSquadRow.tileCenterX(index: 3, count: 4, width: w), w - tile / 2, accuracy: 0.01)
        // Wide popup (iPad): tiles keep 70 pt and the row is centred.
        let wide: CGFloat = 460
        let x1 = LevelStartSquadRow.tileCenterX(index: 1, count: 3, width: wide)
        XCTAssertEqual(x1, wide / 2, accuracy: 0.01)
        let x0 = LevelStartSquadRow.tileCenterX(index: 0, count: 3, width: wide)
        XCTAssertEqual(x1 - x0, 76, accuracy: 0.01)
        // Right-to-left languages: the row runs from the right.
        XCTAssertEqual(LevelStartSquadRow.tileCenterX(index: 0, count: 3, width: wide, mirrored: true), wide - x0, accuracy: 0.01)
        // One bug: under the middle.
        XCTAssertEqual(LevelStartSquadRow.tileCenterX(index: 0, count: 1, width: 300), 150, accuracy: 0.01)
    }

    // MARK: Mechanic pairs (levels 501+)

    func testEveryPairBlockHasATitleAndATutorialLine() {
        let pairs = Generator.newMechanic.filter { $0.value.contains("+") }
        // The catalog is read from the host app's bundle; texts are checked only where it is there.
        let catalogLoaded = L("pause.title") != "pause.title"
        XCTAssertEqual(pairs.count, 10)
        XCTAssertEqual(Set(pairs.values), Set(MechanicPair.all))
        for (level, mechanic) in pairs {
            XCTAssertGreaterThanOrEqual(level, 501)
            let names = MechanicPair.nameKeys(mechanic)
            XCTAssertNotNil(names, mechanic)
            let key = MechanicPair.tutorialKey(mechanic)
            XCTAssertNotNil(key, mechanic)
            guard let names, let key else { continue }
            XCTAssertTrue(key.hasPrefix("tut.pair."), key)
            for k in [names.0, names.1, key, "level.new_pair"] where catalogLoaded {
                XCTAssertNotEqual(L(k), k, "no text for \(k)")
                XCTAssertFalse(L(k).isEmpty, k)
            }
        }
    }

    func testSingleMechanicsAreNotPairs() {
        XCTAssertNil(MechanicPair.parts(nil))
        XCTAssertNil(MechanicPair.parts("lock"))
        XCTAssertNil(MechanicPair.parts("lock+lock"))
        XCTAssertNil(MechanicPair.parts("lock+ant"))
        XCTAssertNil(MechanicPair.parts("lock+arrow+mold"))
        XCTAssertNil(MechanicPair.tutorialKey("ladybug"))
        XCTAssertEqual(MechanicPair.tutorialKey("lock+arrow"), "tut.pair.lock_arrow")
        XCTAssertEqual(MechanicPair.parts("resin+mold")?.first, "resin")
        XCTAssertEqual(MechanicPair.parts("resin+mold")?.second, "mold")
    }

    // MARK: Skin preview on real tiles

    func testSkinPreviewSceneIsARealMove() {
        XCTAssertEqual(SkinPreviewScene.grime.count, SkinPreviewScene.side * SkinPreviewScene.side)
        XCTAssertTrue(SkinPreviewScene.grime.allSatisfy { (0...5).contains($0) })
        for species in Species.allCases {
            let scene = SkinPreviewScene(species: species)
            XCTAssertEqual(scene.before.grimeLeft, 25)
            XCTAssertEqual(scene.outcome.eaten.first, SkinPreviewScene.tap, "\(species)")
            XCTAssertFalse(scene.outcome.cleared.isEmpty, "\(species)")
            XCTAssertEqual(scene.after.grimeLeft, 25 - scene.outcome.cleared.count, "\(species)")
            // The eaten cells are exactly what the game's rules give for this species.
            XCTAssertEqual(scene.outcome.eaten, Rules.cellsToEat(board: scene.before, species: species, at: SkinPreviewScene.tap))
        }
        // The 3x3 block in the middle: the ant takes its row, the longhorn its column, the bee both diagonals,
        // the scarab the cross, the caterpillar the whole block, the ladybug one cell.
        XCTAssertEqual(Set(SkinPreviewScene(species: .ant).outcome.eaten), [Pos(2, 1), Pos(2, 2), Pos(2, 3)])
        XCTAssertEqual(Set(SkinPreviewScene(species: .longhorn).outcome.eaten), [Pos(1, 2), Pos(2, 2), Pos(3, 2)])
        XCTAssertEqual(SkinPreviewScene(species: .bee).outcome.eaten.count, 5)
        XCTAssertEqual(SkinPreviewScene(species: .scarab).outcome.eaten.count, 5)
        XCTAssertEqual(SkinPreviewScene(species: .caterpillar).outcome.eaten.count, 9)
        XCTAssertEqual(SkinPreviewScene(species: .ladybug).outcome.eaten.count, 1)
    }

    func testSkinPreviewPixelsComeFromThePainting() {
        XCTAssertTrue(SkinPreviewScene.pixels(of: nil).isEmpty)
        guard let painting = PaintingStore.shared.paintings.first else { return }
        let px = SkinPreviewScene.pixels(of: painting)
        XCTAssertEqual(px.count, 25)
        let cx = min(painting.width - 1, Int(0.5 * CGFloat(painting.width)))
        let cy = min(painting.height - 1, Int(0.5 * CGFloat(painting.height)))
        XCTAssertEqual(px[12], painting.color(x: cx, y: cy))
    }

    func testSkinPreviewPlaysAFiniteSeries() {
        XCTAssertGreaterThanOrEqual(SkinPreviewField.plays, 1)
        XCTAssertLessThanOrEqual(SkinPreviewField.plays, 5)
        XCTAssertGreaterThan(SkinPreviewField.gap, 0)
    }
}
