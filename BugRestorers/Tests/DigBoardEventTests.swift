//
//  DigBoardEventTests.swift
//  BugRestorersTests
//
//  "Storeroom Secrets" (dig) and "Museum Walk" (dice board) events: seeded layouts, brush budget,
//  golden brush, board movement (wrap, shortcut, step back, trap, double), lap tiers, grand prizes
//  that are never sold, calendar placement after winter, old saves. In-memory SaveStore.
//

import XCTest
@testable import BugRestorers

@MainActor
final class DigBoardEventTests: XCTestCase {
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
    }

    private func date(_ s: String) -> Date { ISODate.parse(s) ?? Date() }

    private func makeEvents(_ json: String, now: String) -> LiveEvents {
        rc.overrides[RCKey.eventsSchedule.rawValue] = json
        let events = LiveEvents(store: store, rc: rc, economy: economy, clock: ServerClock(store: store))
        events.nowOverride = date(now)
        return events
    }

    private let digJSON = #"[{"id":"dig_t","type":"dig","start":"2027-01-18T00:00:00Z","end":"2027-02-01T00:00:00Z","params":{"floors":7}}]"#
    private let boardJSON = #"[{"id":"board_t","type":"board","start":"2027-02-01T00:00:00Z","end":"2027-02-15T00:00:00Z","params":{"laps":15,"theme":"valentine"}}]"#

    // MARK: Dig layout

    func testDigLayoutsAreDeterministicAndValid() {
        let seed = RaceBots.fnv1a("dig|storeroom")
        for f in 0..<DigRules.defaultFloors {
            let a = DigFloorLayout.make(floor: f, seed: seed)
            XCTAssertEqual(a, DigFloorLayout.make(floor: f, seed: seed), "floor \(f) is seeded")
            XCTAssertEqual(a.exhibits.count, DigRules.exhibitsPerFloor[f], "every exhibit placed on floor \(f)")
            XCTAssertEqual(a.depth.count, DigRules.cellCount)
            XCTAssertTrue(a.depth.allSatisfy { (1...3).contains($0) })
            var seen = Set<Int>()
            for ex in a.exhibits {
                XCTAssertGreaterThanOrEqual(ex.cells.count, 2, "multi-cell exhibits")
                XCTAssertTrue(ex.x >= 0 && ex.y >= 0 && ex.x + ex.w <= DigRules.width && ex.y + ex.h <= DigRules.height)
                for c in ex.cells { XCTAssertTrue(seen.insert(c).inserted, "no overlap on floor \(f)") }
            }
            for c in a.finds.keys { XCTAssertFalse(seen.contains(c), "finds never sit under an exhibit") }
            if f > 0 { XCTAssertTrue(a.finds.values.contains(.crate), "a crate from floor 2 on") }
        }
        XCTAssertNotEqual(DigFloorLayout.make(floor: 0, seed: seed), DigFloorLayout.make(floor: 1, seed: seed))
    }

    /// Brushes a naive player needs: random tiles, each brushed clean; an uncovered exhibit part shows its
    /// outline and the player finishes that exhibit. Tools, shards and the magnifier are ignored (upper bound).
    private func naiveCost(_ l: DigFloorLayout, seed: UInt64) -> Int {
        var rng = CoreRNG(seed: seed)
        var order = Array(0..<DigRules.cellCount)
        order.shuffle(using: &rng)
        var s = DigProgress()
        var cost = 0
        for c in order {
            if s.found.count >= l.exhibits.count { break }
            if DigEngine.isCleared(c, s, l) { continue }
            cost += l.depth[c] - s.layers(c)
            _ = DigEngine.brush([c], layers: 3, state: &s, layout: l)
            for i in s.outlined where !s.found.contains(i) {
                for d in l.exhibits[i].cells where !DigEngine.isCleared(d, s, l) {
                    cost += l.depth[d] - s.layers(d)
                    _ = DigEngine.brush([d], layers: 3, state: &s, layout: l)
                }
            }
        }
        XCTAssertEqual(s.found.count, l.exhibits.count)
        return cost
    }

    func testDigFloorsAreSolvableWithinTheBrushBudget() {
        let seed = RaceBots.fnv1a("dig|storeroom")
        var total = 0.0
        for f in 0..<DigRules.defaultFloors {
            let l = DigFloorLayout.make(floor: f, seed: seed)
            let costs = (1...30).map { naiveCost(l, seed: UInt64($0)) }
            XCTAssertTrue(costs.allSatisfy { $0 <= l.fullClearCost })
            let mean = Double(costs.reduce(0, +)) / Double(costs.count)
            XCTAssertLessThanOrEqual(mean, 60, "floor \(f) mean cost")
            total += mean
        }
        // Supply of a typical player (10 wins/day): 2 brushes per win + 5 at the start + floor bonuses.
        let bonus = (1..<DigRules.defaultFloors).map { DigRules.floorTools($0, floors: DigRules.defaultFloors).brushes }.reduce(0, +)
        let perDay = 10.0 * 2
        let days = (total - Double(5 + bonus)) / perDay
        XCTAssertGreaterThanOrEqual(days, 7, "not finished in the first week (naive play)")
        XCTAssertLessThanOrEqual(days, 13, "finishable within the 14-day event at 10 wins/day")
    }

    func testGoldenBrushClearsA3x3BlockCompletely() {
        let l = DigFloorLayout.make(floor: 2, seed: 42)
        var s = DigProgress()
        let center = 2 * DigRules.width + 2
        let area = DigEngine.area3x3(center)
        XCTAssertEqual(area.count, 9)
        _ = DigEngine.brush(area, layers: 3, state: &s, layout: l)
        XCTAssertTrue(area.allSatisfy { DigEngine.isCleared($0, s, l) })
        XCTAssertEqual(DigEngine.area3x3(0).count, 4, "clipped in the corner")
        // One normal stroke removes one layer only.
        var t = DigProgress()
        let deep = l.depth.firstIndex { $0 == 3 } ?? 0
        _ = DigEngine.brush([deep], layers: 1, state: &t, layout: l)
        XCTAssertEqual(t.layers(deep), 1)
        XCTAssertEqual(DigEngine.isCleared(deep, t, l), l.depth[deep] == 1)
    }

    func testDigTapSpendsBrushesFindsExhibitsAndCompletesFloors() {
        let events = makeEvents(digJSON, now: "2027-01-20T10:00:00Z")
        guard let e = events.activeEvents.first(where: { $0.kind == .dig }) else { return XCTFail("dig event") }
        events.startTokenEvent(e)
        XCTAssertEqual(events.eventTokenCount(e), DigRules.startBrushes(e))
        events.onDigBoardWin(e)
        XCTAssertEqual(events.eventTokenCount(e), DigRules.startBrushes(e) + 2, "2 brushes per win")
        let l = events.digLayout(e)
        let first = l.exhibits[0].cells[0]
        XCTAssertNotNil(events.digTap(e, cell: first))
        XCTAssertEqual(events.eventTokenCount(e), DigRules.startBrushes(e) + 1)
        store.update { $0.events["dig_t"]?.tokens = 1_000 }
        let coinsBefore = economy.coins
        var completed = false
        dig: for ex in l.exhibits {
            for c in ex.cells {
                while let o = events.digTap(e, cell: c) {
                    if o.floorCompleted { completed = true; break dig }
                }
            }
        }
        XCTAssertTrue(completed)
        XCTAssertEqual(events.digState(e).floor, 1, "next floor")
        XCTAssertEqual(events.progressValue(for: e), 1)
        XCTAssertTrue(events.progress(for: e).claimedTiers.contains("floor_1"))
        XCTAssertGreaterThan(economy.coins, coinsBefore)
        // Bellows and magnifier.
        store.update { $0.events["dig_t"]?.dig?.bellows = 1 }
        XCTAssertNotNil(events.digUseBellows(e))
        XCTAssertEqual(events.digState(e).outlined.count, 1)
        XCTAssertNotNil(events.digUseMagnifier(e))
        XCTAssertNil(events.digUseMagnifier(e), "one free magnifier per floor")
        // No brushes: nothing happens.
        store.update { $0.events["dig_t"]?.tokens = 0 }
        XCTAssertNil(events.digTap(e, cell: 0))
    }

    func testDigGrandPrizeOnTheLastFloorOnly() {
        let e = LiveEventDef(id: "dig_x", type: "dig", start: Date(), end: Date().addingTimeInterval(86_400), params: [:])
        let events = LiveEvents(store: store, rc: rc, economy: economy, clock: ServerClock(store: store))
        let tiers = events.tiers(for: e)
        XCTAssertEqual(tiers.count, 7)
        XCTAssertEqual(tiers.last?.reward.skins, [DigRules.grandSkin])
        XCTAssertEqual(tiers.filter { !$0.reward.skins.isEmpty }.count, 1)
    }

    // MARK: Board

    func testBoardRingCoversTheBorderOnce() {
        XCTAssertEqual(BoardRules.path.count, 28)
        let cells = (0..<28).map { BoardRules.gridPosition($0) }
        XCTAssertEqual(Set(cells.map { $0.col * 10 + $0.row }).count, 28)
        let n = BoardRules.ring - 1
        XCTAssertTrue(cells.allSatisfy { $0.col == 0 || $0.row == 0 || $0.col == n || $0.row == n })
        for (from, to) in BoardRules.shortcuts { XCTAssertEqual(BoardRules.path[from], .arrow); XCTAssertGreaterThan(to, from) }
    }

    /// Board presentation (review 9): the tile tooltip / rims read exactly the engine's rewards, every tile has a
    /// rarity, and the dice pip layouts are centred and symmetric.
    func testBoardTilePreviewMatchesTheEngineAndDicePipsAreSymmetric() {
        for tile in BoardTile.allCases {
            _ = BoardTileTier.of(tile)
            let preview = BoardTilePreview.reward(tile)
            XCTAssertEqual(preview ?? .empty, BoardRules.tileReward(tile), "\(tile)")
        }
        XCTAssertEqual(BoardTileTier.of(.coin), .common)
        XCTAssertEqual(BoardTileTier.of(.gem), .rare)
        XCTAssertEqual(BoardTileTier.of(.pack), .rare)
        XCTAssertEqual(BoardTileTier.of(.chest), .epic)
        XCTAssertEqual(BoardTileTier.of(.mystery), .epic)
        // A mystery tile gives one of the previewed rewards or an extra roll, for every roll index.
        for rolls in 0..<8 {
            var s = DiceBoardProgress(position: 0, rolls: rolls)
            let m = BoardEngine.move(state: &s, roll: 4)
            XCTAssertEqual(m.tile, .mystery)
            XCTAssertTrue(m.extraRoll || BoardTilePreview.mysteryRewards.contains(m.reward), "rolls \(rolls)")
        }
        // The third key opens exactly the previewed chest.
        var k = DiceBoardProgress(position: 13, keys: 2)
        XCTAssertEqual(BoardEngine.move(state: &k, roll: 3).reward, BoardTilePreview.keyChestReward)
        for v in 1...6 {
            let spots = DicePips.spots(v)
            XCTAssertEqual(spots.count, v)
            let cx = spots.map(\.x).reduce(0, +) / CGFloat(v)
            let cy = spots.map(\.y).reduce(0, +) / CGFloat(v)
            XCTAssertEqual(cx, 0.5, accuracy: 0.001, "pips of \(v) centred horizontally")
            XCTAssertEqual(cy, 0.5, accuracy: 0.001, "pips of \(v) centred vertically")
            for p in spots {
                XCTAssertTrue(spots.contains { abs($0.x - (1 - p.x)) < 0.001 && abs($0.y - (1 - p.y)) < 0.001 },
                              "pips of \(v) symmetric about the centre")
            }
        }
    }

    func testBoardMovementWrapsAndAppliesTiles() {
        // Wrap: 26 + 4 -> tile 2, one lap.
        var s = DiceBoardProgress(position: 26)
        var m = BoardEngine.move(state: &s, roll: 4)
        XCTAssertEqual(m.to, 2)
        XCTAssertEqual(m.lapsCompleted, 1)
        XCTAssertEqual(s.laps, 1)
        // Shortcut: 2 + 4 -> arrow on 6 -> 10.
        m = BoardEngine.move(state: &s, roll: 4)
        XCTAssertEqual(m.landed, 6)
        XCTAssertEqual(m.to, 10)
        // Step back: 10 + 3 -> back on 13 -> 10.
        m = BoardEngine.move(state: &s, roll: 3)
        XCTAssertEqual(m.tile, .back)
        XCTAssertEqual(m.to, 10)
        // Double: 4 + 4 -> double on 8; next roll 3 moves 6 -> 14 (chest).
        s.position = 4
        m = BoardEngine.move(state: &s, roll: 4)
        XCTAssertEqual(m.tile, .double)
        XCTAssertTrue(s.doubleNext)
        m = BoardEngine.move(state: &s, roll: 3)
        XCTAssertTrue(m.doubled)
        XCTAssertEqual(m.steps, 6)
        XCTAssertEqual(m.to, 14)
        XCTAssertFalse(m.reward.isEmpty, "chest tile reward")
        XCTAssertFalse(s.doubleNext)
        // Trap on 5: no reward (LiveEvents takes coins).
        s.position = 0
        m = BoardEngine.move(state: &s, roll: 5)
        XCTAssertEqual(m.tile, .trap)
        XCTAssertTrue(m.reward.isEmpty)
        // Dice tile: extra roll.
        s.position = 9
        m = BoardEngine.move(state: &s, roll: 3)
        XCTAssertEqual(m.tile, .dice)
        XCTAssertTrue(m.extraRoll)
        // Three keys open a rare pack.
        s = DiceBoardProgress(position: 13, keys: 2)
        m = BoardEngine.move(state: &s, roll: 3)
        XCTAssertEqual(m.tile, .key)
        XCTAssertEqual(m.reward.packCount(.rare), 1)
        XCTAssertEqual(s.keys, 0)
        // Shortcut across the start counts a lap: 18 -> 23 does not, wrap does.
        s = DiceBoardProgress(position: 14)
        m = BoardEngine.move(state: &s, roll: 4)
        XCTAssertEqual(m.to, 23)
        XCTAssertEqual(m.lapsCompleted, 0)
    }

    func testBoardLapsGrantTiersTrapCostsCoinsAndValentineGrandPrize() {
        let events = makeEvents(boardJSON, now: "2027-02-03T10:00:00Z")
        guard let e = events.activeEvents.first(where: { $0.kind == .board }) else { return XCTFail("board event") }
        let tiers = events.tiers(for: e)
        XCTAssertEqual(tiers.count, 15)
        XCTAssertEqual(tiers.last?.reward.skins, [BoardRules.valentineSkin])
        let plain = LiveEventDef(id: "board_p", type: "board", start: e.start, end: e.end, params: ["laps": .number(15)])
        XCTAssertTrue(events.tiers(for: plain).allSatisfy { $0.reward.skins.isEmpty }, "no skin outside the Valentine edition")
        events.startTokenEvent(e)
        XCTAssertEqual(events.eventTokenCount(e), BoardRules.startRolls(e))
        events.onDigBoardWin(e)
        XCTAssertEqual(events.eventTokenCount(e), BoardRules.startRolls(e) + 1, "1 roll per win")
        economy.earn(.coins, 1_000, source: .other)
        store.update { $0.events["board_t"]?.tokens = 400 }
        var rolls = 0
        var trapped = false
        while events.boardState(e).laps < 15, rolls < 400, let m = events.rollBoardDice(e) {
            rolls += 1
            if m.tile == .trap { trapped = trapped || m.coinsLost > 0 }
        }
        XCTAssertGreaterThanOrEqual(events.boardState(e).laps, 15)
        XCTAssertTrue((70...140).contains(rolls), "about 7 rolls per lap: \(rolls)")
        XCTAssertEqual(events.progressValue(for: e), 15)
        XCTAssertTrue(events.progress(for: e).completed)
        XCTAssertTrue(store.state.ownedSkins.contains(BoardRules.valentineSkin) || SkinCatalog.skin(BoardRules.valentineSkin) == nil)
        XCTAssertTrue(trapped || rolls < 20, "traps take coins")
        // The dice are seeded: the same roll index gives the same value.
        XCTAssertEqual(events.boardDice(e, index: 3), events.boardDice(e, index: 3))
        store.update { $0.events["board_t"]?.tokens = 0 }
        XCTAssertNil(events.rollBoardDice(e), "no rolls left")
    }

    func testBoardMultiplierSpendsRollsAndMultipliesOnlyTheTile() {
        XCTAssertEqual(BoardMultiplier.available(rolls: 1), [1])
        XCTAssertEqual(BoardMultiplier.available(rolls: 6), [1, 2, 3, 5])
        XCTAssertEqual(BoardMultiplier.available(rolls: 49), [1, 2, 3, 5], "x10 only from 50 rolls")
        XCTAssertEqual(BoardMultiplier.available(rolls: 50), [1, 2, 3, 5, 10])
        let now = Date()
        let e = LiveEventDef(id: "board_m", type: "board", start: now.addingTimeInterval(-3600), end: now.addingTimeInterval(86_400), params: ["laps": .number(15)])
        events.nowOverride = now
        events.startTokenEvent(e)
        economy.earn(.coins, 5_000, source: .other)
        store.update { $0.events["board_m"]?.tokens = 4 }
        XCTAssertNil(events.rollBoardDice(e, multiplier: 5), "x5 needs 5 rolls in hand")
        store.update { $0.events["board_m"]?.tokens = 60 }
        var checked = 0
        for _ in 0..<8 {
            let before = events.eventTokenCount(e)
            let pos = events.boardState(e).position
            guard let m = events.rollBoardDice(e, multiplier: 5) else { break }
            XCTAssertEqual(m.multiplier, 5)
            XCTAssertEqual(m.from, pos)
            // Movement is the plain dice value (no multiplier on steps).
            XCTAssertLessThanOrEqual(m.roll, 6)
            let spent = before - events.eventTokenCount(e)
            if !m.extraRoll && m.reward.eventTokens == 0 { XCTAssertEqual(spent, 5) }
            if m.reward.coins > 0 { XCTAssertEqual(m.reward.coins % 5, 0, "tile coins multiplied") ; checked += 1 }
        }
        store.update { $0.events["board_m"]?.tokens = 10 }
        XCTAssertEqual(events.rollBoardDice(e, multiplier: 7)?.multiplier, 1, "unknown multiplier falls back to x1")
        _ = checked
    }

    // MARK: Board lap milestones (BoardMilestones.swift)

    func testBoardMilestoneLadderAndGrandPrizeIsNeverSold() {
        let events = makeEvents(boardJSON, now: "2027-02-03T10:00:00Z")
        guard let e = events.activeEvents.first(where: { $0.kind == .board }) else { return XCTFail("board event") }
        let ladder = events.boardMilestones(e)
        XCTAssertEqual(ladder.map { $0.lap }, [10, 15, 20, 25, 30, 35, 40, 45, 50, 75, 100])
        XCTAssertEqual(events.boardGrandMilestone(e)?.reward.skins, [BoardMilestones.grandSkin])
        XCTAssertTrue(ladder.dropLast().allSatisfy { $0.reward.skins.isEmpty }, "the skin is the lap-100 prize only")
        XCTAssertTrue(ladder.dropLast().allSatisfy { $0.rolls > 0 }, "every milestone but the last gives rolls")
        let grandGems = ladder.last?.reward.gems ?? 0
        XCTAssertTrue(ladder.dropLast().allSatisfy { $0.reward.gems < grandGems }, "the grand prize has the most gems")
        XCTAssertEqual(ladder.last?.reward.packCount(.gold), 2)
        if let def = SkinCatalog.catalogSkin(BoardMilestones.grandSkin) { XCTAssertFalse(def.sellable) }
        XCTAssertFalse(ProductID.allCases.contains { $0.contents.skins.contains(BoardMilestones.grandSkin) }, "never sold")
        XCTAssertEqual(BoardMilestoneConfig.fallback, events.boardMilestoneConfig(), "RC default = generated fallback")
        // Road stops merge the lap tiers (1...15) with the milestones (10...100); lap 10 / 15 show both.
        let stops = BoardLadder.stops(events, e)
        XCTAssertEqual(stops.count, 15 + 9)
        XCTAssertEqual(stops.last?.grand, true)
        let ten = stops.first { $0.lap == 10 }
        XCTAssertEqual(ten?.tierId, "lap_10")
        XCTAssertEqual(ten?.milestone, true)
        // Roll packs: 10 rolls for 60 gems, at most 25 per event.
        XCTAssertEqual(events.tokenPackSize(e), 10)
        XCTAssertEqual(events.tokenPackGems(e), 60)
        XCTAssertEqual(events.tokenPacksLeft(e), 25)
    }

    func testBoardMilestonesAreGrantedOnceAndSavedAcrossLaunches() throws {
        let events = makeEvents(boardJSON, now: "2027-02-03T10:00:00Z")
        guard let e = events.activeEvents.first(where: { $0.kind == .board }) else { return XCTFail("board event") }
        events.startTokenEvent(e)
        store.update { q in
            q.events["board_t"]?.board?.laps = 9
            q.events["board_t"]?.board?.position = 0
            q.events["board_t"]?.tokens = 40
        }
        let gems0 = economy.balance(.gems)
        while events.boardState(e).laps < 10, let _ = events.rollBoardDice(e) {}
        XCTAssertGreaterThanOrEqual(events.boardState(e).laps, 10)
        XCTAssertEqual(events.boardState(e).milestones, [10], "lap 10 milestone granted")
        guard let m10 = events.boardMilestones(e).first else { return XCTFail("ladder") }
        // Calling again (another roll, the screen reopening) never grants twice.
        let gems1 = economy.balance(.gems)
        let tokens1 = events.eventTokenCount(e)
        XCTAssertTrue(events.grantBoardMilestones(e).isEmpty)
        XCTAssertEqual(economy.balance(.gems), gems1)
        XCTAssertEqual(events.eventTokenCount(e), tokens1)
        XCTAssertGreaterThanOrEqual(gems1, gems0 + m10.reward.gems)

        // Saved: the progress round-trips through the save format, and a new LiveEvents (relaunch) grants nothing.
        let saved = try JSONEncoder().encode(store.state.events["board_t"])
        let decoded = try JSONDecoder().decode(EventProgress.self, from: saved)
        XCTAssertEqual(decoded.board?.milestones, [10])
        let relaunched = LiveEvents(store: store, rc: rc, economy: economy, clock: ServerClock(store: store))
        relaunched.nowOverride = date("2027-02-03T11:00:00Z")
        XCTAssertTrue(relaunched.grantBoardMilestones(e).isEmpty)
        XCTAssertEqual(economy.balance(.gems), gems1)

        // A big jump grants every milestone passed, each once, with its bonus rolls.
        store.update { $0.events["board_t"]?.board?.laps = 52 }
        let tokens2 = events.eventTokenCount(e)
        let granted = events.grantBoardMilestones(e)
        XCTAssertEqual(granted.map { $0.lap }, [15, 20, 25, 30, 35, 40, 45, 50])
        XCTAssertEqual(events.eventTokenCount(e), tokens2 + granted.reduce(0) { $0 + $1.rolls })
        XCTAssertTrue(events.grantBoardMilestones(e).isEmpty)
        XCTAssertFalse(store.state.ownedSkins.contains(BoardMilestones.grandSkin), "no grand prize before lap 100")

        // Lap 100: the exclusive skin.
        store.update { $0.events["board_t"]?.board?.laps = 100 }
        XCTAssertEqual(events.grantBoardMilestones(e).map { $0.lap }, [75, 100])
        XCTAssertTrue(store.state.ownedSkins.contains(BoardMilestones.grandSkin) || SkinCatalog.skin(BoardMilestones.grandSkin) == nil)
        XCTAssertEqual(events.boardState(e).milestones, [10, 15, 20, 25, 30, 35, 40, 45, 50, 75, 100])
    }

    func testBoardDailyRollsOncePerDayOnShortEventsOnly() {
        let shortJSON = #"[{"id":"board_r","type":"board","start":"2027-06-01T12:00:00Z","end":"2027-06-10T12:00:00Z","params":{"laps":10}}]"#
        let events = makeEvents(shortJSON, now: "2027-06-02T10:00:00Z")
        guard let e = events.activeEvents.first(where: { $0.kind == .board }) else { return XCTFail("board event") }
        let start = BoardRules.startRolls(e)
        XCTAssertEqual(events.claimBoardDailyRolls(e), 4)
        XCTAssertEqual(events.eventTokenCount(e), start + 4)
        XCTAssertEqual(events.claimBoardDailyRolls(e), 0, "once per UTC day")
        events.nowOverride = date("2027-06-02T23:30:00Z")
        XCTAssertEqual(events.claimBoardDailyRolls(e), 0)
        events.nowOverride = date("2027-06-03T00:10:00Z")
        XCTAssertEqual(events.claimBoardDailyRolls(e), 4, "the next UTC day")
        // The 14-day (Valentine) board has no daily rolls by default.
        let long = makeEvents(boardJSON, now: "2027-02-03T10:00:00Z")
        guard let v = long.activeEvents.first(where: { $0.kind == .board }) else { return XCTFail("valentine board") }
        XCTAssertEqual(long.claimBoardDailyRolls(v), 0)
    }

    func testOldBoardSavesDecodeWithoutMilestones() throws {
        let b = try JSONDecoder().decode(DiceBoardProgress.self, from: Data(#"{"position":5,"laps":12}"#.utf8))
        XCTAssertEqual(b.laps, 12)
        XCTAssertEqual(b.milestones, [])
        XCTAssertEqual(b.pendingMilestones, [])
        XCTAssertNil(b.dailyRollDay)
    }

    // MARK: Economy guards

    func testGrandPrizesAreNeverSoldAndTokenPacksAreCapped() {
        for id in [DigRules.grandSkin, BoardRules.valentineSkin] {
            if let def = SkinCatalog.catalogSkin(id) { XCTAssertFalse(def.sellable, id) }
            XCTAssertFalse(ProductID.allCases.contains { $0.contents.skins.contains(id) }, "\(id) is not in any product")
        }
        XCTAssertFalse(LiveEvents.almostDoneKinds.contains(.dig))
        XCTAssertFalse(LiveEvents.almostDoneKinds.contains(.board))
        let events = makeEvents(digJSON, now: "2027-01-20T10:00:00Z")
        guard let e = events.activeEvents.first(where: { $0.kind == .dig }) else { return XCTFail("dig event") }
        XCTAssertFalse(events.buyTokenPack(e), "no gems")
        economy.earn(.gems, 10_000, source: .other)
        var bought = 0
        while events.buyTokenPack(e) { bought += 1 }
        XCTAssertEqual(bought, DigRules.packLimit(e))
        XCTAssertEqual(events.eventTokenCount(e), DigRules.startBrushes(e) + bought * DigRules.packSize(e))
    }

    // MARK: Calendar & saves

    func testCalendarRunsDigAfterWinterThenTheValentineBoard() {
        XCTAssertEqual(EventCalendar.digStart(year: 2027), date("2027-01-18T00:00:00Z"))
        let winterWeek = EventCalendar.events(forWeekStarting: date("2027-01-11T00:00:00Z"))
        XCTAssertFalse(winterWeek.contains { $0.kind == .dig }, "the week touching Jan 11 stays winter")
        XCTAssertTrue(winterWeek.contains { $0.kind == .pass || $0.kind == .stamp || $0.kind == .special || $0.kind == .puzzleEvent })
        XCTAssertEqual(winterWeek.first?.theme, EventCalendar.winterTheme, "winter main event")
        let w1 = EventCalendar.events(forWeekStarting: date("2027-01-18T00:00:00Z")).first { $0.kind == .dig }
        let w2 = EventCalendar.events(forWeekStarting: date("2027-01-25T00:00:00Z")).first { $0.kind == .dig }
        XCTAssertNotNil(w1)
        XCTAssertEqual(w1, w2, "one 2-week dig event")
        XCTAssertEqual(w1?.end, date("2027-02-01T00:00:00Z"))
        let board = EventCalendar.events(forWeekStarting: date("2027-02-01T00:00:00Z")).first { $0.kind == .board }
        XCTAssertEqual(board?.start, date("2027-02-01T00:00:00Z"))
        XCTAssertEqual(board?.end, date("2027-02-15T00:00:00Z"))
        XCTAssertEqual(board?.theme, BoardRules.valentineTheme)
        XCTAssertEqual(board?.id.hasPrefix("auto_"), true)
        let t = date("2027-01-27T12:00:00Z")
        let active = EventCalendar.merged(rc: [], now: t).filter { $0.isActive(at: t) && $0.kind != .race && $0.kind != .double }
        XCTAssertEqual(active.map { $0.kind }, [.dig], "exactly one main event")
        // RC main events (the bundled Feb 1.. pass) run beside the seasonal board; an RC board replaces it.
        let rcPass = LiveEventDef(id: "pass_rc", type: "pass", start: date("2027-02-01T00:00:00Z"), end: date("2027-02-15T00:00:00Z"))
        let feb3 = date("2027-02-03T12:00:00Z")
        let withPass = EventCalendar.merged(rc: [rcPass], now: feb3).filter { $0.isActive(at: feb3) }
        XCTAssertTrue(withPass.contains { $0.kind == .board } && withPass.contains { $0.id == "pass_rc" })
        let rcBoard = LiveEventDef(id: "board_rc", type: "board", start: date("2027-02-01T00:00:00Z"), end: date("2027-02-15T00:00:00Z"))
        let withBoard = EventCalendar.merged(rc: [rcBoard], now: feb3).filter { $0.isActive(at: feb3) && $0.kind == .board }
        XCTAssertEqual(withBoard.map { $0.id }, ["board_rc"])
        // The rotation is back after the board.
        let after = EventCalendar.events(forWeekStarting: date("2027-02-15T00:00:00Z"))
        XCTAssertFalse(after.contains { $0.kind == .dig || $0.kind == .board })
    }

    func testMiniGamesRunYearRoundStaggeredAndValentineOnlyInFebruary() {
        // Every 4 weeks from April to November each mini-game runs at least once.
        var t = date("2027-04-01T00:00:00Z")
        while t < date("2027-11-01T00:00:00Z") {
            var kinds = Set<LiveEventType>()
            var u = t
            while u < t.addingTimeInterval(28 * 86_400) {
                for e in EventCalendar.merged(rc: [], now: u) where e.isActive(at: u) { if let k = e.kind { kinds.insert(k) } }
                u = u.addingTimeInterval(12 * 3_600)
            }
            XCTAssertTrue(kinds.isSuperset(of: [.dig, .board, .merge]), "all mini-games in the 4 weeks from \(t)")
            t = t.addingTimeInterval(7 * 86_400)
        }
        // Mid-year: a main event and a mini-game run together and do not end at the same moment.
        let june = date("2027-06-16T09:00:00Z")
        let active = EventCalendar.merged(rc: [], now: june).filter { $0.isActive(at: june) && $0.kind != .race && $0.kind != .double }
        XCTAssertEqual(active.count, 2)
        XCTAssertEqual(Set(active.map { $0.end }).count, active.count, "staggered end times")
        XCTAssertTrue(active.contains { $0.kind == .dig || $0.kind == .board || $0.kind == .merge })
        // Valentine never outside Feb 1..14; December mini-games are winter or neutral.
        var d = date("2026-11-01T00:00:00Z")
        while d < date("2027-12-31T00:00:00Z") {
            for e in EventCalendar.merged(rc: [], now: d) where e.isActive(at: d) && e.theme == BoardRules.valentineTheme {
                XCTAssertTrue(EventCalendar.isValentineWindow(start: e.start, end: e.end, year: EventCalendar.utc.component(.year, from: d)),
                              "Valentine only around Feb 14: \(e.id)")
            }
            d = d.addingTimeInterval(86_400)
        }
        let dec = date("2026-12-11T12:00:00Z")
        let decGames = EventCalendar.merged(rc: [], now: dec).filter { $0.isActive(at: dec) && ($0.kind == .dig || $0.kind == .board || $0.kind == .merge) }
        XCTAssertFalse(decGames.isEmpty, "a mini-game runs in December")
        XCTAssertTrue(decGames.allSatisfy { $0.theme == nil || $0.theme == EventCalendar.winterTheme })
    }

    func testOldEventProgressDecodesWithoutTokenFields() throws {
        let p = try JSONDecoder().decode(EventProgress.self, from: Data(#"{"eventId":"x","type":"dig","progress":2}"#.utf8))
        XCTAssertEqual(p.tokens, 0)
        XCTAssertNil(p.dig)
        XCTAssertNil(p.board)
        let d = try JSONDecoder().decode(DigProgress.self, from: Data(#"{"floor":3}"#.utf8))
        XCTAssertEqual(d.floor, 3)
        XCTAssertEqual(d.goldenBrushes, 0)
    }
}
