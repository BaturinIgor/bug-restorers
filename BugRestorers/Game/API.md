# Game/ API (for the UI author)

Pure Swift, no UI imports (Foundation + Combine for `GameSession`). Reference implementation of the rules, the solver and the generator: `tools/gen_levels.py`. Tests use `@testable import BugRestorers` (rename if the app target differs).

## Species.swift
```swift
enum Species: String, Codable, CaseIterable, Identifiable { case ant, longhorn, bee, caterpillar, scarab, ladybug }
var index: Int                 // allCases index (= speciesIndex in LevelDef.solution)
init?(index: Int)
static let playable: [Species] // no ladybug
var rays: [(dr: Int, dc: Int)] // ray order (see below)
var eatsVarnish: Bool          // false for ant, longhorn
var unlockLevel: Int           // 1, 11, 21, 31, 121; ladybug 6
var nameKey / ruleKey: String  // "species.<raw>.name" / ".rule" for Localizable.xcstrings
```

## Board.swift
```swift
struct Pos: Hashable, Codable { var r: Int; var c: Int; init(r:c:); init(_ r:, _ c:) }
enum SpecialCell: String, Codable { case none, sleeper, crumb, frame, varnish }
struct Cell: Codable, Equatable { var grime: Int?; var layers: Int; var special: SpecialCell; var sleeperSpecies: Species?
    var isClean, isFrame: Bool; static func parseSpecial(_:) -> (SpecialCell, Species?); var specialString: String }
struct Board: Codable, Equatable { let width, height: Int; var cells: [Cell]   // row-major
    init(width:height:cells:); init(level: LevelDef)
    func inBounds(_:) -> Bool; func index(_ p: Pos) -> Int; func pos(_ i: Int) -> Pos
    subscript(_ p: Pos) -> Cell { get set }; var grimeLeft, layersLeft: Int; var isClean: Bool; var allPositions: [Pos] }
```
```swift
// Levels 201+ (spec 02 section 4.1). nil / false / -1 everywhere on levels 1-200.
struct Mechanics: Codable, Equatable { var lockKey: [Int]; var resin: [Bool]; var arrow: [Int]   // -1 or 0 up,1 right,2 down,3 left
    var mold: [Bool]; var grime2: [Int]; var tunnel: [Int]          // per flat index
    init(count:); init?(level: LevelDef); var levelKeys: (locks, resin, arrows, mold, bridges, tunnels) }
Board: var mech: Mechanics?; init(width:height:cells:mech: = nil)
    func isLocked(_ i: Int) -> Bool        // lock cell whose key still has grime
    func isKey(_ i: Int) -> Bool           // key of a lock (draw while it has grime)
    func secondColor(_ i: Int) -> Int?     // two-tone cell
    func tunnelPartner(_ i: Int) -> Int?   // tunnel cell (a clean cell)
```
Drawing a cell: `special == .frame` → frame piece (no painting, no grime). Otherwise painting pixel underneath; if `grime != nil` draw grime colour `grime` (palette in spec 2), darker with cracks if `layers == 2`; sleeper / crumb / varnish markers **only while grime != nil** (the special stays on the cell after clearing).

**Levels 201+ (render on top of the cell, see spec 02 section 4.1 "Отрисовка"):** lock = padlock while `isLocked(i)`; key = small golden key while it has grime; `mech.resin[i]` = amber drop; `mech.arrow[i] >= 0` = arrow glyph pointing that way; `mech.mold[i]` = fuzzy rim; `secondColor(i) != nil` = tile split diagonally (top-left primary, bottom-right second colour); `tunnelPartner(i) != nil` = dark hole with a coloured ring (same ring colour for both cells of a pair) drawn over the painting (no grime there). A minimal version lives in `UI/BoardCanvas.swift`, `// MARK: - Special cells 201+` (`BoardRenderer.drawSpecialCells201`).

## Rules.swift
```swift
enum Rules {
  static func cellsToEat(board: Board, species: Species, at: Pos) -> [Pos]   // [] = illegal (shake)
  @discardableResult static func apply(board: inout Board, cells: [Pos]) -> MoveOutcome
  static func hasLegalMove(board: Board, charges: [Species: Int]) -> Bool
  static func groups(board: Board) -> [[Pos]]           // 8-connected same-colour groups (= pieces)
  static func group(board: Board, containing: Pos) -> [Pos]
  static func betterTap(board: Board, species: Species, at: Pos) -> Pos?   // bee/scarab: neighbour that eats more (preview mark only)
  static func stars(moves: Int, par: Int) -> Int        // 3 if <= par, 2 if <= par+1, else 1
}
struct MoveOutcome: Equatable { var eaten: [Pos]; var cleared: [Pos]; var freedSleepers: [Species]; var crumbs: Int
    var hardened: [Pos] = []   // 201+: mould cells that got a 2nd layer (animate after the eat animation)
    var unlocked: [Pos] = []   // 201+: lock cells opened by this move (padlock opens)
    var feedback: EatFeedback }
Rules.cellsToEatMech(board:species:at:) / Rules.moldHardens(board:cells:)   // used by cellsToEat / apply when board.mech != nil                         // .yum at >= 6 eaten, .glutton at >= 10
enum EatFeedback { case none, yum, glutton }
```
**Animation order = order of `eaten`** (70 ms per cell): tapped cell first, then each ray walking outward from the tap, rays one after the other:
- ant: left, right · longhorn: up, down · bee: NE, NW, SE, SW · scarab: left, right, up, down
- caterpillar: BFS from the tap, neighbour order up, right, down, left (cells at the same distance appear together)
- ladybug: only the tapped cell (any colour, also varnish).

Rays follow the tapped colour (layers ignored), stop at another colour, clean or frame cell; for ant/longhorn also before varnish (and tapping varnish with them is illegal). Levels 201+: rays and the caterpillar stop before a locked cell; a ray stops after a resin cell, turns at an arrow cell, jumps through a tunnel (the next `eaten` cell can be far away: teleport the bug), passes two-tone cells of either colour; tapping a locked or two-tone cell is illegal (ladybug: any grime cell). `apply` uses `cells[0]` as the tap (mould). Pieces of one colour may touch, so a ray can run on into the next piece: the order of moves matters. `cleared` ⊆ `eaten` (2-layer cells lose a layer but stay). Crunch pitch can rise with the index in `eaten`.

## LevelModel.swift
```swift
struct LevelDef: Codable, Equatable { id, paintingId, fragment (0 TL,1 TR,2 BL,3 BR), width, height, grime, layers,
    special, charges [String: Int], par, solution [[speciesIndex, r, c]], difficulty (0/1/2), newMechanic: String?, var seed: Int? = nil,
    var locks: [[Int]]? = nil      // [key, lock, lock...]   (201+; all optional, absent in 1-200 and older files)
    var resin: [Int]?, arrows: [[Int]]? ([flat, dir]), mold: [Int]?, bridges: [[Int]]? ([flat, colour2]), tunnels: [[Int]]? ([a, b])
    var typedCharges: [Species: Int]; var squad: [Species]; var solutionMoves: [(species: Species, pos: Pos)]
    static func paintingIndex(forLevel:) -> Int; static func fragment(forLevel:) -> Int }
final class LevelStore { static let shared; var levels: [LevelDef]; var count: Int; var loadError: String?
    func level(_ id: Int, paintingIds: [String] = []) -> LevelDef }   // never fails: generator fallback
```
`newMechanic` keys: ant(1), ladybug(6), longhorn(11), undo(15), bee(21), caterpillar(31), double(41), sleeper(61), crumb(81), frame(101), scarab(121), varnish(141), lock(201), resin(251), arrow(301), mold(351), bridge(401), tunnel(451). The UI maps each to `tut.<key>` (texts in spec 02 section 12). `LevelStore` holds 500 levels. `difficulty` 1 = orange "hard" badge, 2 = red "very hard" (reward x2).

## Paintings.swift
```swift
struct RGB { r, g, b: Double; init(hex:) }        // SwiftUI: Color(red: c.r, green: c.g, blue: c.b)
enum Hall: String { renaissance, baroque, dutch_golden_age, ukiyo_e, romanticism, impressionism, post_impressionism, modern,
                   russian_classics, islamic_art, chinese_painting, art_nouveau; nameKey }   // 125 campaign paintings
struct Painting: Codable, Identifiable { id, titleEn, titleRu, author, authorRu?, year, hall, factEn, factRu, width, height,
    palette, pixels, placeholder: Bool?
    var hallKind: Hall?; func title(ru:), fact(ru:), authorName(ru:)
    func color(x:y:) -> RGB; func resampled(width:height:) -> [RGB]   // full painting (complete screen, gallery, share)
    func fragmentPixels(fragment:width:height:) -> [RGB]; func fragmentPixels(for: LevelDef) -> [RGB] }
final class PaintingStore { static let shared; paintings; func painting(id:), painting(forLevel:), paintings(in:) }
```
Fragment mapping: the 20x20 source is resampled nearest-neighbour to 2W x 2H for **that level's** W,H and the level shows quadrant `(fragment % 2, fragment / 2)`; cell (r,c) → source pixel `((fy*H+r)*20/(2H), (fx*W+c)*20/(2W))`. Fragments of one painting can come from different bands (e.g. levels 9-12 are 6x6 and 7x7), so the 4 fragments do not tile pixel-exactly: show the source 20x20 (`resampled`) on the "Restoration complete" screen. All current entries have `placeholder: true` (procedural stand-ins; replace via `tools/pixelize.py`).

## Solver.swift
```swift
struct SolverAbort: Error {}
struct SolverStep { species: Int; tap: Int }
final class Solver {
  init(width:height:varnish:allowed:nodeLimit:mech: = nil); convenience init(board: Board, species: [Species], nodeLimit: = 200_000)   // takes board.mech
  func bite(_ part:, _ sp:, _ tap:, _ eaten:) -> Part              // one move on a part incl. mould hardening
  var nodeLimit: Int; var nodes: Int
  func bestUnlimited(_ board: Board) throws -> (par: Int, usage: [Int], solution: [[Int]])?   // optimal, charges ignored
  func bestWith(_ board: Board, charges: [Int]) throws -> [[Int]]?                           // cheapest within charges
  func feasible(_ board: Board, charges: [Int]) throws -> Bool
  func isDeadEnd(board: Board, charges: [Species: Int]) -> Bool    // sleepers under grime count as freed; ladybug ignored
  static func chargeVector(_ charges: [Species: Int], extra: [Species] = []) -> [Int]   // 5 counts, species index order
  static func remainingSleepers(_ board: Board) -> [Species]
  // round 3 ("the star is lost silently")
  static let starCheckNodeLimit = 20_000, reviewNodeLimit = 400_000
  func canFinish(_ board: Board, charges: [Int]?, within budget: Int) throws -> Bool   // clear in <= budget moves? (nil = unlimited)
  func bestWithin(_ board: Board, charges: [Int]?, budget: Int) throws -> [[Int]]?     // optimal solution of <= budget moves
  func threeStarsReachable(board: Board, charges: [Species: Int], moves: Int, par: Int) -> Bool?   // nil = node limit
}
```
Exact minimum-move search (IDA*, per same-colour group, lower bound from cells no move can eat together). Throws `SolverAbort` past `nodeLimit`; `isDeadEnd` uses 20 000 nodes and answers false when it runs out. Keep one instance per level (caches). Moves are `[speciesIndex, r, c]` like `LevelDef.solution`.

## Generator.swift
```swift
struct SplitMix64 { var state: UInt64; init(seed:); mutating func next() -> UInt64; mutating func int(_ n: Int) -> Int }
struct GenParams { width, height, species, piecesMin/Max, slack, densityMin/Max (%), colors, touchPct (%), combo: Bool, guest: Species? (levels 4-20: one-move caterpillar that lays the combo piece),
                   doubles/sleepers/crumbs/varnish Min/Max, frameShape, difficulty,
                   locks/resin/arrows/mold/bridges/tunnels Min/Max (201+), var hasMechanics: Bool }
struct GeneratedLevel { width, height, grime, layers, special, charges, par, solution, difficulty, mech: Mechanics?
                        func levelDef(id:paintingId:fragment:newMechanic:seed:) -> LevelDef }
Generator.levelCount (500); Generator.Mechanic; Generator.mechanics(forLevel:) -> [(mechanic, min, max)]
enum Generator {
  static func params(forLevel: Int) -> GenParams; static func dailyParams() -> GenParams
  static func dailySeed(for: Date, timeZone: = UTC) -> UInt64           // yyyymmdd
  static func generate(params:seed:) -> GeneratedLevel?
  static func makeLevel(id:paintingId:fragment:params:seed:) -> LevelDef?
  static func dailyLevel(date:paintingId:) -> LevelDef?                 // 8x8, id 0
  static func frameCells(shape:width:height:) -> [Int]
}
```
Same seed + params → same level as Python (par, solution and charges come from `Solver`). Charges = species of the optimal solution + `slack` (3 / 2 / 1 by band, never 0); sleepers add on top. Campaign levels come from JSON (seeds were picked by the tuner), not from `params(forLevel:)` + a formula. A daily level takes well under a second on device (one solver run per attempt, a few hundred nodes).

## Hint.swift
```swift
struct HintMove: Equatable { species: Species; pos: Pos; fromSolution: Bool }
enum Hint { static func expectedSets(level:) -> [Set<Pos>]; static func next(board:charges:level:expected:solver:) -> HintMove?
             static func solved(board:charges:solver:) -> HintMove?; static func greedy(board:charges:) -> HintMove? }
```
Order: stored solution move (if its piece is intact) → first move of the solver's cheapest solution with the charges left → greedy.
Prefer `GameSession.hint()`.

## GameSession.swift
```swift
@MainActor final class GameSession: ObservableObject {
  enum Phase: Equatable { case playing, animating, won(stars: Int), failed }
  static let coinsPerCrumb = 5
  init(level: LevelDef, bonusSpecies: Species? = nil, ladybugCharges: Int = 0, freeUndos: Int? = nil,
       delegate: GameSessionDelegate? = nil, now: Date = Date())
  @Published private(set) phase, board, boardBeforeMove: Board?, charges: [Species: Int], moves, lastOutcome: MoveOutcome?,
             freeUndosLeft, coinsCollected, history: [MoveRecord], isDeadEnd: Bool
  static func defaultFreeUndos(levelId: Int) -> Int   // 3 up to level 60, then 1; id 0 (daily / event): 1
  @Published var selectedSpecies: Species?
  let level; weak var delegate; let bonusSpecies: Species?; let startDate; continuesUsed; boostersUsed: [String]
  var squad: [Species]; func chargeCount(_:) -> Int; var par, cellsLeft, durationSec, chargesLeft, currentStars: Int; var canUndo: Bool
  func start()                                    // once, when the board appears (level_start)
  func preview(at: Pos) -> [Pos]                  // press-and-hold preview (cells the selected bug would eat)
  func betterTap(at: Pos) -> Pos?                 // bee/scarab: neighbour that would eat more (mark it, never move the tap)
  @discardableResult func select(_: Species) -> Bool          // false if 0 charges (show rule tooltip anyway)
  @discardableResult func play(at: Pos) -> MoveOutcome?       // nil = illegal tap -> shake
  func finishMove()                               // call after the eat animation
  @discardableResult func undo(paid: Bool = false) -> Bool    // free undos first (defaultFreeUndos), else needs paid
  func grantCharges(_: Species, count: Int, isContinue: Bool = false)  // continue (+3 ladybug), inventory booster
  func hint() -> HintMove?
  func restart()
  var shareSpeciesSequence: [Species]
  // round 3: live star check + "Where did I lose a move?"
  @Published private(set) var starSlipCount: Int          // +1 on the settled move that put 3 stars out of reach
  @Published private(set) var threeStarsReachable: Bool
  private(set) var starSlipMove: Int?; var starCheckEnabled: Bool   // UI: RC star_slip_hint_enabled, off on levels 1-3
  func starLossReview() -> StarLossReview?               // win screen < 3 stars; nil = nothing lost / not found
}
struct MoveRecord { index, species, pos, cellsEaten, wasted }   // wasted = did not eat a whole group
struct StarLossReview: Equatable { moveIndex (1-based), board (before it), played: MoveRecord, playedCells: [Pos],
                                   better: HintMove?, betterCells: [Pos], optimalLeft: Int? }
@MainActor protocol GameSessionDelegate: AnyObject   // all optional (default no-ops)
  gameSessionDidStart · didMove(MoveRecord) · didWin(stars) · gameSessionDidFail · didCollectCoins(Int)
  didFreeSleeper(Species) · didUndo(free: Bool) · didGrantCharges(Species, count)
```
Move flow: `play(at:)` updates `board` immediately and sets `.animating`; render grime from `boardBeforeMove` and remove cells one by one in `outcome.eaten` order (a 2-layer cell turns 1-layer instead of vanishing — check `board[p].grime`), show freed sleepers jumping to the squad (`outcome.freedSleepers`, charges already added), crumbs → coin fly (`didCollectCoins` fires during `play`), then call `finishMove()` → `.playing`, `.won(stars)` or `.failed`. Input is blocked while `.animating`.

Dead end: after every settled move (`finishMove`, `undo`, `grantCharges`, `restart`, `start`) the session asks the solver whether the remaining bug charges can still clear the board (sleepers still under grime counted as freed, ladybugs ignored). If not, `isDeadEnd == true`: show the banner with "Undo move" / "Ladybug" at once. It is false while animating, won or failed. Failure itself is unchanged: no legal move left.

Star check (round 3): after `finishMove` (and quietly after `undo` / `grantCharges`) the session asks `Solver.threeStarsReachable` (20 000 nodes, same charge rules as the dead end) whether `par - moves` moves can still clear the board. When 3 stars were reachable before the move and are not now (and it is no dead end), `starSlipCount` goes up: show the "star is slipping - undo?" toast. Unknown (node limit) keeps the old value. `starLossReview()` binary-searches the undo snapshots for the first move after which `moves + optimal rest > par` (400 000 nodes per run) and returns the board before it with the optimal move instead.

Input (spec 3): touch down = `preview(at:)` + `betterTap(at:)`; release on the same cell = `play(at:)`; moving the finger off the cell cancels.

Bonus charge: pass the species chosen by the album rule (level 3+, highest level wins, max 1 per level, RC `species_bonus_enabled`); it is ignored if the level does not use that species. Ladybug from inventory: call `grantCharges(.ladybug, count: 1)` and take the booster in Economy. Failure = no legal move with current charges while grime remains; the fail screen offers "+3 ladybug" (`grantCharges(.ladybug, count: 3, isContinue: true)`) or ladybug boosters the player owns. Each crumb pays once per session even if the move is undone.

---

# v2 APIs (docs 09 + 10, agent A) — contract for UI/ and App/

## LevelModel / bosses
```swift
LevelDef += var boss: Bool? = nil            // JSON key "boss": true on the 26 boss levels (absent elsewhere)
LevelDef.isBoss: Bool                        // boss ?? false
struct BossLevelsConfig: Codable, Equatable { fixed: [Int] = [30, 45]; every = 25; from = 75; extraEvery = 40; extraFrom = 220
    func contains(_ level: Int) -> Bool; func levels(upTo: Int) -> [Int]; static let standard }   // RC boss_levels JSON keys
Generator.isBossLevel(_ id: Int) -> Bool    // BossLevelsConfig.standard
```
Boss levels are generated with slack 0 (charges = the species of the optimal solution; sleepers still add charges)
except the ones that were already hard enough (doc 09 §3 rule 5). Level 30 is the teaching boss.

## Booster rules in a level (`GameSession`)
```swift
struct PreLevelBoosters: Equatable { var anthill = false; var net = false; var mercy = false; var tryOnSkinId: String? = nil
                                     static let none }
GameSession.init(level:bonusSpecies:ladybugCharges:freeUndos:delegate:now:preBoosters: PreLevelBoosters = .none)
let preBoosters: PreLevelBoosters
private(set) var anthillGranted: [Species]   // the 2 species that got +1 (most frequent in the squad's optimal solution;
                                             // ties: ant, longhorn, bee, caterpillar, scarab) — show "who got it"
private(set) var mercyGranted: Species?      // boss mercy +1 charge (same rule, first species)
var netArmed: Bool                           // net on and no continue used yet
private(set) var netTriggered: Bool          // set on a win in par + 1 moves with netArmed: stars = 3 -> Economy.consumeNet
var effectivePar: Int                        // par + 1 while netArmed (top-bar stars, star-slip check)
func xray(count: Int = 2, nodeLimit: Int = 400_000) -> XRayResult?   // nil = solver ran out -> show plain hint, do not charge
struct XRayResult: Equatable { moves: [HintMove] /*1...2 optimal moves in order*/; threeStarsLost: Bool /*"Звезда уже ушла"*/ }
func vacuumCells(topLeft: Pos) -> [Pos]      // grime cells in the 3x3 frame (clamped into the board)
func vacuumBestTopLeft() -> Pos              // frame with most cells cleared (initial frame position)
@discardableResult func useVacuum(topLeft: Pos) -> MoveOutcome?   // 1 layer off every grime cell in 3x3 (locks, varnish,
                                             // bridges too), mould does not harden; counts 1 move; .animating like play
func rainbowColors() -> [Int]                // grime colours on the board (incl. second colours of bridges)
func rainbowCells(color: Int) -> [Pos]
@discardableResult func useRainbow(color: Int) -> MoveOutcome?    // 1 layer off every cell of that colour; 1 move
var rescueInfo: RescueInfo                   // cellsLeft, totalCells, pctCleared (0...100), near (<= 5 cells or <= 10%)
func rescueSpeciesOrder() -> [Species]       // species by their best move right now (most cells first)
func rescuePreview(_ p: RescuePackage) -> [(species: Species, count: Int)]   // what "Save the attempt" would give
func ghostMove(for species: Species) -> [Pos]                                 // best move cells (ghost preview)
@discardableResult func applyRescue(_ p: RescuePackage) -> [(species: Species, count: Int)]
                                             // revives a failed session, continuesUsed += 1 (disables the net)
var clearedCellsTotal: Int                   // cells cleared so far (for "Ням/Обжора" tiers by cleared cells)
var tryOnSkinId: String?                     // = preBoosters.tryOnSkinId (UI draws the skin for the ant)
MoveRecord += booster: String? = nil         // "vacuum" / "rainbow" moves (species = .ladybug placeholder)
struct RescuePackage: Codable, Equatable { var charges: Int; var ladybugs: Int }
struct RescueInfo: Equatable { cellsLeft: Int; totalCells: Int; pctCleared: Int; near: Bool }
Rules.removeLayer(board: inout Board, cells: [Pos]) -> MoveOutcome   // booster eat: no mould hardening, ignores locks
Rules.stars(moves:par:net:) -> Int           // net: par + 1 -> 3
```
Analytics for moves of boosters: the UI calls `Economy.useBooster(.vacuum/.rainbow/.xray, ...)` as for the old ones.

## Photo (`PhotoPixelizer.swift`, `PhotoChallenge.swift`)
```swift
enum PhotoDifficulty: Int, Codable, CaseIterable { easy = 0, medium = 1, hard = 2
    var size: Int /*16/18/20*/; var fragmentSize: Int /*8/9/10*/; var paramsLevel: Int /*41/101/181*/ }
struct PhotoPainting: Equatable { width: Int; height: Int; palette: [RGB]; pixels: [UInt8]; difficulty: PhotoDifficulty; seed: UInt64
    func color(x: Int, y: Int) -> RGB; func asPainting(id: String, title: String) -> Painting
    func fragmentPixels(_ f: Int) -> [RGB] }
enum PhotoPixelizer {
    static let maxColors = 12
    static func pixelize(rgba: [UInt8], width: Int, height: Int, difficulty: PhotoDifficulty) -> PhotoPainting?  // pure, testable
    #if canImport(UIKit)
    static func pixelize(image: UIImage, difficulty: PhotoDifficulty) -> PhotoPainting?   // center square crop
    #endif
    static func seed(pixels: [UInt8], difficulty: PhotoDifficulty) -> UInt64                // FNV-1a
    static func levels(for p: PhotoPainting, paintingId: String) -> [LevelDef]              // 4 fragment levels (Generator)
}
struct PhotoChallenge: Equatable { version: Int; difficulty: PhotoDifficulty; palette: [RGB]; pixels: [UInt8]
    senderName: String; senderMoves: [Int]
    func encode() -> String                      // base64url, payload <= 280 bytes
    static func decode(_ s: String) -> PhotoChallenge?   // validates everything
    func url(base: String) -> URL?               // "<photo_link_base>#<payload>"
    static func from(url: URL) -> PhotoChallenge?
    var painting: PhotoPainting }
enum NameFilter { static func isAllowed(_ name: String) -> Bool; static func sanitize(_ name: String) -> String   // <= 16, letters/digits/space
                  static let presetNicks: [String] }
```
