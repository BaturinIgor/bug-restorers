//
//  RewardFlightTests.swift
//  BugRestorersTests
//
//  Logic of the reward flight into the HUD (UI/LiveJuice.swift `RewardFlight`), without UI, router or timers:
//  a `RewardFlight.TestEnv` stands in for the app (where the player is, a manual clock for the main queue).
//  Covered: grants of one tick fly as one batch per currency; the amount is held back from the counter until its
//  sprites land; what does not fly; the cover counter (sheets over the HUD); grants while the app is inactive
//  wait and fly on return; going to the background drops everything and makes old timers harmless.
//

import XCTest
@testable import BugRestorers

@MainActor
final class RewardFlightTests: XCTestCase {
    private var env: RewardFlight.TestEnv!
    private var flight: RewardFlight!

    /// Seconds from the flush to the take-off (`RewardFlight.launch` lead).
    private let lead = 0.2

    override func setUp() async throws {
        try await super.setUp()
        env = RewardFlight.TestEnv()
        flight = RewardFlight(testEnv: env)
        flight.register(.coins, frame: CGRect(x: 200, y: 60, width: 90, height: 32), size: 20, token: UUID())
        flight.register(.gems, frame: CGRect(x: 300, y: 60, width: 80, height: 32), size: 20, token: UUID())
    }

    override func tearDown() async throws {
        flight = nil
        env = nil
        try await super.tearDown()
    }

    private func held(_ c: HUDCurrency) -> Int { flight.held[c] ?? 0 }
    private func hops(_ c: HUDCurrency) -> Int { flight.hops[c] ?? 0 }
    /// Time from the flush until the last sprite of a flight of `amount` has landed.
    private func landingTime(_ amount: Int) -> Double {
        lead + FlyingSprites.landing(RewardFlight.spriteCount(amount) - 1)
    }

    // MARK: Batches

    func testGrantsOfOneTickFlyAsOneFlightPerCurrency() {
        // a chest: coins, bonus coins and gems granted in the same run-loop tick
        flight.earned(.coins, 30, source: .chest)
        flight.earned(.coins, 20, source: .chest)
        flight.earned(.gems, 5, source: .chest)

        // held at once: the counter never shows the new balance before the flight starts
        XCTAssertEqual(held(.coins), 50)
        XCTAssertEqual(held(.gems), 5)
        XCTAssertEqual(flight.shown(.coins, balance: 1_050), 1_000)
        XCTAssertTrue(flight.flights.isEmpty, "the flight starts on the next tick, with the whole batch")

        env.advance(0)
        XCTAssertEqual(flight.flights.count, 2, "one flight per currency, not one per grant")
        let coins = flight.flights.first { $0.currency == .coins }
        let gems = flight.flights.first { $0.currency == .gems }
        XCTAssertEqual(coins?.count, RewardFlight.spriteCount(50))
        XCTAssertEqual(gems?.count, RewardFlight.spriteCount(5))
        XCTAssertEqual(flight.ghosts, [.coins, .gems])
        XCTAssertEqual(held(.coins), 50, "still held while the sprites are in the air")
    }

    func testGrantsOfLaterTicksAreSeparateFlights() {
        flight.earned(.coins, 30, source: .daily)
        env.advance(0)
        flight.earned(.coins, 40, source: .daily)
        env.advance(0)
        XCTAssertEqual(flight.flights.count, 2)
        XCTAssertEqual(held(.coins), 70)
        env.advance(10)
        XCTAssertEqual(held(.coins), 0)
        XCTAssertTrue(flight.flights.isEmpty)
    }

    func testHeldAmountIsReleasedInChunksAsSpritesLandAndEndsAtZero() {
        let amount = 137
        flight.earned(.coins, amount, source: .event)
        env.advance(0)
        let n = RewardFlight.spriteCount(amount)
        XCTAssertEqual(n, 7)

        var last = held(.coins)
        XCTAssertEqual(last, amount)
        env.advance(lead + FlyingSprites.landing(0) - 0.01)
        XCTAssertEqual(held(.coins), amount, "nothing lands before the first sprite arrives")
        XCTAssertEqual(hops(.coins), 0)

        for j in 0..<n {
            env.advance(lead + FlyingSprites.landing(j) + 0.001 - env.time)
            let now = held(.coins)
            XCTAssertLessThan(now, last, "sprite \(j) releases its share")
            XCTAssertEqual(now, amount - amount * (j + 1) / n, "after sprite \(j)")
            XCTAssertEqual(flight.shown(.coins, balance: 5_000 + amount), 5_000 + amount * (j + 1) / n)
            last = now
        }
        XCTAssertEqual(held(.coins), 0, "every coin of the grant reaches the counter")
        XCTAssertGreaterThan(hops(.coins), 0)
        XCTAssertFalse(flight.flights.isEmpty, "the flight is removed a moment after the last landing")

        env.advance(1)
        XCTAssertTrue(flight.flights.isEmpty)
        XCTAssertTrue(flight.ghosts.isEmpty, "the ghost counter leaves after the flight")
        XCTAssertEqual(flight.shown(.coins, balance: 5_137), 5_137)
    }

    func testSmallAmountsStillLandCompletely() {
        // fewer coins than sprites: the integer shares must still add up to the amount
        for amount in [1, 2, 3, 4, 9] {
            flight.earned(.coins, amount, source: .gift)
            env.advance(0)
            env.advance(landingTime(amount) + 2)
            XCTAssertEqual(held(.coins), 0, "amount \(amount)")
        }
    }

    func testAGhostStaysWhileASecondFlightOfTheSameCurrencyIsStillFlying() {
        flight.earned(.coins, 500, source: .iap)
        env.advance(0)
        let first = landingTime(500)
        env.advance(first - 0.05)
        flight.earned(.coins, 500, source: .iap)
        env.advance(0)
        // the first flight's "remove the ghost" timer fires while the second flight is in the air
        env.advance(1.0)
        XCTAssertTrue(flight.ghosts.contains(.coins), "the counter above the screen must not vanish under a flying batch")
        env.advance(10)
        XCTAssertTrue(flight.ghosts.isEmpty)
        XCTAssertEqual(held(.coins), 0)
    }

    // MARK: What does not fly

    func testOnlyHUDCurrenciesAndFlownSourcesFly() {
        flight.earned(.coins, 50, source: .level)      // the win screen has its own flight
        flight.earned(.coins, 50, source: .start)
        flight.earned(.coins, 50, source: .refund)
        flight.earned(.coins, 5, source: .crumbs)
        flight.earned(.stars, 10, source: .chest)      // not a HUD counter
        flight.earned(.eventTokens, 10, source: .chest)
        flight.earned(.coins, 0, source: .chest)
        flight.earned(.gems, -3, source: .chest)
        env.advance(5)
        XCTAssertEqual(flight.held, [:])
        XCTAssertEqual(flight.hops, [:])
        XCTAssertTrue(flight.flights.isEmpty)
    }

    func testNothingIsHeldWithoutACounterOnScreen() {
        let other = RewardFlight(testEnv: env)   // no HUD registered
        other.earned(.coins, 50, source: .chest)
        env.advance(5)
        XCTAssertEqual(other.held, [:], "no counter to fly into: the balance shows at once")
        XCTAssertTrue(other.flights.isEmpty)
    }

    func testNothingFliesAwayFromHomeOrInSnapshotMode() {
        env.onHome = false
        flight.earned(.coins, 50, source: .chest)
        env.onHome = true
        env.snapshotMode = true
        flight.earned(.gems, 5, source: .chest)
        env.advance(5)
        XCTAssertEqual(flight.held, [:])
        XCTAssertEqual(flight.hops, [:])
        XCTAssertTrue(flight.flights.isEmpty)
    }

    func testReduceMotionOnlyHopsTheCounter() {
        env.reduceMotion = true
        flight.earned(.coins, 50, source: .chest)
        env.advance(5)
        XCTAssertEqual(held(.coins), 0, "the balance shows at once")
        XCTAssertEqual(hops(.coins), 1)
        XCTAssertTrue(flight.flights.isEmpty)
    }

    func testRegistrationKeepsTheNewestCounter() {
        let old = UUID(), new = UUID()
        flight.register(.coins, frame: CGRect(x: 10, y: 10, width: 80, height: 30), size: 18, token: old)
        flight.register(.coins, frame: CGRect(x: 20, y: 20, width: 80, height: 30), size: 18, token: new)
        flight.unregister(.coins, token: old)   // the old top bar disappears after the new one appeared
        XCTAssertEqual(flight.anchors[.coins]?.token, new)
        flight.register(.coins, frame: .zero, size: 18, token: UUID())   // not laid out yet
        XCTAssertEqual(flight.anchors[.coins]?.token, new)
        flight.unregister(.coins, token: new)
        XCTAssertNil(flight.anchors[.coins])
    }

    // MARK: Cover counter

    func testACoverOverTheHUDOnlyHopsTheCounter() {
        flight.coverAppeared()
        flight.earned(.coins, 50, source: .museum)
        env.advance(5)
        XCTAssertEqual(held(.coins), 0)
        XCTAssertEqual(hops(.coins), 1)
        XCTAssertTrue(flight.flights.isEmpty)

        flight.coverDisappeared()
        flight.earned(.coins, 50, source: .museum)
        env.advance(0)
        XCTAssertEqual(flight.flights.count, 1, "flights are back once the cover is gone")
    }

    func testCoverCounterCountsNestedCoversAndNeverGoesBelowZero() {
        flight.coverAppeared()
        flight.coverAppeared()          // a sheet over a full-screen cover
        flight.coverDisappeared()
        flight.earned(.coins, 50, source: .chest)
        env.advance(0)
        XCTAssertTrue(flight.flights.isEmpty, "one cover is still up")

        flight.coverDisappeared()
        flight.coverDisappeared()       // an extra onDisappear (SwiftUI may send it twice)
        flight.coverDisappeared()
        flight.coverAppeared()
        flight.earned(.coins, 50, source: .chest)
        env.advance(0)
        XCTAssertTrue(flight.flights.isEmpty, "extra disappear calls must not leave the counter negative")

        flight.coverDisappeared()
        flight.earned(.coins, 50, source: .chest)
        env.advance(0)
        XCTAssertEqual(flight.flights.count, 1)
    }

    func testAFullScreenOverlayCountsAsACover() {
        env.overlayCovers = true
        flight.earned(.gems, 5, source: .pass)
        env.advance(5)
        XCTAssertEqual(held(.gems), 0)
        XCTAssertEqual(hops(.gems), 1)
        XCTAssertTrue(flight.flights.isEmpty)
    }

    func testACoverThatAppearsBeforeTheFlightStartsReleasesTheHeldAmount() {
        flight.earned(.coins, 50, source: .chest)
        XCTAssertEqual(held(.coins), 50)
        flight.coverAppeared()          // the reward opened a sheet in the same tick
        env.advance(0)
        XCTAssertEqual(held(.coins), 0, "no flight will land it: the counter must not stay behind the balance")
        XCTAssertEqual(hops(.coins), 1)
        XCTAssertTrue(flight.flights.isEmpty)
        env.advance(10)
        XCTAssertEqual(held(.coins), 0)
    }

    func testLeavingHomeBeforeTheFlightStartsReleasesTheHeldAmount() {
        flight.earned(.gems, 12, source: .achievement)
        env.onHome = false              // "Play" tapped in the same tick
        env.advance(0)
        XCTAssertEqual(held(.gems), 0)
        XCTAssertTrue(flight.flights.isEmpty)
    }

    // MARK: Inactive app

    func testGrantsWhileInactiveAreHeldAndFlyWhenTheAppIsActiveAgain() {
        flight.resignedActive()         // the StoreKit sheet / a system alert is up
        flight.earned(.gems, 80, source: .iap)
        flight.earned(.coins, 400, source: .iap)
        env.advance(30)
        XCTAssertTrue(flight.flights.isEmpty, "nothing flies behind the system sheet")
        XCTAssertEqual(held(.gems), 80, "the counter keeps the old number until the player can see the flight")
        XCTAssertEqual(held(.coins), 400)

        flight.becameActive()
        XCTAssertTrue(flight.flights.isEmpty)
        env.advance(0)
        XCTAssertEqual(flight.flights.count, 2)
        env.advance(10)
        XCTAssertEqual(flight.held.values.reduce(0, +), 0)
    }

    func testAGrantScheduledBeforeGoingInactiveWaitsToo() {
        flight.earned(.coins, 60, source: .ad)   // flush scheduled for the next tick...
        flight.resignedActive()                  // ...but the app goes inactive first
        env.advance(5)
        XCTAssertTrue(flight.flights.isEmpty)
        XCTAssertEqual(held(.coins), 60)

        flight.becameActive()
        env.advance(0)
        XCTAssertEqual(flight.flights.count, 1)
        XCTAssertEqual(flight.flights.first?.count, RewardFlight.spriteCount(60))
        env.advance(10)
        XCTAssertEqual(held(.coins), 0)
    }

    func testBecomingActiveWithNothingPendingDoesNothing() {
        flight.resignedActive()
        flight.becameActive()
        flight.becameActive()
        env.advance(5)
        XCTAssertTrue(flight.flights.isEmpty)
        XCTAssertEqual(flight.held, [:])
        // and several activations with a pending grant start one flight, not several
        flight.resignedActive()
        flight.earned(.coins, 60, source: .ad)
        flight.becameActive()
        flight.becameActive()
        env.advance(0)
        XCTAssertEqual(flight.flights.count, 1)
    }

    // MARK: Background

    func testBackgroundDropsFlightsAndShowsTheRealBalance() {
        flight.earned(.coins, 300, source: .chest)
        flight.earned(.gems, 30, source: .chest)
        env.advance(0)
        env.advance(lead + FlyingSprites.landing(1) + 0.001)   // two sprites of each landed
        XCTAssertGreaterThan(held(.coins), 0)

        flight.enteredBackground()
        XCTAssertEqual(flight.held, [:], "the counters show the saved balance")
        XCTAssertTrue(flight.flights.isEmpty)
        XCTAssertTrue(flight.ghosts.isEmpty)
        XCTAssertEqual(flight.shown(.coins, balance: 1_300), 1_300)
    }

    func testTimersOfFlightsDroppedInTheBackgroundDoNothingLater() {
        flight.earned(.coins, 300, source: .chest)
        env.advance(0)
        flight.enteredBackground()
        let hopsBefore = hops(.coins)

        // back in the app: a new grant flies while the dropped flight's timers are still queued
        flight.becameActive()
        flight.earned(.coins, 90, source: .daily)
        env.advance(0)
        XCTAssertEqual(held(.coins), 90)
        XCTAssertEqual(flight.flights.count, 1)

        // every old landing timer fires before the new flight's first sprite would release more than its share
        var seen: [Int] = []
        for _ in 0..<60 {
            env.advance(0.05)
            seen.append(held(.coins))
        }
        XCTAssertEqual(seen.last, 0)
        XCTAssertEqual(seen, seen.sorted(by: >), "held only ever goes down")
        let n = RewardFlight.spriteCount(90)
        let shares = Set((0...n).map { 90 - 90 * $0 / n })
        XCTAssertTrue(Set(seen).isSubset(of: shares), "only the new flight's own shares were released: \(Set(seen).subtracting(shares))")
        XCTAssertGreaterThan(hops(.coins), hopsBefore)
        XCTAssertTrue(flight.ghosts.isEmpty)
    }

    func testAGrantPendingWhileInactiveIsDroppedByTheBackground() {
        flight.resignedActive()
        flight.earned(.gems, 80, source: .iap)
        flight.enteredBackground()
        XCTAssertEqual(held(.gems), 0)

        flight.becameActive()
        env.advance(10)
        XCTAssertTrue(flight.flights.isEmpty, "the grant is already in the balance; no flight for it after the return")
        XCTAssertEqual(held(.gems), 0)

        // the next grant behaves normally
        flight.earned(.gems, 7, source: .daily)
        env.advance(0)
        XCTAssertEqual(flight.flights.count, 1)
        env.advance(10)
        XCTAssertEqual(held(.gems), 0)
    }

    // MARK: Sprite count

    func testSpriteCountGrowsWithTheAmount() {
        XCTAssertEqual(RewardFlight.spriteCount(1), 3)
        XCTAssertEqual(RewardFlight.spriteCount(9), 3)
        XCTAssertEqual(RewardFlight.spriteCount(10), 5)
        XCTAssertEqual(RewardFlight.spriteCount(49), 5)
        XCTAssertEqual(RewardFlight.spriteCount(50), 7)
        XCTAssertEqual(RewardFlight.spriteCount(199), 7)
        XCTAssertEqual(RewardFlight.spriteCount(200), 9)
        XCTAssertEqual(RewardFlight.spriteCount(999), 9)
        XCTAssertEqual(RewardFlight.spriteCount(1_000), 10)
        XCTAssertEqual(RewardFlight.spriteCount(1_000_000), 10)
    }
}
