//
//  NumberFormatTests.swift
//  BugRestorersTests
//
//  One number format for the whole app (audit 5.1): full amounts grouped by the app language,
//  HUD compact ("20K", "1.2M") only above 9,999, the same rule for coins and gems.
//

import XCTest
@testable import BugRestorers

@MainActor
final class NumberFormatTests: XCTestCase {
    private let ru = Locale(identifier: "ru")
    private let en = Locale(identifier: "en")
    private let de = Locale(identifier: "de")
    private let nnbsp = "\u{202F}"

    func testGroupedRussianUsesNarrowNoBreakSpace() {
        XCTAssertEqual(CoinLabel.grouped(2_000, locale: ru), "2\(nnbsp)000")
        XCTAssertEqual(CoinLabel.grouped(1_234_567, locale: ru), "1\(nnbsp)234\(nnbsp)567")
        XCTAssertEqual(CoinLabel.grouped(980, locale: ru), "980")
        XCTAssertFalse(CoinLabel.grouped(2_010, locale: ru).contains(","), "no English comma in Russian")
    }

    func testGroupedEnglishAndGerman() {
        XCTAssertEqual(CoinLabel.grouped(2_000, locale: en), "2,000")
        XCTAssertEqual(CoinLabel.grouped(2_010, locale: en), "2,010")
        XCTAssertEqual(CoinLabel.grouped(2_000, locale: de), "2.000")
        XCTAssertEqual(CoinLabel.grouped(123_456, locale: de), "123.456")
        XCTAssertEqual(CoinLabel.grouped(0, locale: en), "0")
    }

    func testCompactBelowTenThousandIsTheFullAmount() {
        XCTAssertEqual(CoinLabel.compact(9_999, locale: en), "9,999")
        XCTAssertEqual(CoinLabel.compact(9_999, locale: de), "9.999")
        XCTAssertEqual(CoinLabel.compact(9_999, locale: ru), "9\(nnbsp)999")
        XCTAssertEqual(CoinLabel.compact(2_010, locale: en), CoinLabel.grouped(2_010, locale: en))
    }

    func testCompactThousandsHaveNoFraction() {
        for loc in [ru, en, de] {
            XCTAssertEqual(CoinLabel.compact(10_000, locale: loc), "10K")
            XCTAssertEqual(CoinLabel.compact(20_049, locale: loc), "20K", "never 20.0K / 20,0K")
            XCTAssertEqual(CoinLabel.compact(123_999, locale: loc), "123K", "floor: never more than the balance")
            XCTAssertEqual(CoinLabel.compact(999_999, locale: loc), "999K")
        }
    }

    func testCompactMillionsUseTheLanguageDecimalSeparator() {
        XCTAssertEqual(CoinLabel.compact(1_234_567, locale: en), "1.2M")
        XCTAssertEqual(CoinLabel.compact(1_234_567, locale: de), "1,2M")
        XCTAssertEqual(CoinLabel.compact(1_234_567, locale: ru), "1,2M")
        XCTAssertEqual(CoinLabel.compact(2_000_000, locale: en), "2M")
        XCTAssertEqual(CoinLabel.compact(2_099_999, locale: de), "2M")
    }

    func testRewardIconResolvesPaintedArtForEveryKind() {
        // The resolver always has a painted candidate list (SF Symbol only when no PNG ships).
        for id in ["coins", "gems", "lives", "unlimited", "booster_random", "stars", "tokens", "card", "skin",
                   "joker", "photo", "frame", "decor", "chest", "seal", "pack_gold", "booster_net"] {
            XCTAssertFalse(RewardIcon.candidates(for: id).isEmpty, id)
        }
        XCTAssertEqual(RewardIcon.candidates(for: "frame").first, "it_frame_gold")
        XCTAssertNotEqual(RewardIcon.candidates(for: "frame").first, "photo.artframe")
    }
}
