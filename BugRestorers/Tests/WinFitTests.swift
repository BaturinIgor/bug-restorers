//
//  WinFitTests.swift
//  BugRestorersTests
//
//  The win screen measures its own content and sizes the painting from that measurement (`WinFit`), so the
//  rules must settle: a rule that keeps changing its mind lays the screen out again without end. That is what
//  happened on 393x852 phones (round 14: the screenshot test never came back from the first layout of the win
//  screen, 28 700 body evaluations in 150 s; three review rounds had no `win__ru.jpg`).
//  The tests run the measure -> state loop against a stand-in for the layout, on the pixel grids of real
//  devices, and check that it stops, that the content then fits, and that the old rules really did not stop.
//

import XCTest
@testable import BugRestorers

final class WinFitTests: XCTestCase {

    /// Stand-in for the layout of the win content: what it measures for a given painting max height.
    /// The relation is the one read from the CI trace of the stuck capture (content 629.67 / 630.33 for a
    /// painting of 128.47 / 128.8 / 129.13): content = everything else + the image centred on device pixels.
    private struct Screen {
        /// Height of everything in the content but the image.
        var other: CGFloat
        /// Image height at the painting's full width (a wide painting never gets taller).
        var widthLimit: CGFloat
        /// Device pixel in points: 1/3 (@3x) or 1/2 (@2x).
        var pixel: CGFloat
        /// 1 = the image height is snapped as a whole, 2 = from the centre (two halves), 4 = two centred levels.
        var parts: CGFloat

        func measure(maxHeight: CGFloat) -> (content: CGFloat, painting: CGFloat) {
            let image = min(widthLimit, maxHeight)
            let snapped = parts * ((image / parts / pixel).rounded() * pixel)
            return (other + snapped, image + WinFit.paintingFrame)
        }
    }

    private struct Settled {
        var passes: Int
        var painting: CGFloat
        var content: CGFloat
    }

    /// The loop of `WinView`: lay out, measure, store, lay out again while the stored values change.
    /// nil = still changing after `limit` passes.
    private func settle(_ screen: Screen, available: CGFloat, preferred: CGFloat, limit: Int = 12) -> Settled? {
        var content: CGFloat = 0
        var rest: CGFloat = -1
        for pass in 0..<limit {
            let maxHeight = WinFit.paintingMaxHeight(preferred: preferred, available: available, rest: rest)
            let measured = screen.measure(maxHeight: maxHeight)
            var changed = false
            if abs(measured.content - content) > 0.5 { content = measured.content; changed = true }
            let newRest = WinFit.rest(stored: rest, content: measured.content, painting: measured.painting)
            if newRest != rest { rest = newRest; changed = true }
            if !changed { return Settled(passes: pass, painting: maxHeight, content: measured.content) }
        }
        return nil
    }

    /// The rules before round 14: content and painting heights stored separately, each with a 0.5 pt threshold.
    private func settlesWithTheOldRules(_ screen: Screen, available: CGFloat, preferred: CGFloat, limit: Int = 40) -> Bool {
        var content: CGFloat = 0
        var painting: CGFloat = 0
        for _ in 0..<limit {
            let maxHeight: CGFloat = content > 0 && painting > 0
                ? max(56, min(preferred, available - (content - painting) - 12))
                : preferred
            let measured = screen.measure(maxHeight: maxHeight)
            var changed = false
            if abs(measured.content - content) > 0.5 { content = measured.content; changed = true }
            if abs(measured.painting - painting) > 0.5 { painting = measured.painting; changed = true }
            if !changed { return true }
        }
        return false
    }

    // MARK: The stuck capture

    /// iPhone 15 / 16 (393x852: 759 pt between the safe areas), the win of the screenshot fixture:
    /// 630 pt above the buttons, 513 pt of content around the image, preferred image height 151.8 pt.
    private let stuck = Screen(other: 513, widthLimit: 400, pixel: 1.0 / 3.0, parts: 2)

    func testThePhoneCaptureThatNeverSettledSettlesNow() throws {
        XCTAssertFalse(settlesWithTheOldRules(stuck, available: 630, preferred: 151.8),
                       "the stand-in layout must reproduce the endless loop of the old rules, or it tests nothing")
        let end = try XCTUnwrap(settle(stuck, available: 630, preferred: 151.8), "the fit rules never settle")
        XCTAssertLessThanOrEqual(end.passes, 3)
        XCTAssertEqual(end.painting, 116, "630 - 501 (first measurement) - 12, in whole points")
        XCTAssertLessThanOrEqual(end.content, 630)
        XCTAssertEqual(WinFit.scale(available: 630, content: end.content), 1)
    }

    // MARK: Every screen, every pixel grid

    func testTheFitSettlesOnEveryScreenHeightAndPixelGrid() {
        var cases = 0
        var oldRulesStuck = 0
        var problems: [String] = []
        for pixel in [1.0 / 3.0, 1.0 / 2.0] as [CGFloat] {
            for parts in [1, 2, 4] as [CGFloat] {
                // SE, iPhone 15/16, Pro Max, iPad: height between the safe areas
                for height in [647, 759, 860, 1_156] as [CGFloat] {
                    for share in [0.15, 0.2] as [CGFloat] {
                        // "Next" alone / with the replay row / with the surprise chest too
                        for buttons in [61, 121, 191] as [CGFloat] {
                            let available = max(120, height - 68 - buttons)
                            let preferred = height * share
                            for widthLimit in [90, 163.7, 400] as [CGFloat] {
                                var other: CGFloat = 380
                                while other < 640 {
                                    defer { other += 0.37 }
                                    cases += 1
                                    let screen = Screen(other: other, widthLimit: widthLimit, pixel: pixel, parts: parts)
                                    if !settlesWithTheOldRules(screen, available: available, preferred: preferred) { oldRulesStuck += 1 }
                                    func what() -> String {
                                        "height \(height) share \(share) buttons \(buttons) other \(other) width limit \(widthLimit) pixel \(pixel) parts \(parts)"
                                    }
                                    guard let end = settle(screen, available: available, preferred: preferred) else {
                                        if problems.count < 5 { problems.append("never settles: \(what())") }
                                        continue
                                    }
                                    var wrong: String?
                                    if end.passes > 3 {
                                        wrong = "\(end.passes) passes"
                                    } else if end.painting < WinFit.minPainting || end.painting > max(WinFit.minPainting, preferred) {
                                        wrong = "painting \(end.painting) outside \(WinFit.minPainting)...\(preferred)"
                                    } else if end.painting > WinFit.minPainting, end.content > available + WinFit.restTolerance {
                                        // while the painting can still shrink, the content must fit (up to the tolerance)
                                        wrong = "content \(end.content) over \(available)"
                                    } else if end.painting > WinFit.minPainting, WinFit.scale(available: available, content: end.content) != 1 {
                                        wrong = "scaled although the painting could shrink"
                                    }
                                    if let wrong, problems.count < 5 { problems.append("\(wrong): \(what())") }
                                }
                            }
                        }
                    }
                }
            }
        }
        XCTAssertEqual(problems, [], "of \(cases) cases")
        XCTAssertGreaterThan(cases, 100_000)
        // The old rules got stuck on about 2.6% of these: the sweep must be able to see such a loop.
        XCTAssertGreaterThan(oldRulesStuck, cases / 200, "the stand-in layout no longer reproduces the old endless loop")
    }

    // MARK: The rules one by one

    func testThePaintingKeepsItsPreferredHeightWhileThereIsRoom() {
        XCTAssertEqual(WinFit.paintingMaxHeight(preferred: 151.8, available: 700, rest: -1), 151.8, "nothing measured yet")
        XCTAssertEqual(WinFit.paintingMaxHeight(preferred: 151.8, available: 700, rest: 500), 151.8)
        XCTAssertEqual(WinFit.paintingMaxHeight(preferred: 151.8, available: 663.9, rest: 500), 151, "whole points when it shrinks")
        XCTAssertEqual(WinFit.paintingMaxHeight(preferred: 151.8, available: 630, rest: 501.2), 116)
    }

    func testThePaintingNeverGoesBelowItsMinimum() {
        XCTAssertEqual(WinFit.paintingMaxHeight(preferred: 151.8, available: 560, rest: 500), WinFit.minPainting)
        XCTAssertEqual(WinFit.paintingMaxHeight(preferred: 151.8, available: 120, rest: 500), WinFit.minPainting)
        XCTAssertEqual(WinFit.paintingMaxHeight(preferred: 40, available: 700, rest: 500), WinFit.minPainting)
    }

    func testTheRestIgnoresPixelNoiseAndFollowsRealChanges() {
        XCTAssertEqual(WinFit.rest(stored: -1, content: 665, painting: 163.8), 501.2, accuracy: 0.0001, "the first measurement is taken")
        // the two measurements of the stuck capture: one pixel apart
        XCTAssertEqual(WinFit.rest(stored: 501.2, content: 629.6666666666666, painting: 128.8), 501.2)
        XCTAssertEqual(WinFit.rest(stored: 501.2, content: 630.3333333333333, painting: 129.13333333333338), 501.2)
        // a reward row appeared / disappeared
        XCTAssertEqual(WinFit.rest(stored: 501.2, content: 700, painting: 128.8), 571.2, accuracy: 0.0001)
        XCTAssertEqual(WinFit.rest(stored: 571.2, content: 629.8, painting: 128.8), 501, accuracy: 0.0001)
    }

    func testTheScaleOnlyShrinksContentThatReallyDoesNotFit() {
        XCTAssertEqual(WinFit.scale(available: 630, content: 0), 1, "nothing measured yet")
        XCTAssertEqual(WinFit.scale(available: 630, content: 600), 1)
        XCTAssertEqual(WinFit.scale(available: 630, content: 630), 1)
        XCTAssertEqual(WinFit.scale(available: 630, content: 632), 1, "two points go into the gap above the buttons")
        XCTAssertEqual(WinFit.scale(available: 630, content: 700), 0.9, accuracy: 0.0001)
        XCTAssertEqual(WinFit.scale(available: 300, content: 900), 0.5, "never below half size")
        XCTAssertEqual(WinFit.scale(available: 0, content: 600), 1)
    }
}
