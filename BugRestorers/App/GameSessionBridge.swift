//
//  GameSessionBridge.swift
//  App
//
//  Wires a GameSession (Game/) to GameCore: Economy, Analytics, Album, LiveEvents, DailySystems,
//  GameCenter, Ads, Museum, Showcase, PhotoStudio, haptics and sound. Also builds GameLaunch values
//  (level + painting pixels + launch options) for the game contexts: campaign (incl. tutorial and
//  skin try-on), daily puzzle, "Masterpiece of the week" and photo restorations (own photo / challenge).
//
//  v2 (docs 09 + 10): pre-level boosters are only Net and Anthill (max 2); the Net is armed, not spent,
//  and is consumed only when `GameSession.netTriggered`; boss mercy (+1 charge); try-on launches
//  (`LevelLaunchOptions.tryOnSkinId`, no life at stake); "Save the attempt" pays with the free first
//  rescue, a video, coins or gems through `Economy.continueOffer` and applies the package with
//  `GameSession.applyRescue`; in-level X-ray, Vacuum and Rainbow.
//

import SwiftUI

// MARK: - Launch description

enum GameContext: Equatable {
    case tutorial
    case campaign
    case daily
    case masterpiece(eventId: String, fragment: Int)
    case photo(photoId: String, fragment: Int)

    var isCampaign: Bool { self == .tutorial || self == .campaign }
    var isPhoto: Bool { if case .photo = self { return true } else { return false } }
}

/// What the player asked to start from the museum / map / daily / event / photo screens.
enum LevelStartRequest: Equatable {
    case campaign(Int)
    case daily
    case masterpiece(eventId: String, fragment: Int)
    case photo(photoId: String, fragment: Int)

    var campaignLevel: Int? { if case .campaign(let n) = self { return n } else { return nil } }
}

struct GameLaunch: Identifiable {
    let id = UUID()
    let request: LevelStartRequest
    let level: LevelDef
    let context: GameContext
    let painting: Painting
    let pixels: [RGB]
    let attempt: Int
    let preselected: [BoosterID]
    let ladybugCharges: Int
    let freeUndos: Int?
    let bonusSpecies: Species?
    let startWithHint: Bool
    let streakBonus: Bool
    let source: String
    /// Round 3 "Replay for 3 stars" / try-on / photo: a fail or quit of this attempt does not take a life.
    var freeAttempt: Bool = false
    /// v2 launch flags handed to Economy (start / complete / fail).
    var options: LevelLaunchOptions = .none
    /// v2 flags handed to GameSession (anthill, net, mercy, try-on skin).
    var pre: PreLevelBoosters = .none
    /// Try-on plan (Showcase) when this attempt wears a showcase skin.
    var tryOn: TryOnPlan? = nil

    /// Photo fragments per side (photo pixels / board size: 3 now, 2 for old saves).
    private var photoSplit: Int { max(1, painting.width / max(1, level.width)) }

    /// Real picture under the board and the part of it this board shows (ArtImages).
    var art: (image: CGImage, region: CGRect)? {
        switch context {
        case .tutorial, .campaign, .daily:
            return ArtImages.painting(painting.id).map { ($0, ArtImages.region(fragment: level.fragment, split: 2)) }
        case .masterpiece(_, let f):
            return ArtImages.painting(painting.id).map { ($0, ArtImages.region(fragment: f, split: 3)) }
        case .photo(let photoId, let f):
            return ArtImages.photo(photoId).map { ($0, ArtImages.region(fragment: f, split: photoSplit)) }
        }
    }

    /// Level number used for Economy / Analytics (0 for daily, event and photo levels).
    var levelKey: Int { context.isCampaign ? level.id : 0 }

    /// Boss level (red frame, "Hard restoration" title, hard music).
    var isBoss: Bool { context.isCampaign && level.isBoss }
    /// Doc 10: the first hard restoration (13) and every boss get the orange / red treatment.
    @MainActor var isHardRestoration: Bool { context.isCampaign && (level.isBoss || Economy.shared.isHardLevel(level.id)) }

    var title: String {
        switch context {
        case .tutorial, .campaign: return painting.localizedTitle
        case .daily: return L("daily.title")
        case .masterpiece: return L("masterpiece.title")
        case .photo: return L("photo.title")
        }
    }

    var subtitle: String {
        switch context {
        case .tutorial, .campaign: return LF("game.fragment", level.fragment + 1, 4)
        case .photo(_, let f): return LF("game.fragment", f + 1, photoSplit * photoSplit)
        case .daily: return DayKey.key(for: Date())
        case .masterpiece(_, let f): return LF("game.fragment", f + 1, 9)
        }
    }
}

@MainActor
enum GameLauncher {
    /// Level, painting, pixels and context for a request (no side effects).
    static func resolve(_ req: LevelStartRequest) -> (LevelDef, Painting, [RGB], GameContext) {
        let paintings = PaintingStore.shared
        switch req {
        case .campaign(let n):
            let lv = LevelStore.shared.level(n, paintingIds: paintings.paintings.map(\.id))
            let p = paintings.painting(id: lv.paintingId)
            let ctx: GameContext = (n == 1 && !SaveStore.shared.state.tutorialDone) ? .tutorial : .campaign
            return (lv, p, p.fragmentPixels(for: lv), ctx)
        case .daily:
            let seed = DailySystems.dailyPuzzleSeed(for: Date())
            let all = paintings.paintings
            let p = all[Int(seed % UInt64(max(1, all.count)))]
            // Round 14: the puzzle opens on level 25; juniors get a tier without mechanics they have not met.
            let tier = DailyPuzzleTier.tier(maxLevel: SaveStore.shared.state.maxLevel)
            let lv = tier.level(date: Date(), paintingId: p.id)
                ?? LevelStore.generatedLevel(tier.paramsLevel, paintingIds: [p.id])
            return (lv, p, p.fragmentPixels(for: lv), .daily)
        case .masterpiece(let eventId, let fragment):
            let event = LiveEvents.shared.event(id: eventId)
            let p = paintings.masterpiece(eventId: eventId, paintingId: event?.string("painting_id"))
            var params = Generator.params(forLevel: max(12, min(Economy.shared.maxLevel, 100)))
            params.width = 10
            params.height = 10
            params.difficulty = 0
            params.frameShape = 0
            let seed = RaceBots.fnv1a("\(eventId)#\(fragment)")
            let lv = Generator.makeLevel(id: 0, paintingId: p.id, fragment: 0, params: params, seed: seed)
                ?? LevelStore.generatedLevel(70, paintingIds: [p.id])
            return (lv, p, p.masterpiecePixels(fragment: fragment, width: lv.width, height: lv.height),
                    .masterpiece(eventId: eventId, fragment: fragment))
        case .photo(let photoId, let fragment):
            if let saved = PhotoStudio.shared.photos.first(where: { $0.id == photoId }),
               let art = PhotoBridge.painting(saved) {
                let levels = PhotoStudio.shared.levels(for: saved)
                let k = max(0, min(fragment, max(0, levels.count - 1)))
                let painting = art.asPainting(id: "photo_\(saved.id)", title: PhotoBridge.title(saved))
                if k < levels.count {
                    return (levels[k], painting, art.fragmentPixels(k), .photo(photoId: photoId, fragment: k))
                }
            }
            // Photo deleted meanwhile: fall back to the daily level (never crash).
            return resolve(.daily)
        }
    }

    /// Starts an attempt. `preLevel` = pre-level boosters picked on level_start (net / anthill, max 2).
    /// Nil = no lives (show lives_empty).
    static func launch(_ req: LevelStartRequest, preLevel: [BoosterID] = [], freeAttempt: Bool = false,
                       tryOn: TryOnPlan? = nil) -> GameLaunch? {
        let (lv, painting, pixels, ctx) = resolve(req)
        let key = ctx.isCampaign ? lv.id : 0
        let economy = Economy.shared

        var options = LevelLaunchOptions.none
        options.freeAttempt = freeAttempt || ctx.isPhoto
        options.tryOnSkinId = tryOn?.skinId
        if ctx.isCampaign && economy.bossMercyAvailable(level: key) { options.bossMercy = true }
        guard let attempt = economy.startLevel(key, options: options) else { return nil }
        // The tutorial never costs a life (giveUp / quit skip it), so it is not a pending paid attempt.
        if ctx == .tutorial { economy.clearPendingAttempt() }

        var pre = PreLevelBoosters.none
        pre.tryOnSkinId = tryOn?.skinId
        var used: [BoosterID] = []
        for b in preLevel where b.isPreLevel {
            switch b {
            case .net:
                // Armed only: spent with consumeNet when the net actually saves the 3rd star.
                guard economy.boosterCount(.net) > 0 else { continue }
                pre.net = true
                options.net = true
                used.append(b)
            case .anthill:
                guard economy.useBooster(.anthill, level: key, moveIndex: 0) else { continue }
                pre.anthill = true
                options.anthill = true
                used.append(b)
            default:
                continue
            }
            economy.logPreLevelBooster(b, level: key, source: "inv")
        }
        // Win-streak gifts (Boosters.swift): 3+ first-try wins -> free Net; Anthill at 6, 18, 30...; Ladybug at 10, 20, 30...
        let streak = ctx.isCampaign && economy.streakNetActive
        let streakCount = economy.store.state.firstTryStreak
        let giftAnthill = ctx.isCampaign && Economy.streakGiftsAnthill(for: streakCount)
        let giftLadybug = ctx.isCampaign && Economy.streakGiftsLadybug(for: streakCount)
        var streakLadybugs = 0
        if streak && !pre.net {
            pre.net = true
            options.net = true
        }
        if giftAnthill && !pre.anthill {
            pre.anthill = true
            options.anthill = true
            economy.logPreLevelBooster(.anthill, level: key, source: "streak")
        }
        if giftLadybug { streakLadybugs = 1 }
        if options.bossMercy {
            pre.mercy = true
            economy.consumeBossMercy(level: key)
        }

        let baseUndo = GameSession.defaultFreeUndos(levelId: ctx.isCampaign ? lv.id : 0) + economy.vipExtraFreeUndos
        let bonusRaw = Album.shared.bonusChargeSpecies(among: lv.squad.map(\.rawValue))
        let source: String
        switch ctx {
        case .tutorial: source = "tutorial"
        case .campaign: source = tryOn != nil ? "tryon" : (freeAttempt ? "replay_3stars" : "museum")
        case .daily: source = "daily"
        case .masterpiece: source = "event"
        case .photo: source = "photo"
        }
        if let plan = tryOn {
            Showcase.shared.startTryOn(plan, placement: OnboardingDirector.shared.isFirstSession ? "onboarding" : "showcase")
        }
        var launch = GameLaunch(request: req, level: lv, context: ctx, painting: painting, pixels: pixels,
                                attempt: attempt, preselected: used, ladybugCharges: streakLadybugs,
                                freeUndos: baseUndo, bonusSpecies: bonusRaw.flatMap { Species(rawValue: $0) },
                                startWithHint: false, streakBonus: streak, source: source,
                                freeAttempt: options.freeAttempt || tryOn != nil)
        launch.options = options
        launch.pre = pre
        launch.tryOn = tryOn
        return launch
    }
}

// MARK: - Session delegate

@MainActor
final class GameSessionBridge: ObservableObject, GameSessionDelegate {
    let launch: GameLaunch

    @Published private(set) var winResult: LevelWinResult?
    @Published private(set) var completedPainting: Painting?
    @Published private(set) var completedPhotoId: String?
    @Published private(set) var eventUpdates: [EventUpdate] = []
    @Published private(set) var dailyCoins: Int = 0
    @Published private(set) var doubled = false
    @Published private(set) var adContinueUsed = false
    /// Last rescue grant ("+1 Ant, +1 Caterpillar"), shown over the board for a moment.
    @Published private(set) var lastRescueGrant: [RescueGrant] = []

    struct RescueGrant: Identifiable, Equatable {
        let species: Species
        let count: Int
        var id: String { species.rawValue }
    }

    private var tutorialStart = Date()
    /// Boosters used during play; pre-level ones are in `launch.preselected`.
    private var boostersUsedInLevel = 0

    init(launch: GameLaunch) {
        self.launch = launch
    }

    private var key: Int { launch.levelKey }
    private var boostersCSV: String { launch.preselected.map(\.rawValue).joined(separator: ",") }

    // MARK: GameSessionDelegate

    func gameSessionDidStart(_ session: GameSession) {
        Analytics.log(.levelStart(level: key, attempt: attemptNow, isHard: launch.level.difficulty,
                                  boostersPreselected: launch.preselected.map(\.rawValue), source: launch.source))
        if launch.isBoss {
            Analytics.log(.bossStart(level: key, attempt: attemptNow, boosters: boostersCSV, mercy: launch.pre.mercy))
        }
        SoundEngine.shared.setMusicTheme(launch.isHardRestoration ? .hard : .normal)
        if launch.context == .tutorial {
            tutorialStart = Date()
            Analytics.log(.tutorialBegin)
            OnboardingDirector.shared.tutorialStep(1, name: "level1_start")
        }
    }

    func gameSession(_ session: GameSession, didMove move: MoveRecord) {
        if Analytics.moveSamplingEnabled {
            Analytics.log(.levelMove(level: key, moveIndex: move.index, species: move.species.rawValue,
                                     cellsEaten: move.cellsEaten, result: move.wasted ? "wasted" : "ok"))
        }
        // tutorial_step 5 (docs/10 change 21): the first "Glutton!" (10+ cells) of a bug move in the campaign
        if move.booster == nil, move.cellsEaten >= 10, launch.context.isCampaign {
            OnboardingDirector.shared.logMoment("first_glutton", level: launch.level.id)
            OnboardingDirector.shared.tutorialStep(5, name: "first_glutton")
        }
    }

    func gameSession(_ session: GameSession, didWin stars: Int) {
        // A win never costs a life (daily / event / photo wins do not go through completeLevel).
        Economy.shared.clearPendingAttempt()
        SoundEngine.shared.play(.win)
        Haptics.shared.success()
        SoundEngine.shared.setMusicTheme(.normal)
        switch launch.context {
        case .tutorial, .campaign:
            let lv = launch.level
            if session.netTriggered { Economy.shared.consumeNet(level: lv.id) }
            let r = Economy.shared.completeLevel(level: lv.id, stars: stars, attempt: attemptNow,
                                                 durationSec: session.durationSec, hardness: lv.difficulty,
                                                 options: launch.options)
            winResult = r
            Analytics.log(.levelComplete(level: lv.id, attempt: attemptNow, stars: r.stars, moves: session.moves,
                                         par: session.par, durationSec: session.durationSec,
                                         chargesLeft: session.chargesLeft,
                                         boostersUsed: boostersUsedInLevel + launch.preselected.count,
                                         continuesUsed: session.continuesUsed, coinsEarned: r.levelCoins))
            if launch.isBoss {
                Analytics.log(.bossWin(level: lv.id, attempt: attemptNow, boosters: boostersCSV, mercy: launch.pre.mercy))
            }
            if Economy.shared.recordPaintingFragment(paintingId: lv.paintingId, fragment: lv.fragment) {
                completedPainting = launch.painting
                Analytics.log(.paintingComplete(paintingId: launch.painting.id, hall: launch.painting.hall))
            }
            eventUpdates = LiveEvents.shared.lastWinUpdates
            if let plan = launch.tryOn {
                Showcase.shared.endTryOn(plan, won: true, stars: r.stars, nextAction: "win")
            }
            if launch.context == .tutorial {
                Economy.shared.markTutorialDone()
            }
            // tutorial_step 2-4: wins of levels 1-3; 6: win of level 4 (doc 10 change 21).
            if lv.id <= 3 { OnboardingDirector.shared.tutorialStep(lv.id + 1, name: "win_\(lv.id)") }
            if lv.id == 4 { OnboardingDirector.shared.tutorialStep(6, name: "win_4") }
            GameCenterService.shared.evaluateAchievements()
        case .daily:
            let first = DailySystems.shared.todayPuzzleResult == nil
            DailySystems.shared.recordDailyPuzzle(moves: session.moves, par: session.par, stars: stars,
                                                  moveLog: session.shareSpeciesSequence.map(\.rawValue))
            // Only the classic puzzle is the same for everyone (junior tiers stay off the leaderboard).
            if DailyPuzzleTier.tier(maxLevel: SaveStore.shared.state.maxLevel).isRanked {
                GameCenterService.shared.submitDailyPuzzle(moves: session.moves)
            }
            if first {
                dailyCoins = 50
                Economy.shared.earn(.coins, 50, source: .daily)
            }
        case .masterpiece(let eventId, _):
            if let e = LiveEvents.shared.event(id: eventId) {
                let before = LiveEvents.shared.progressValue(for: e)
                LiveEvents.shared.addSpecialProgress(eventId: eventId)
                let after = LiveEvents.shared.progressValue(for: e)
                eventUpdates = [EventUpdate(eventId: eventId, type: .special, before: before, after: after,
                                            goal: LiveEvents.shared.goal(for: e), rewards: .empty)]
            }
        case .photo(let photoId, let fragment):
            if PhotoStudio.shared.recordFragment(photoId: photoId, fragment: fragment, moves: session.moves) {
                completedPhotoId = photoId
            }
        }
    }

    func gameSessionDidFail(_ session: GameSession) {
        SoundEngine.shared.play(.fail)
        Haptics.shared.warning()
        Analytics.log(.levelFail(level: key, attempt: attemptNow, moves: session.moves,
                                 cellsLeft: session.cellsLeft, durationSec: session.durationSec))
    }

    func gameSession(_ session: GameSession, didCollectCoins coins: Int) {
        Economy.shared.addCrumbCoins(coins)
        SoundEngine.shared.play(.coin)
    }

    func gameSession(_ session: GameSession, didFreeSleeper species: Species) {
        Haptics.shared.medium()
    }

    func gameSession(_ session: GameSession, didUndo free: Bool) {
        Analytics.log(.undoUsed(level: key, moveIndex: session.moves, free: free))
    }

    // MARK: Boosters in the level

    /// How an in-level booster is paid: from the stock, or bought and used at once for coins / gems.
    enum BoosterPayment { case stock, coins, gems }

    /// Takes the booster: `nil` = stock if any, else coins where sold for coins, else gems.
    private func charge(_ b: BoosterID, _ session: GameSession, pay: BoosterPayment?) -> Bool {
        let economy = Economy.shared
        let mode: BoosterPayment = pay ?? (economy.boosterCount(b) > 0 ? .stock : (economy.canBuyWithCoins(b) ? .coins : .gems))
        let ok: Bool
        switch mode {
        case .stock:
            ok = economy.boosterCount(b) > 0 && economy.useBooster(b, level: key, moveIndex: session.moves)
        case .coins:
            ok = economy.canBuyWithCoins(b)
                && economy.buyAndUseBooster(b, priceCoins: economy.boosterPrice(b), level: key, moveIndex: session.moves)
        case .gems:
            ok = economy.buyAndUseBoosterWithGems(b, level: key, moveIndex: session.moves)
        }
        if ok { boostersUsedInLevel += 1 }
        return ok
    }

    /// Ladybug: takes the booster and adds a charge.
    @discardableResult
    func useLadybug(_ session: GameSession, pay: BoosterPayment? = nil) -> Bool {
        let ok = charge(.ladybug, session, pay: pay)
        if ok {
            session.grantCharges(.ladybug, count: 1)
            session.select(.ladybug)
        }
        return ok
    }

    /// Magnifier: returns the hint move after charging the booster (nil = cannot afford / no hint).
    func useHint(_ session: GameSession, pay: BoosterPayment? = nil) -> HintMove? {
        guard let move = session.hint() else { return nil }
        guard charge(.magnifier, session, pay: pay) else { return nil }
        Analytics.log(.hintUsed(level: key, moveIndex: session.moves))
        return move
    }

    /// X-ray (long press on the magnifier): 2 optimal moves. When the solver runs out the plain hint is shown
    /// and nothing is charged (doc 09 2.1).
    enum XRayOutcome { case result(XRayResult), plainHint(HintMove), failure }
    func useXRay(_ session: GameSession, pay: BoosterPayment? = nil) -> XRayOutcome {
        let rc = RemoteConfigService.shared
        guard let r = session.xray(count: max(1, rc.int(.xrayMoves)), nodeLimit: max(10_000, rc.int(.xrayNodeLimit))) else {
            guard let h = session.hint() else { return .failure }
            // The x-ray itself is not charged, but the plain hint costs what it always costs when the player has
            // a magnifier in stock: on bosses 460 / 540 / 660 / 980 the solver always ran out, and a long press
            // was an endless free hint (round 15).
            if Economy.shared.boosterCount(.magnifier) > 0 {
                _ = charge(.magnifier, session, pay: .stock)
                Analytics.log(.hintUsed(level: key, moveIndex: session.moves))
            }
            return .plainHint(h)
        }
        guard charge(.xray, session, pay: pay) else { return .failure }
        return .result(r)
    }

    /// Vacuum: 3x3 frame at `topLeft`. Nil = empty frame or could not pay.
    func useVacuum(_ session: GameSession, topLeft: Pos, pay: BoosterPayment? = nil) -> MoveOutcome? {
        guard !session.vacuumCells(topLeft: topLeft).isEmpty, charge(.vacuum, session, pay: pay) else { return nil }
        return session.useVacuum(topLeft: topLeft)
    }

    /// Rainbow bug: one layer off every cell of `color`.
    func useRainbow(_ session: GameSession, color: Int, pay: BoosterPayment? = nil) -> MoveOutcome? {
        guard !session.rainbowCells(color: color).isEmpty, charge(.rainbow, session, pay: pay) else { return nil }
        return session.useRainbow(color: color)
    }

    /// Undo: free undo first, then the "Back in time" booster. False = nothing done.
    @discardableResult
    func useUndo(_ session: GameSession, pay: BoosterPayment? = nil) -> Bool {
        guard session.canUndo else { return false }
        if session.freeUndosLeft > 0 { return session.undo() }
        guard charge(.undo, session, pay: pay) else { return false }
        return session.undo(paid: true)
    }

    // MARK: "Save the attempt" (doc 09 1.1)

    /// The next continue of this attempt (nil after the 3rd).
    var continueOffer: ContinueOffer? { Economy.shared.continueOffer(level: key) }

    private func applyPackage(_ p: RescuePackage, _ session: GameSession) {
        let granted = session.applyRescue(p)
        lastRescueGrant = granted.map { RescueGrant(species: $0.species, count: $0.count) }
        if let first = granted.first { session.select(first.species) }
        SoundEngine.shared.play(.sparkle)
        Haptics.shared.success()
    }

    /// Free first rescue of the account ("A restorer's gift", doc 10 change 20).
    func rescueWithGift(_ session: GameSession) -> Bool {
        guard let offer = continueOffer, offer.freeGift, Economy.shared.continueWithGift(level: key) else { return false }
        applyPackage(offer.package, session)
        return true
    }

    func rescueWithCoins(_ session: GameSession) -> Bool {
        guard let offer = continueOffer, offer.coinsPrice != nil, Economy.shared.continueWithCoins(level: key) else { return false }
        applyPackage(offer.package, session)
        return true
    }

    func rescueWithGems(_ session: GameSession) -> Bool {
        guard let offer = continueOffer, Economy.shared.continueWithGems(level: key) else { return false }
        applyPackage(offer.package, session)
        return true
    }

    func rescueWithAd(_ session: GameSession) {
        guard !adContinueUsed, let offer = continueOffer, offer.adAllowed else { return }
        AdsService.shared.showRewarded(.continueAttempt) { [weak self, weak session] ok in
            guard ok, let self, let session else { return }
            self.adContinueUsed = true
            Economy.shared.continueWithAd(level: self.key)
            self.applyPackage(offer.package, session)
        }
    }

    /// Near-miss $0.99 offer (Treats.swift): buys `near_miss` and applies this continue's package for free
    /// (the continue counter does not advance: the player paid real money). The ladybug goes to the inventory.
    func rescueWithNearMiss(_ session: GameSession) async -> Bool {
        guard let offer = continueOffer else { return false }
        let out = await StoreService.shared.purchase(.nearMiss, placement: "near_miss")
        guard case .success = out else { return false }
        SaveStore.shared.update { $0.fun.nearMissBought += 1 }
        Analytics.log(name: "near_miss_offer_bought", params: ["level": key])
        applyPackage(offer.package, session)
        return true
    }

    func clearRescueGrant() { lastRescueGrant = [] }

    /// "Give up" on the rescue screen: -1 life (Economy skips it for free attempts / try-on / photo).
    func giveUp() {
        // The attempt is settled here (failLevel takes the life), not at the next launch.
        Economy.shared.clearPendingAttempt()
        if let plan = launch.tryOn { Showcase.shared.endTryOn(plan, won: false, stars: 0, nextAction: "give_up") }
        if launch.isBoss {
            Analytics.log(.bossFail(level: key, attempt: attemptNow, boosters: boostersCSV, mercy: launch.pre.mercy))
        }
        SoundEngine.shared.setMusicTheme(.normal)
        guard launch.context != .tutorial else { return }
        Economy.shared.failLevel(level: key, options: launch.options)
    }

    /// Exit from pause (confirmed): -1 life (-2 on a boss, `failLifeCost`) unless the attempt is free.
    func quit(_ session: GameSession) {
        // The attempt is settled here (loseLife below), not at the next launch.
        Economy.shared.clearPendingAttempt()
        Analytics.log(.levelQuit(level: key, moves: session.moves, durationSec: session.durationSec, reason: "pause_exit"))
        if let plan = launch.tryOn { Showcase.shared.endTryOn(plan, won: false, stars: 0, nextAction: "quit") }
        SoundEngine.shared.setMusicTheme(.normal)
        guard launch.context != .tutorial, !launch.freeAttempt else { return }
        Economy.shared.loseLives(forFailOf: key)
    }

    /// A restart from pause after a move is a lost attempt: -1 life (round 6: free restarts meant lives never
    /// ran out). Free attempts, try-ons and the tutorial stay free.
    func restartCostsLife(_ session: GameSession) -> Bool {
        launch.context != .tutorial && !launch.freeAttempt && launch.tryOn == nil && session.moves > 0
    }

    /// Restarts made after at least one move: each is one more attempt, so a level scouted and restarted from
    /// the pause menu is no longer a "first try" win (streak, daily task, analytics). Round 15, speedrunner.
    private(set) var restartsAfterMoves = 0
    var attemptNow: Int { GameSessionBridge.attempt(launch: launch.attempt, restartsAfterMoves: restartsAfterMoves) }
    nonisolated static func attempt(launch: Int, restartsAfterMoves: Int) -> Int { launch + max(0, restartsAfterMoves) }

    func restart(_ session: GameSession) {
        Analytics.log(.levelRestart(level: key, moves: session.moves))
        if session.moves > 0, launch.context != .tutorial, launch.tryOn == nil {
            restartsAfterMoves += 1
            let level = key
            Economy.shared.store.update { s in s.levelAttempts[level, default: 0] += 1 }
        }
        session.restart()
    }

    /// "x2 for video" on the win screen (only on 3 stars or a boss, 2 a day: `LevelWinResult.canDoubleForAd`).
    func doubleReward() {
        guard let r = winResult, !doubled else { return }
        AdsService.shared.showRewarded(.doubleReward) { [weak self] ok in
            guard ok, let self else { return }
            Economy.shared.grantWinDouble(levelCoins: r.levelCoins)
            self.doubled = true
        }
    }

    /// "Next" on the win screen: interstitial by the rules (campaign only, never after a boss), then `completion`.
    func leaveAfterWin(completion: @escaping @MainActor () -> Void) {
        if launch.context == .campaign && launch.tryOn == nil {
            AdsService.shared.showInterstitialIfAllowed(level: launch.level.id, afterFail: false, afterBoss: launch.isBoss,
                                                       placement: .levelWin, completion: completion)
        } else {
            completion()
        }
    }
}
