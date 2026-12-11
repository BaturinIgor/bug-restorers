//
//  OnboardingDirector.swift
//  GameCore
//
//  docs/10 sections 1-2: the first 30 minutes. At most one beat after a win (the rest waits for the next wins),
//  pre-level scenes (new species, first hard level with its gift, try-on), time insurances for slow players,
//  sessions (a new one after > session_gap_min in the background or past session_max_min), session_summary,
//  tutorial steps and key moments. Also the day-2 parcel (`Parcel`).
//

import Foundation
import Combine
#if canImport(AppTrackingTransparency)
import AppTrackingTransparency
#endif

enum BeatID: String, CaseIterable, Codable {
    case topBar, museumIntro, att, tryOnOffer, today, firstPacks, raceTeaser, lobbyOpen, goldenDoors,
         parcel, nextBug, adLadder, photoIntro, chest

    /// `beat` parameter of onboarding_beat (docs/10 3.5).
    var analyticsName: String {
        switch self {
        case .topBar: return "top_bar"
        case .museumIntro: return "museum_intro"
        case .att: return "att"
        case .tryOnOffer: return "tryon_offer"
        case .today: return "today_intro"
        case .firstPacks: return "first_packs"
        case .raceTeaser: return "race_teaser"
        case .lobbyOpen: return "lobby_open"
        case .goldenDoors: return "golden_doors"
        case .parcel: return "parcel"
        case .nextBug: return "next_bug"
        case .adLadder: return "ad_ladder"
        case .photoIntro: return "photo_intro"
        case .chest: return "chest"
        }
    }

    /// Full-screen scene (<= 15 s) or a toast (<= 3 s).
    /// Audit 1.3 / #12: at most 4 full-screen beats before level 22 (museum, special guest, first packs, first race;
    /// plus the "painting complete" moment). Today, the level-20 chest, the lobby opening and the golden doors are
    /// toasts now (`toastText`); the chest's packs still open right after through the pack screen.
    /// `.att` is our own friendly pre-prompt scene, which then asks the system (`AttPrePromptScene`).
    var isScene: Bool {
        switch self {
        case .topBar, .parcel, .nextBug, .adLadder, .today, .chest, .lobbyOpen, .goldenDoors: return false
        default: return true
        }
    }

    /// No beat fires the system prompt straight away any more: ATT goes through the pre-prompt scene.
    var isSystemPrompt: Bool { false }

    /// End-of-session hooks (cliffhanger_shown).
    var cliffhangerKind: String? {
        switch self {
        case .raceTeaser: return "race_teaser"
        case .goldenDoors: return "golden_doors"
        case .parcel: return "parcel"
        case .nextBug: return "next_bug"
        default: return nil
        }
    }

    /// Order inside one win (lower first).
    var priority: Int { BeatID.allCases.firstIndex(of: self) ?? 99 }
}

enum PreLevelScene: Equatable {
    case newSpecies(String)
    case firstHard(gift: RewardBundle)
    case tryOn(skinId: String)
}

struct Beat: Identifiable, Equatable {
    let id: BeatID
    let isScene: Bool
    let isSystemPrompt: Bool
    let byTime: Bool
}

@MainActor
final class OnboardingDirector: ObservableObject {
    static let shared = OnboardingDirector()

    private let store: SaveStore
    private let rc: RemoteConfigService
    private let economyRef: Economy?
    private var economy: Economy { economyRef ?? Economy.shared }
    private var cancellables = Set<AnyCancellable>()
    var nowOverride: Date? = nil
    private var now: Date { nowOverride ?? Date() }

    init(store: SaveStore? = nil, rc: RemoteConfigService? = nil, economy: Economy? = nil) {
        self.store = store ?? SaveStore.shared
        self.rc = rc ?? RemoteConfigService.shared
        self.economyRef = economy
        self.store.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        CoreBus.signals
            .sink { [weak self] signal in self?.handle(signal) }
            .store(in: &cancellables)
    }

    private var cfg: RCObject { rc.object(.onboarding) }
    var enabled: Bool { cfg.bool("enabled", true) }

    // MARK: Sessions

    var sessionNumber: Int { store.state.onboarding.sessionNumber }

    /// Seconds in the foreground in the current session.
    var sessionSeconds: Int {
        let o = store.state.onboarding
        let running = o.sessionStartedAt.map { max(0, Int(now.timeIntervalSince($0))) } ?? 0
        return o.sessionSeconds + running
    }

    var secondsSinceInstall: Int { max(0, Int(now.timeIntervalSince(store.state.firstInstallDate))) }

    /// Session 1 lasts until the first background > session_gap_min or until session_max_min.
    var isFirstSession: Bool {
        let o = store.state.onboarding
        return o.sessionNumber <= 1 && !o.firstSessionEnded && sessionSeconds < cfg.int("session_max_min", 45) * 60
    }

    /// Called at launch (AppBootstrap): sends a summary left open by a crash and starts a session.
    func appLaunched() {
        if let open = store.state.onboarding.openSummary {
            logSummary(open)
            startNewSession()
        } else if store.state.onboarding.sessionStartedAt == nil {
            store.update { s in
                s.onboarding.sessionStartedAt = self.now
                s.onboarding.openSummary = SessionSummaryData(sessionNumber: s.onboarding.sessionNumber, startedAt: self.now,
                                                              levelFrom: s.maxLevel, levelTo: s.maxLevel)
            }
        } else {
            startNewSession()
        }
        if let lb = store.state.onboarding.lastBeat { Analytics.setUserProperty(.onboardingLastBeat, lb) }
    }

    private var backgroundedAt: Date?

    func sessionDidBackground() {
        backgroundedAt = now
        let secs = sessionSeconds
        store.update { s in
            s.onboarding.sessionSeconds = secs
            s.onboarding.sessionStartedAt = nil
            s.onboarding.openSummary?.durationSec = secs
        }
    }

    func sessionDidBecomeActive() {
        guard let bg = backgroundedAt else {
            if store.state.onboarding.sessionStartedAt == nil { store.update { $0.onboarding.sessionStartedAt = self.now } }
            return
        }
        backgroundedAt = nil
        let away = now.timeIntervalSince(bg)
        let gap = Double(cfg.int("session_gap_min", 5)) * 60
        if away > 30, let open = store.state.onboarding.openSummary { logSummary(open) }
        if away > gap {
            startNewSession()
        } else {
            store.update { s in
                s.onboarding.sessionStartedAt = self.now
                if away > 30 {
                    s.onboarding.openSummary = SessionSummaryData(sessionNumber: s.onboarding.sessionNumber, startedAt: self.now,
                                                                  levelFrom: s.maxLevel, levelTo: s.maxLevel)
                }
            }
        }
    }

    private func startNewSession() {
        store.update { s in
            s.onboarding.firstSessionEnded = true
            s.onboarding.sessionNumber += 1
            s.onboarding.sessionSeconds = 0
            s.onboarding.sessionStartedAt = self.now
            s.onboarding.openSummary = SessionSummaryData(sessionNumber: s.onboarding.sessionNumber, startedAt: self.now,
                                                          levelFrom: s.maxLevel, levelTo: s.maxLevel)
        }
    }

    private func logSummary(_ d: SessionSummaryData) {
        Analytics.log(.sessionSummary(sessionNumber: d.sessionNumber, durationSec: max(d.durationSec, 0), levelFrom: d.levelFrom,
                                      levelTo: d.levelTo, levelsWon: d.levelsWon, beatsSeen: d.beatsSeen))
        store.update { $0.onboarding.openSummary = nil }
    }

    // MARK: Beats

    /// Beats a win of `level` triggers (docs/10 2.2-2.3).
    private func beats(forWin level: Int) -> [BeatID] {
        var out: [BeatID] = []
        switch level {
        case 3: out.append(.topBar)
        case 4: out.append(.museumIntro)
        case cfg.int("tryon_level", 8) - 1: out.append(.tryOnOffer)
        case 9: out += [.today, .nextBug]
        case 10: out.append(.firstPacks)
        case cfg.int("race_teaser_level", 17): out.append(.raceTeaser)
        case cfg.int("parcel_level", 19): out += [.parcel, .nextBug]
        case 20: out.append(.chest)
        case 21: out.append(.adLadder)
        case 22: out.append(.photoIntro)
        default: break
        }
        if level == cfg.int("tryon_retry_after_level", 12), store.state.onboarding.tryOnDeclined,
           !store.state.onboarding.tryOnRetryShown {
            out.append(.tryOnOffer)
        }
        return out
    }

    /// ATT (audit 1.2 / #12): never in the first session, only from session `att_min_session` (2) and level
    /// `att_min_level` (22), after a win. A new RC key on purpose: the old `att_after_level` = 6 on the server
    /// must not bring the prompt back into the first session.
    func attDue(level: Int) -> Bool {
        guard !store.state.attAsked else { return false }
        #if canImport(AppTrackingTransparency)
        // Already decided in iOS settings ("Allow Apps to Request to Track" off): no pre-prompt for nothing.
        guard ATTrackingManager.trackingAuthorizationStatus == .notDetermined else { return false }
        #endif
        let minLevel = max(20, cfg.int("att_min_level", 22))
        let minSession = max(2, cfg.int("att_min_session", 2))
        return level >= minLevel && sessionNumber >= minSession && !isFirstSession
    }

    /// Text of a beat that is a toast now instead of a full-screen scene (nil: the router's own toast or none).
    func toastText(_ id: BeatID) -> String? {
        switch id {
        case .today: return L("onb.today.text")
        case .chest: return L("onb.chest.title")
        case .lobbyOpen:
            guard let room = Museum.shared.roomDefs.first else { return nil }
            return LF("museum.room_open", Museum.shared.roomTitle(room.id))
        case .goldenDoors:
            let p = GoldenHall.shared.progress
            return "\(L("golden.title")) \(p.have)/\(p.need)"
        default: return nil
        }
    }

    /// Time insurances of docs/10 2.6 (first session only).
    private func timeBeats() -> [BeatID] {
        guard isFirstSession else { return [] }
        let minutes = sessionSeconds / 60
        let level = store.state.maxLevel
        var out: [BeatID] = []
        if minutes >= cfg.int("race_teaser_fallback_min", 22) && level >= 10 { out.append(.raceTeaser) }
        if minutes >= cfg.int("golden_teaser_fallback_min", 26) && level >= 12 { out.append(.goldenDoors) }
        if minutes >= cfg.int("parcel_fallback_min", 26) && level >= 8 { out.append(.parcel) }
        return out
    }

    private func wasShown(_ b: BeatID) -> Bool {
        b == .nextBug || b == .tryOnOffer ? false : store.state.onboarding.shownBeats.contains(b.rawValue)
    }

    /// At most one beat after a win; others wait in the queue. Nil when onboarding is off.
    func beatAfterWin(level: Int) -> Beat? {
        guard enabled else { return nil }
        var queue = store.state.onboarding.queuedBeats.compactMap { BeatID(rawValue: $0) }
        var byTime = Set(store.state.onboarding.byTimeBeats)
        for b in beats(forWin: level) where !wasShown(b) && !queue.contains(b) { queue.append(b) }
        if attDue(level: level), !wasShown(.att), !queue.contains(.att) { queue.append(.att) }
        for b in timeBeats() where !wasShown(b) && !queue.contains(b) {
            queue.append(b)
            byTime.insert(b.rawValue)
        }
        queue.sort { $0.priority < $1.priority }
        guard let first = queue.first else { return nil }
        let rest = Array(queue.dropFirst())
        store.update { s in
            s.onboarding.queuedBeats = rest.map(\.rawValue)
            s.onboarding.byTimeBeats = Array(byTime)
        }
        return Beat(id: first, isScene: first.isScene, isSystemPrompt: first.isSystemPrompt, byTime: byTime.contains(first.rawValue))
    }

    /// Logs onboarding_beat (+ cliffhanger_shown) and applies the beat's side effects.
    func markShown(_ id: BeatID) {
        let byTime = store.state.onboarding.byTimeBeats.contains(id.rawValue)
        store.update { s in
            if !s.onboarding.shownBeats.contains(id.rawValue) { s.onboarding.shownBeats.append(id.rawValue) }
            s.onboarding.queuedBeats.removeAll { $0 == id.rawValue }
            s.onboarding.lastBeat = id.analyticsName
            s.onboarding.openSummary?.beatsSeen += 1
            if id == .tryOnOffer && s.onboarding.tryOnDeclined { s.onboarding.tryOnRetryShown = true }
        }
        let level = store.state.maxLevel
        Analytics.log(.onboardingBeat(beat: id.analyticsName, level: level, tSec: secondsSinceInstall, sessionNumber: sessionNumber))
        if let kind = id.cliffhangerKind {
            Analytics.log(.cliffhangerShown(kind: kind, level: level, tSec: secondsSinceInstall, byTime: byTime))
        }
        Analytics.setUserProperty(.onboardingLastBeat, id.analyticsName)
        // Demoted beats (toasts): the router only knows the toasts of topBar/parcel/nextBug/adLadder.
        if self === OnboardingDirector.shared, !id.isScene, let text = toastText(id) {
            AppRouter.shared.showToast(text)
        }
        switch id {
        case .raceTeaser: LiveEvents.shared.scheduleTutorialRace()
        case .parcel: Parcel.shared.announce()
        case .lobbyOpen: store.update { s in if !s.onboarding.shownBeats.contains("goldenDoors") { s.onboarding.queuedBeats.append("goldenDoors") } }
        default: break
        }
    }

    var lastBeat: BeatID? {
        guard let name = store.state.onboarding.lastBeat else { return nil }
        return BeatID.allCases.first { $0.analyticsName == name }
    }

    // MARK: Pre-level scenes

    func preLevelScene(level: Int) -> PreLevelScene? {
        guard enabled else { return nil }
        let o = store.state.onboarding
        if level == cfg.int("first_hard_level", 13), !o.firstHardGiftGiven {
            return .firstHard(gift: cfg.decode("first_hard_gift", as: RewardBundle.self)
                              ?? RewardBundle.booster(.magnifier, 2) + .booster(.undo, 2) + .booster(.ladybug, 1))
        }
        if o.moments.contains("tryon_accepted"), !o.moments.contains("tryon_played"),
           level == (o.tryOnRetryShown ? cfg.int("tryon_retry_after_level", 12) + 1 : cfg.int("tryon_level", 8)) {
            return .tryOn(skinId: cfg.string("tryon_skin", "leg_starry_ant"))
        }
        if let sp = Species.allCases.first(where: { $0 != .ladybug && $0 != .ant && $0.unlockLevel == level }),
           !o.preLevelScenesShown.contains("species_\(sp.rawValue)") {
            return .newSpecies(sp.rawValue)
        }
        return nil
    }

    /// Grants the first-hard gift once; remembers the scene.
    func markPreLevelSceneShown(_ s: PreLevelScene) {
        switch s {
        case .firstHard(let gift):
            guard !store.state.onboarding.firstHardGiftGiven else { return }
            store.update { $0.onboarding.firstHardGiftGiven = true }
            economy.grant(gift, source: .gift)
            logMoment("first_hard", level: cfg.int("first_hard_level", 13))
        case .newSpecies(let sp):
            store.update { $0.onboarding.preLevelScenesShown.append("species_\(sp)") }
            logMoment("new_species", level: store.state.maxLevel)
        case .tryOn:
            store.update { $0.onboarding.moments.append("tryon_played") }
        }
    }

    /// "Пусть поможет!" / "Не сейчас" of the special-guest scene.
    func tryOnAccepted(_ accepted: Bool) {
        store.update { s in
            if accepted {
                if !s.onboarding.moments.contains("tryon_accepted") { s.onboarding.moments.append("tryon_accepted") }
            } else {
                s.onboarding.tryOnDeclined = true
            }
        }
    }

    /// Short win screen on levels 1...quick_win_levels.
    var quickWinScreen: Bool { isQuickWin(level: store.state.maxLevel - 1) }
    func isQuickWin(level: Int) -> Bool { enabled && level >= 1 && level <= cfg.int("quick_win_levels", 3) }

    /// "Через 1 уровень: новый жук" (species unlocking within 2 levels).
    var nextBugHint: (species: String, level: Int)? {
        guard enabled, cfg.bool("next_bug_hint", true) else { return nil }
        let lvl = store.state.maxLevel
        guard let sp = Species.allCases.filter({ $0 != .ladybug }).first(where: { $0.unlockLevel > lvl && $0.unlockLevel - lvl <= 2 })
        else { return nil }
        return (sp.rawValue, sp.unlockLevel)
    }

    // MARK: Moments, tutorial steps

    /// Logs a key moment once (first_glutton, first_visitor, new_species, first_hard...).
    func logMoment(_ beat: String, level: Int) {
        let key = beat == "new_species" ? "new_species_\(level)" : beat
        guard !store.state.onboarding.moments.contains(key) else { return }
        store.update { s in
            s.onboarding.moments.append(key)
            s.onboarding.openSummary?.beatsSeen += 1
        }
        Analytics.log(.onboardingBeat(beat: beat, level: level, tSec: secondsSinceInstall, sessionNumber: sessionNumber))
    }

    /// tutorial_step 1...8 (docs/10 change 21), once per step.
    func tutorialStep(_ step: Int, name: String) {
        guard !store.state.onboarding.tutorialStepsLogged.contains(step) else { return }
        store.update { $0.onboarding.tutorialStepsLogged.append(step) }
        if step == 1 { Analytics.log(.tutorialBegin) }
        Analytics.log(.tutorialStep(step: step, stepName: name, durationSec: secondsSinceInstall))
    }

    // MARK: Notifications pre-prompt (RC notifications_ask)

    /// Placement of the notifications pre-prompt now: race_teaser (beat), parcel (retry after "Не надо"), fallback.
    func shouldAskNotifications(placement: String) -> Bool {
        guard !store.state.notificationsAsked else { return false }
        let n = rc.object(.notificationsAsk)
        switch placement {
        case n.string("placement", "race_teaser"): return true
        case n.string("retry", "parcel_claim"): return store.state.onboarding.moments.contains("notif_declined")
        default:
            return store.state.maxLevel >= n.int("fallback_level", 20) || sessionSeconds >= n.int("fallback_min", 22) * 60
        }
    }

    func logNotificationPreprompt(placement: String, accepted: Bool) {
        store.update { s in
            if !accepted, !s.onboarding.moments.contains("notif_declined") { s.onboarding.moments.append("notif_declined") }
            if accepted { s.notificationsAsked = true }
        }
        Analytics.log(.notificationPreprompt(placement: placement, accepted: accepted))
    }

    // MARK: Signals

    private func handle(_ signal: CoreSignal) {
        switch signal {
        case .levelWon(let level, _, _):
            AppSession.shared.winsThisSession += 1
            store.update { s in
                s.onboarding.openSummary?.levelsWon += 1
                let prevTo = s.onboarding.openSummary?.levelTo ?? 0
                let maxLevel = s.maxLevel
                s.onboarding.openSummary?.levelTo = max(prevTo, maxLevel)
            }
            if level == 4 { logMoment("first_painting", level: level) }
        case .museumTaskDone(let roomId):
            if roomId == "lobby", Museum.shared.state("lobby").completed, !store.state.onboarding.shownBeats.contains("lobbyOpen"),
               !store.state.onboarding.queuedBeats.contains("lobbyOpen") {
                store.update { $0.onboarding.queuedBeats.insert("lobbyOpen", at: 0) }
            }
        default:
            break
        }
    }
}

// MARK: - Day-2 parcel (docs/10 2.5 Z)

enum ParcelState: Equatable {
    case none
    case waiting(readyAt: Date)
    case ready
    case claimed
}

@MainActor
final class Parcel: ObservableObject {
    static let shared = Parcel()

    private let store: SaveStore
    private let rc: RemoteConfigService
    private let economyRef: Economy?
    private var economy: Economy { economyRef ?? Economy.shared }
    var nowOverride: Date? = nil
    private var now: Date { nowOverride ?? Date() }

    init(store: SaveStore? = nil, rc: RemoteConfigService? = nil, economy: Economy? = nil) {
        self.store = store ?? SaveStore.shared
        self.rc = rc ?? RemoteConfigService.shared
        self.economyRef = economy
    }

    private var cfg: RCObject { rc.object(.day2Gift) }

    var state: ParcelState {
        let p = store.state.parcel
        if p.claimedAt != nil { return .claimed }
        guard let ready = p.readyAt else { return .none }
        return now >= ready ? .ready : .waiting(readyAt: ready)
    }

    /// Ready at max(tomorrow ready_hour:00, install + min_hours).
    func readyDate(from t: Date) -> Date {
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: t)) ?? t.addingTimeInterval(86_400)
        let morning = cal.date(bySettingHour: cfg.int("ready_hour", 6), minute: 0, second: 0, of: tomorrow) ?? tomorrow
        let minReady = store.state.firstInstallDate.addingTimeInterval(Double(cfg.int("min_hours", 8)) * 3_600)
        return max(morning, minReady)
    }

    func announce() {
        guard store.state.parcel.announcedAt == nil else { return }
        let t = now
        let ready = readyDate(from: t)
        store.update { s in
            s.parcel.announcedAt = t
            s.parcel.readyAt = ready
        }
    }

    /// The day-2 gift (RC day2_gift.reward). Nil until ready.
    func claim() -> RewardBundle? {
        guard state == .ready else { return nil }
        let reward = cfg.decode("reward", as: RewardBundle.self) ?? (RewardBundle.pack(.rare) + .coins(150))
        let t = now
        store.update { $0.parcel.claimedAt = t }
        economy.grant(reward, source: .parcel)
        Analytics.log(.day2GiftClaim(hoursSinceInstall: DayKey.hours(from: store.state.firstInstallDate, to: t)))
        return reward
    }
}
