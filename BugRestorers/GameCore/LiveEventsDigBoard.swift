//
//  LiveEventsDigBoard.swift
//  GameCore
//
//  Two token events (docs/12 part 12 Б/В, art 286-299). Wins give event-local tokens
//  (`EventProgress.tokens`); they are spent only inside the event, so no new currency appears.
//
//  "Storeroom Secrets" (type `dig`): 7 floors of a 6x6 dusty field. Every cell has 1-3 dust layers
//  (dig_dust_3 -> dig_dust_2 -> dig_dust_1 -> dig_clean); a brush removes one layer. Exhibits (1x2 / 2x1 / 2x2)
//  and small finds (coin, gem, shard = +2 brushes, key = +1 bellows, crate = small chest) hide under the dust.
//  Uncovering all exhibits of a floor completes it (tier `floor_k`, + tool bonus) and opens the next one.
//  The last floor gives the archaeologist scarab skin (won by play only, never sold).
//  Tools: golden brush (clears a 3x3 area completely), bellows (shows one exhibit outline), a free magnifier
//  hint per floor (points at one hidden exhibit cell). Layouts are seeded per floor (`DigFloorLayout.make`).
//  Numbers: 2 brushes per win + 5 at the start + 31 from floor bonuses + shards; a naive player needs ~300
//  brushes for all 7 floors (tests), i.e. ~110 wins = day 10-12 at 10 wins/day of the 14-day event.
//  After the last floor, further brushes convert to coins (5 each).
//
//  "Museum Walk" (type `board`): a 28-tile loop (8x8 ring). 1 dice roll per win (+3 at the start); dice
//  are seeded per player + roll index (no re-roll scumming). Tiles: coin / gem / pack / chest / star / heart
//  rewards, arrow shortcuts, trap (-25 coins), back (-3 tiles), double (next roll x2), dice (+1 roll),
//  key (3 keys = rare pack), mystery. Each lap is a tier `lap_k` (escalating); lap 15 is the grand prize:
//  the Valentine ladybug skin for the "valentine" theme, gems + gold pack otherwise. ~7 rolls per lap:
//  15 laps ~ 105 rolls ~ day 10-11. Laps after the goal give 100 coins each.
//  Beyond the lap tiers: milestone chests at laps 10, 15 ... 50, 75 and 100 (lap 100 = the exclusive Golden Ladybug),
//  free daily rolls and bigger roll packs, all from RC `board_milestones` (BoardMilestones.swift, tools/sim_board.py).
//
//  Gem packs (15 brushes / 60 gems, max 5; board: 10 rolls / 60 gems, max 25 from RC `board_milestones`) speed things up; no "finish"
//  offer for these events (not in `almostDoneKinds`). Board only: the App Store bag of rolls (`board_rolls`, $4.99,
//  100 rolls, `grantPurchasedBoardRolls`) while a board event runs; the grand prizes are never in any product.
//

import Foundation

// MARK: - Saved state

/// Field state of the current dig floor.
struct DigProgress: Codable, Equatable {
    /// 0-based current floor (== floors when everything is dug out).
    var floor: Int = 0
    /// Dust layers brushed off per cell (index y * width + x).
    var brushed: [Int] = []
    /// Exhibits (indices in the floor layout) fully uncovered.
    var found: [Int] = []
    /// Exhibits whose outline is shown (a cell uncovered, or bellows).
    var outlined: [Int] = []
    /// Find cells already collected.
    var collected: [Int] = []
    var goldenBrushes: Int = 0
    var bellows: Int = 0
    /// Cell the magnifier points at (current floor).
    var hintCell: Int? = nil
    /// The free magnifier of this floor was used.
    var hintUsed: Bool = false

    func layers(_ cell: Int) -> Int { cell >= 0 && cell < brushed.count ? brushed[cell] : 0 }
}

extension DigProgress {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        floor = c.value(.floor, 0)
        brushed = c.value(.brushed, [])
        found = c.value(.found, [])
        outlined = c.value(.outlined, [])
        collected = c.value(.collected, [])
        goldenBrushes = c.value(.goldenBrushes, 0)
        bellows = c.value(.bellows, 0)
        hintCell = c.value(.hintCell, nil)
        hintUsed = c.value(.hintUsed, false)
    }
}

/// Dice board state.
struct DiceBoardProgress: Codable, Equatable {
    var position: Int = 0
    var laps: Int = 0
    /// Rolls made (seed index of the next roll).
    var rolls: Int = 0
    var doubleNext: Bool = false
    var keys: Int = 0
    var lastRoll: Int = 0
    /// Lap milestones granted (BoardMilestones.swift): saved, so a milestone is granted once.
    var milestones: [Int] = []
    /// Lap milestones reached while the clock guard blocked rewards (granted by `claimBoardMilestones`).
    var pendingMilestones: [Int] = []
    /// UTC day number (days since 1970) of the last free daily rolls.
    var dailyRollDay: Int? = nil
}

extension DiceBoardProgress {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        position = c.value(.position, 0)
        laps = c.value(.laps, 0)
        rolls = c.value(.rolls, 0)
        doubleNext = c.value(.doubleNext, false)
        keys = c.value(.keys, 0)
        lastRoll = c.value(.lastRoll, 0)
        milestones = c.value(.milestones, [])
        pendingMilestones = c.value(.pendingMilestones, [])
        dailyRollDay = c.value(.dailyRollDay, nil)
    }
}

// MARK: - Dig rules & layout

enum DigExhibit: String, CaseIterable {
    case amphora, helmet, pharaoh, musicbox, globe, gramophone, egg, bust

    var art: String { "exhibit_\(rawValue)" }

    /// Cells (width, height).
    var size: (w: Int, h: Int) {
        switch self {
        case .helmet, .pharaoh, .gramophone: return (2, 2)
        case .musicbox: return (2, 1)
        case .amphora, .globe, .egg, .bust: return (1, 2)
        }
    }
}

/// Tools given by a find or a floor bonus (event-local, spent on the field).
struct DigTools: Equatable {
    var brushes = 0
    var golden = 0
    var bellows = 0
}

enum DigFind: String, CaseIterable {
    case coin, gem, shard, key, crate

    var art: String { "dig_\(rawValue)" }

    /// Economy reward of the find (granted at once).
    var reward: RewardBundle {
        switch self {
        case .coin: return .coins(25)
        case .gem: return .gems(1)
        case .crate: return RewardBundle.coins(60) + .booster(.magnifier, 1)
        case .shard, .key: return .empty
        }
    }

    /// Tools the find gives: a pottery shard refunds brushes, a key opens the bellows cabinet.
    var tools: DigTools {
        switch self {
        case .shard: return DigTools(brushes: 2)
        case .key: return DigTools(bellows: 1)
        default: return DigTools()
        }
    }
}

struct DigPlacedExhibit: Equatable {
    var exhibit: DigExhibit
    var x: Int
    var y: Int
    var w: Int
    var h: Int

    var cells: [Int] {
        var out: [Int] = []
        for j in 0..<h {
            for i in 0..<w { out.append((y + j) * DigRules.width + x + i) }
        }
        return out
    }
}

/// One floor: exhibits, finds and dust depth per cell. Deterministic for (floor, seed).
struct DigFloorLayout: Equatable {
    var floor: Int
    var exhibits: [DigPlacedExhibit]
    var finds: [Int: DigFind]
    /// Dust layers per cell (1...3).
    var depth: [Int]

    func exhibitIndex(at cell: Int) -> Int? { exhibits.firstIndex { $0.cells.contains(cell) } }

    /// Brushes to clear every cell (upper bound of a floor).
    var fullClearCost: Int { depth.reduce(0, +) }

    static func make(floor: Int, seed: UInt64) -> DigFloorLayout {
        let w = DigRules.width, h = DigRules.height
        var rng = CoreRNG(seed: seed &+ UInt64(max(0, floor) + 1) &* 0x9E3779B97F4A7C15)
        var occupied = [Bool](repeating: false, count: w * h)
        var placed: [DigPlacedExhibit] = []
        let counts = DigRules.exhibitsPerFloor
        let n = counts[min(max(0, floor), counts.count - 1)]
        let all = DigExhibit.allCases
        for k in 0..<n {
            let ex = all[(max(0, floor) * 3 + k) % all.count]
            let ew = ex.size.w, eh = ex.size.h
            func fits(_ x: Int, _ y: Int) -> Bool {
                for j in 0..<eh {
                    for i in 0..<ew where occupied[(y + j) * w + x + i] { return false }
                }
                return true
            }
            var spot: (x: Int, y: Int)? = nil
            for _ in 0..<200 {
                let x = rng.int(w - ew + 1), y = rng.int(h - eh + 1)
                if fits(x, y) { spot = (x, y); break }
            }
            if spot == nil {
                scan: for y in 0...(h - eh) {
                    for x in 0...(w - ew) where fits(x, y) { spot = (x, y); break scan }
                }
            }
            guard let s = spot else { continue }
            let p = DigPlacedExhibit(exhibit: ex, x: s.x, y: s.y, w: ew, h: eh)
            for c in p.cells { occupied[c] = true }
            placed.append(p)
        }
        var free = (0..<(w * h)).filter { !occupied[$0] }
        var finds: [Int: DigFind] = [:]
        let pool: [DigFind] = [.coin, .coin, .gem, .shard, .shard, .key]
        let findCount = floor == 0 ? 3 : 4
        for k in 0..<findCount where !free.isEmpty {
            let cell = free.remove(at: rng.int(free.count))
            finds[cell] = k == 3 ? .crate : pool[rng.int(pool.count)]
        }
        let depthTable = [1, 2, 2, 3]
        let depth = (0..<(w * h)).map { _ in depthTable[rng.int(depthTable.count)] }
        return DigFloorLayout(floor: floor, exhibits: placed, finds: finds, depth: depth)
    }
}

enum DigRules {
    static let width = 6
    static let height = 6
    static var cellCount: Int { width * height }
    static let defaultFloors = 7
    /// Exhibits per floor (the last value repeats for extra floors).
    static let exhibitsPerFloor = [2, 2, 3, 3, 3, 4, 4]
    /// Grand prize of the last floor (skins.json, sellable false).
    static let grandSkin = "leg_archaeologist_scarab"

    static func floors(_ e: LiveEventDef) -> Int { min(12, max(1, e.int("floors", defaultFloors))) }
    static func brushesPerWin(_ e: LiveEventDef) -> Int { max(1, e.int("brushes_per_win", 2)) }
    static func startBrushes(_ e: LiveEventDef) -> Int { max(0, e.int("start_brushes", 5)) }
    static func packSize(_ e: LiveEventDef) -> Int { max(1, e.int("pack_brushes", 15)) }
    static func packGems(_ e: LiveEventDef) -> Int { max(1, e.int("pack_gems", 60)) }
    static func packLimit(_ e: LiveEventDef) -> Int { max(0, e.int("pack_limit", 5)) }
    /// Coins per brush earned after the last floor (and for leftovers).
    static func leftoverCoins(_ e: LiveEventDef) -> Int { max(0, e.int("leftover_coins", 5)) }
    /// Same layouts for everyone (and every year) unless RC sets `layout_seed`.
    static func seed(_ e: LiveEventDef) -> UInt64 { RaceBots.fnv1a("dig|" + (e.string("layout_seed") ?? "storeroom")) }

    /// Economy reward of floor `k` (1-based).
    static func floorReward(_ k: Int, floors: Int) -> RewardBundle {
        if k >= floors { return RewardBundle.pack(.gold) + .gems(20) + .skin(grandSkin) }
        switch k {
        case 1: return .coins(150)
        case 2: return .booster(.ladybug, 1)
        case 3: return .pack(.common)
        case 4: return .gems(10)
        case 5: return .pack(.rare)
        case 6: return RewardBundle.coins(400) + .booster(.magnifier, 2)
        default: return .coins(250)
        }
    }

    /// Tool bonus of floor `k` (helps with the next, bigger floors).
    static func floorTools(_ k: Int, floors: Int) -> DigTools {
        if k >= floors { return DigTools() }
        switch k {
        case 1: return DigTools(brushes: 5)
        case 2: return DigTools(golden: 1)
        case 3: return DigTools(brushes: 8)
        case 4: return DigTools(bellows: 1)
        case 5: return DigTools(brushes: 8, golden: 1)
        case 6: return DigTools(brushes: 10, bellows: 1)
        default: return DigTools(brushes: 8)
        }
    }
}

/// What one brush / golden brush stroke uncovered.
struct DigOutcome: Equatable {
    var clearedCells: [Int] = []
    var finds: [DigFind] = []
    var newlyOutlined: [Int] = []
    var exhibitsFound: [Int] = []
    var floorCompleted = false
}

/// Pure field rules (no economy): used by LiveEvents and the tests.
enum DigEngine {
    static func isCleared(_ cell: Int, _ s: DigProgress, _ l: DigFloorLayout) -> Bool {
        cell >= 0 && cell < l.depth.count && s.layers(cell) >= l.depth[cell]
    }

    /// Brushes `layers` off each cell (clamped) and records finds / outlines / found exhibits.
    static func brush(_ cells: [Int], layers: Int, state s: inout DigProgress, layout l: DigFloorLayout) -> DigOutcome {
        if s.brushed.count != l.depth.count { s.brushed = Array(repeating: 0, count: l.depth.count) }
        var out = DigOutcome()
        for c in cells where c >= 0 && c < l.depth.count {
            let before = s.brushed[c]
            guard before < l.depth[c] else { continue }
            s.brushed[c] = min(l.depth[c], before + max(1, layers))
            if s.brushed[c] >= l.depth[c] {
                out.clearedCells.append(c)
                if let f = l.finds[c], !s.collected.contains(c) {
                    s.collected.append(c)
                    out.finds.append(f)
                }
            }
        }
        for (i, ex) in l.exhibits.enumerated() where !s.found.contains(i) {
            let cleared = ex.cells.filter { isCleared($0, s, l) }.count
            if cleared > 0 && !s.outlined.contains(i) {
                s.outlined.append(i)
                out.newlyOutlined.append(i)
            }
            if cleared == ex.cells.count {
                s.found.append(i)
                out.exhibitsFound.append(i)
            }
        }
        if let hint = s.hintCell, isCleared(hint, s, l) { s.hintCell = nil }
        out.floorCompleted = !l.exhibits.isEmpty && s.found.count >= l.exhibits.count
        return out
    }

    /// The 3x3 block around `center` (clipped to the field).
    static func area3x3(_ center: Int) -> [Int] {
        let w = DigRules.width, h = DigRules.height
        let cx = center % w, cy = center / w
        var out: [Int] = []
        for y in max(0, cy - 1)...min(h - 1, cy + 1) {
            for x in max(0, cx - 1)...min(w - 1, cx + 1) { out.append(y * w + x) }
        }
        return out
    }

    /// Exhibit the bellows reveal: the first one that is neither found nor outlined.
    static func bellowsTarget(_ s: DigProgress, _ l: DigFloorLayout) -> Int? {
        l.exhibits.indices.first { !s.found.contains($0) && !s.outlined.contains($0) }
    }

    /// Cell the magnifier points at: an uncovered cell of the first exhibit not found yet.
    static func hintTarget(_ s: DigProgress, _ l: DigFloorLayout) -> Int? {
        for (i, ex) in l.exhibits.enumerated() where !s.found.contains(i) {
            if let c = ex.cells.first(where: { !isCleared($0, s, l) }) { return c }
        }
        return nil
    }
}

// MARK: - Board rules

enum BoardTile: String, CaseIterable {
    case start, plain, coin, gem, pack, chest, arrow, trap, star, heart, mystery, double, back, key, dice

    var art: String { "board_\(rawValue)" }
}

/// One dice move (for the animation and the toast).
struct BoardMove: Equatable {
    var roll: Int
    var doubled: Bool
    var steps: Int
    var from: Int
    /// Tile the dice count lands on (before a shortcut / step back).
    var landed: Int
    /// Final tile.
    var to: Int
    var tile: BoardTile
    var lapsCompleted: Int
    var extraRoll: Bool
    /// Reward of the tile itself (mystery / key chest included); lap rewards are granted as tiers.
    var reward: RewardBundle
    /// Coins lost on a trap.
    var coinsLost: Int = 0
    /// Roll multiplier used (x1/x2/x3/x5/x10): rolls spent and the tile reward / trap loss multiplied.
    /// Movement and lap rewards are never multiplied.
    var multiplier: Int = 1
}

/// Roll multiplier (Igor, Dec 11: x2, x3, x5, x10; x10 from 50 rolls in hand).
enum BoardMultiplier {
    static let all = [1, 2, 3, 5, 10]
    /// Rolls the player must hold for a multiplier to be offered.
    static func unlockRolls(_ m: Int) -> Int { m == 10 ? 50 : m }
    static func available(rolls: Int) -> [Int] { all.filter { rolls >= unlockRolls($0) } }
}

enum BoardRules {
    /// The loop, clockwise from the start (8x8 ring = 28 tiles). Review round 8: no blank tiles; the three
    /// `.plain` tiles (2, 10, 22) became heart / coin / coin (+1 life, +30 coins: a small bonus on ~1 in 9 rolls).
    static let path: [BoardTile] = [
        .start, .coin, .heart, .gem, .mystery, .trap, .arrow, .coin,
        .double, .pack, .coin, .heart, .dice, .back, .chest,
        .coin, .key, .star, .arrow, .trap, .mystery, .gem,
        .coin, .key, .coin, .dice, .back, .chest
    ]
    /// Arrow tile -> target tile.
    static let shortcuts: [Int: Int] = [6: 10, 18: 23]
    static let backSteps = 3
    static let keysForChest = 3
    static let trapCoins = 25
    static let ring = 8
    static let defaultLaps = 15
    static let valentineTheme = "valentine"
    static let valentineTitleKey = "event.theme.valentine"
    /// Valentine edition grand prize (skins.json, sellable false).
    static let valentineSkin = "leg_valentine_ladybug"
    /// Coins for each lap after the goal.
    static let extraLapCoins = 100

    static func lapsGoal(_ e: LiveEventDef) -> Int { max(1, e.int("laps", defaultLaps)) }
    static func rollsPerWin(_ e: LiveEventDef) -> Int { max(1, e.int("rolls_per_win", 1)) }
    static func startRolls(_ e: LiveEventDef) -> Int { max(0, e.int("start_rolls", 3)) }
    static func packSize(_ e: LiveEventDef) -> Int { max(1, e.int("pack_rolls", 5)) }
    static func packGems(_ e: LiveEventDef) -> Int { max(1, e.int("pack_gems", 40)) }
    static func packLimit(_ e: LiveEventDef) -> Int { max(0, e.int("pack_limit", 5)) }
    static func isValentine(_ e: LiveEventDef) -> Bool { e.theme == valentineTheme }

    /// Grid position (column, row) of tile `i` on the 8x8 ring: bottom row left -> right, up the right
    /// side, top row right -> left, down the left side.
    static func gridPosition(_ i: Int) -> (col: Int, row: Int) {
        let n = ring - 1
        let k = ((i % path.count) + path.count) % path.count
        if k <= n { return (k, n) }
        if k <= 2 * n { return (n, n - (k - n)) }
        if k <= 3 * n { return (n - (k - 2 * n), 0) }
        return (0, k - 3 * n)
    }

    static func tileReward(_ t: BoardTile) -> RewardBundle {
        switch t {
        case .coin: return .coins(30)
        case .gem: return .gems(1)
        case .pack: return .pack(.common)
        case .chest: return RewardBundle.coins(80) + .booster(.magnifier, 1)
        case .star: var r = RewardBundle(); r.stars = 2; return r
        case .heart: var r = RewardBundle(); r.lives = 1; return r
        default: return .empty
        }
    }

    /// Reward of lap `k` (1-based); escalates, the goal lap is the grand prize.
    static func lapReward(_ k: Int, goal: Int, valentine: Bool) -> RewardBundle {
        if k >= goal {
            var r = RewardBundle.pack(.gold) + .gems(valentine ? 30 : 60)
            if valentine { r = r + .skin(valentineSkin) }
            return r
        }
        if k % 5 == 0 { return RewardBundle.pack(.rare) + .gems(10) }
        if k % 4 == 0 { return .pack(.common) }
        if k % 3 == 0 { return .gems(5) }
        if k % 2 == 0 { return .booster(BoosterID.legacy[(k / 2) % BoosterID.legacy.count], 1) }
        return .coins(80 + 20 * k)
    }
}

/// Pure board movement (no economy): used by LiveEvents and the tests.
enum BoardEngine {
    static func move(state s: inout DiceBoardProgress, roll: Int) -> BoardMove {
        let n = BoardRules.path.count
        let doubled = s.doubleNext
        s.doubleNext = false
        let steps = max(1, roll) * (doubled ? 2 : 1)
        let from = ((s.position % n) + n) % n
        var laps = (from + steps) / n
        var pos = (from + steps) % n
        let landed = pos
        let tile = BoardRules.path[pos]
        var reward = RewardBundle.empty
        var extra = false
        switch tile {
        case .arrow:
            if let target = BoardRules.shortcuts[pos] {
                if target < pos { laps += 1 }
                pos = target
            }
        case .back:
            pos = max(0, pos - BoardRules.backSteps)
        case .double:
            s.doubleNext = true
        case .dice:
            extra = true
        case .key:
            s.keys += 1
            if s.keys >= BoardRules.keysForChest {
                s.keys -= BoardRules.keysForChest
                reward = .pack(.rare)
            }
        case .mystery:
            switch s.rolls % 4 {
            case 0: reward = .coins(50)
            case 1: reward = .gems(2)
            case 2: extra = true
            default: reward = .booster(.ladybug, 1)
            }
        default:
            reward = BoardRules.tileReward(tile)
        }
        s.position = pos
        s.laps += laps
        s.rolls += 1
        s.lastRoll = roll
        return BoardMove(roll: roll, doubled: doubled, steps: steps, from: from, landed: landed, to: pos, tile: tile,
                         lapsCompleted: laps, extraRoll: extra, reward: reward)
    }
}

// MARK: - LiveEvents: dig & board

extension LiveEvents {
    static let tokenEventKinds: [LiveEventType] = [.dig, .board, .merge]

    /// Brushes (dig), dice rolls (board) or gears (merge, LiveEventsMerge.swift) available now.
    func eventTokenCount(_ e: LiveEventDef) -> Int { progress(for: e).tokens }

    /// Creates the field / board and grants the starting tokens (once). Call when the screen opens.
    func startTokenEvent(_ e: LiveEventDef) {
        guard let k = e.kind, LiveEvents.tokenEventKinds.contains(k), e.isActive(at: now) else { return }
        if !isJoined(e) { join(e) }
        let p = progress(for: e)
        if k == .dig && p.dig == nil {
            mutate(e) { q in
                q.dig = DigProgress()
                q.tokens += DigRules.startBrushes(e)
            }
        } else if k == .board && p.board == nil {
            mutate(e) { q in
                q.board = DiceBoardProgress()
                q.tokens += BoardRules.startRolls(e)
            }
        } else if k == .merge && p.merge == nil {
            let seed = MergeRules.seedKey(e)
            mutate(e) { q in
                q.merge = MergeEngine.fresh(seed: seed)
                q.tokens += MergeRules.startGears(e)
            }
        }
    }

    /// A level win: +brushes / +rolls / +gears (coins once the dig is finished).
    func onDigBoardWin(_ e: LiveEventDef) {
        guard let k = e.kind else { return }
        startTokenEvent(e)
        if k == .dig {
            let n = DigRules.brushesPerWin(e)
            if digFinished(e) {
                economy.earn(.coins, n * DigRules.leftoverCoins(e), source: .event)
                return
            }
            mutate(e) { q in
                q.tokens += n
                q.tokensEarned += n
            }
        } else {
            let n = k == .merge ? MergeRules.gearsPerWin(e) : BoardRules.rollsPerWin(e)
            mutate(e) { q in
                q.tokens += n
                q.tokensEarned += n
            }
        }
    }

    /// Gem price / size / remaining packs of the token pack of `e`.
    func tokenPackGems(_ e: LiveEventDef) -> Int {
        switch e.kind {
        case .dig: return DigRules.packGems(e)
        case .merge: return MergeRules.packGems(e)
        default: return boardPackGems(e)
        }
    }
    func tokenPackSize(_ e: LiveEventDef) -> Int {
        switch e.kind {
        case .dig: return DigRules.packSize(e)
        case .merge: return MergeRules.packSize(e)
        default: return boardPackRolls(e)
        }
    }
    func tokenPacksLeft(_ e: LiveEventDef) -> Int {
        let limit: Int
        switch e.kind {
        case .dig: limit = DigRules.packLimit(e)
        case .merge: limit = MergeRules.packLimit(e)
        default: limit = boardPackLimit(e)
        }
        return max(0, limit - progress(for: e).tokenPacksBought)
    }

    /// Buys brushes / rolls for gems (no App Store product; capped per event). False when gems are short.
    @discardableResult
    func buyTokenPack(_ e: LiveEventDef) -> Bool {
        guard let k = e.kind, LiveEvents.tokenEventKinds.contains(k), e.isActive(at: now), tokenPacksLeft(e) > 0 else { return false }
        if k == .dig && digFinished(e) { return false }
        guard economy.spend(.gems, tokenPackGems(e), item: k == .dig ? "dig_brushes" : (k == .merge ? "merge_gears" : "board_rolls")) else { return false }
        startTokenEvent(e)
        let size = tokenPackSize(e)
        mutate(e) { q in
            q.tokens += size
            q.tokenPacksBought += 1
        }
        Analytics.log(.eventTokenPack(eventId: e.id, eventType: k.rawValue, gems: tokenPackGems(e), size: size,
                                      packNumber: progress(for: e).tokenPacksBought))
        return true
    }

    // MARK: Bag of rolls (IAP board_rolls)

    /// The board event running now (the board_rolls bag is sold only while one runs).
    var activeBoardEvent: LiveEventDef? { activeEvents(of: .board).first }

    /// Adds bought rolls (IAP board_rolls) to the active board event. False when no board event runs
    /// (StoreService then grants `ProductID.boardRollsFallbackGems` gems instead).
    @discardableResult
    func grantPurchasedBoardRolls(_ n: Int) -> Bool {
        guard n > 0, let e = activeBoardEvent else { return false }
        startTokenEvent(e)
        mutate(e) { q in q.tokens += n }
        Analytics.log(name: "event_tokens_iap", params: ["event_id": e.id, "event_type": LiveEventType.board.rawValue,
                                                         "size": n, "rolls_left": eventTokenCount(e)])
        return true
    }

    // MARK: Dig

    func digState(_ e: LiveEventDef) -> DigProgress { progress(for: e).dig ?? DigProgress() }

    func digLayout(_ e: LiveEventDef, floor: Int? = nil) -> DigFloorLayout {
        let f = floor ?? min(digState(e).floor, DigRules.floors(e) - 1)
        return DigFloorLayout.make(floor: f, seed: DigRules.seed(e))
    }

    func digFinished(_ e: LiveEventDef) -> Bool { digState(e).floor >= DigRules.floors(e) }

    private func canDig(_ e: LiveEventDef) -> Bool {
        e.kind == .dig && e.isActive(at: now) && !digFinished(e)
    }

    /// One brush stroke on `cell` (1 brush, 1 layer). Nil when no brush, the cell is clean or the event is over.
    func digTap(_ e: LiveEventDef, cell: Int) -> DigOutcome? {
        guard canDig(e), eventTokenCount(e) >= 1 else { return nil }
        startTokenEvent(e)
        let layout = digLayout(e)
        guard cell >= 0, cell < layout.depth.count, !DigEngine.isCleared(cell, digState(e), layout) else { return nil }
        mutate(e) { $0.tokens -= 1 }
        DailyTaskHook.report(.eventPlay)
        return applyDig(e, cells: [cell], layers: 1, layout: layout)
    }

    /// Golden brush: clears the 3x3 block around `cell` completely. Nil when none left or nothing to clear.
    func digGolden(_ e: LiveEventDef, cell: Int) -> DigOutcome? {
        guard canDig(e), digState(e).goldenBrushes > 0 else { return nil }
        let layout = digLayout(e)
        let area = DigEngine.area3x3(cell)
        let s = digState(e)
        guard area.contains(where: { !DigEngine.isCleared($0, s, layout) }) else { return nil }
        mutate(e) { q in q.dig?.goldenBrushes -= 1 }
        Analytics.log(.digToolUsed(eventId: e.id, tool: "golden", floor: s.floor + 1))
        return applyDig(e, cells: area, layers: 3, layout: layout)
    }

    /// Bellows: shows the outline of one hidden exhibit. Returns its index.
    func digUseBellows(_ e: LiveEventDef) -> Int? {
        guard canDig(e) else { return nil }
        var s = digState(e)
        let layout = digLayout(e)
        guard s.bellows > 0, let target = DigEngine.bellowsTarget(s, layout) else { return nil }
        s.bellows -= 1
        s.outlined.append(target)
        let updated = s
        mutate(e) { $0.dig = updated }
        Analytics.log(.digToolUsed(eventId: e.id, tool: "bellows", floor: updated.floor + 1))
        return target
    }

    /// Free magnifier (once per floor): points at a hidden exhibit cell.
    func digUseMagnifier(_ e: LiveEventDef) -> Int? {
        guard canDig(e) else { return nil }
        var s = digState(e)
        guard !s.hintUsed, let cell = DigEngine.hintTarget(s, digLayout(e)) else { return nil }
        s.hintUsed = true
        s.hintCell = cell
        let updated = s
        mutate(e) { $0.dig = updated }
        Analytics.log(.digToolUsed(eventId: e.id, tool: "magnifier", floor: updated.floor + 1))
        return cell
    }

    private func applyDig(_ e: LiveEventDef, cells: [Int], layers: Int, layout: DigFloorLayout) -> DigOutcome {
        var s = digState(e)
        let out = DigEngine.brush(cells, layers: layers, state: &s, layout: layout)
        var bundle = RewardBundle()
        var tools = DigTools()
        for f in out.finds {
            bundle = bundle + f.reward
            tools.brushes += f.tools.brushes
            tools.bellows += f.tools.bellows
            tools.golden += f.tools.golden
        }
        s.goldenBrushes += tools.golden
        s.bellows += tools.bellows
        let updated = s
        let extraBrushes = tools.brushes
        mutate(e) { q in
            q.dig = updated
            q.tokens += extraBrushes
        }
        if !bundle.isEmpty { economy.grant(bundle, source: .event) }
        if !out.exhibitsFound.isEmpty {
            Analytics.log(.eventReward(eventId: e.id, tier: "exhibit_f\(s.floor + 1)",
                                       reward: out.exhibitsFound.map { layout.exhibits[$0].exhibit.rawValue }.joined(separator: ",")))
        }
        if out.floorCompleted { completeDigFloor(e) }
        return out
    }

    private func completeDigFloor(_ e: LiveEventDef) {
        let floors = DigRules.floors(e)
        let s = digState(e)
        let k = s.floor + 1
        let tools = DigRules.floorTools(k, floors: floors)
        var next = DigProgress()
        next.floor = k
        next.goldenBrushes = s.goldenBrushes + tools.golden
        next.bellows = s.bellows + tools.bellows
        let nextState = next
        mutate(e) { q in
            q.dig = nextState
            q.tokens += tools.brushes
        }
        Analytics.log(.digFloorComplete(eventId: e.id, floor: k, floors: floors, brushesLeft: eventTokenCount(e)))
        // Floor tier: granted (or held by the clock guard), event_progress / event_complete logged.
        _ = advance(e, by: 1)
        if k >= floors {
            // Everything dug out: leftover brushes become coins (no dead currency).
            let left = eventTokenCount(e)
            if left > 0 {
                mutate(e) { $0.tokens = 0 }
                economy.earn(.coins, left * DigRules.leftoverCoins(e), source: .event)
            }
        }
    }

    func digTiers(_ e: LiveEventDef) -> [EventTier] {
        let floors = DigRules.floors(e)
        return (1...floors).map { k in
            EventTier(id: "floor_\(k)", threshold: k, reward: DigRules.floorReward(k, floors: floors), track: "main")
        }
    }

    // MARK: Board

    func boardState(_ e: LiveEventDef) -> DiceBoardProgress { progress(for: e).board ?? DiceBoardProgress() }

    func boardTiers(_ e: LiveEventDef) -> [EventTier] {
        let goal = BoardRules.lapsGoal(e)
        let valentine = BoardRules.isValentine(e)
        return (1...goal).map { k in
            EventTier(id: "lap_\(k)", threshold: k, reward: BoardRules.lapReward(k, goal: goal, valentine: valentine), track: "main")
        }
    }

    /// Dice value of roll number `index` for this player (deterministic: closing the screen does not re-roll).
    func boardDice(_ e: LiveEventDef, index: Int) -> Int {
        Int(RaceBots.fnv1a("\(e.id)|\(store.state.playerId)|\(index)") % 6) + 1
    }

    /// Rolls the dice (1 roll), moves the token and grants tile / lap rewards. Nil without rolls.
    func rollBoardDice(_ e: LiveEventDef, multiplier: Int = 1) -> BoardMove? {
        let mult = BoardMultiplier.all.contains(multiplier) ? multiplier : 1
        guard e.kind == .board, e.isActive(at: now), eventTokenCount(e) >= BoardMultiplier.unlockRolls(mult) else { return nil }
        startTokenEvent(e)
        var s = boardState(e)
        let lapsBefore = s.laps
        let roll = boardDice(e, index: s.rolls)
        var move = BoardEngine.move(state: &s, roll: roll)
        move.multiplier = mult
        move.reward = move.reward.multiplied(by: mult)
        let updated = s
        let extra = move.extraRoll
        mutate(e) { q in
            q.board = updated
            q.tokens -= mult
            // An extra-roll tile refunds the roll at the same multiplier.
            if extra { q.tokens += mult }
        }
        DailyTaskHook.report(.eventPlay)
        if move.tile == .trap {
            let lose = min(BoardRules.trapCoins * mult, economy.balance(.coins))
            if lose > 0 && economy.spend(.coins, lose, item: "board_trap") { move.coinsLost = lose }
        }
        if !move.reward.isEmpty { economy.grant(move.reward, source: .event) }
        if move.lapsCompleted > 0 {
            let goal = BoardRules.lapsGoal(e)
            let tierLaps = min(goal, updated.laps) - min(goal, lapsBefore)
            if tierLaps > 0 { _ = advance(e, by: tierLaps) }
            let extraLaps = updated.laps - max(lapsBefore, goal)
            if extraLaps > 0 { economy.earn(.coins, extraLaps * BoardRules.extraLapCoins, source: .event) }
            grantBoardMilestones(e)
        }
        Analytics.log(.boardRoll(eventId: e.id, roll: move.roll, multiplier: mult, tile: move.tile.rawValue,
                                 reward: move.reward.isEmpty ? "none" : move.reward.summary, coinsLost: move.coinsLost,
                                 lapsCompleted: move.lapsCompleted, laps: updated.laps, extraRoll: move.extraRoll,
                                 rollsLeft: eventTokenCount(e)))
        return move
    }
}
