//
//  ClaimJuice.swift
//  UI
//
//  Round 14, items 7, 8 and 12 (meta screens: daily tasks, daily reward, pass tracks, monthly pass, Today):
//  - `ClaimPulse`: the one pulsing element of a screen breathes in short series with a rest between them
//    (a sleeping task + one-shot animations: no repeatForever, no TimelineView); stops off screen, in the
//    background, under another overlay / when hot (`decorPaused`) and with Reduce Motion.
//  - `ClaimGuard` / `ClaimGate`: a second tap on the same "Claim" within the cooldown does nothing (the model
//    refuses a second grant anyway; this also keeps the sound and the burst from doubling).
//  - `ClaimAll`: "Claim all (N)" for the daily tasks, the season pass and the monthly pass.
//  - `ClaimFX` + `ClaimFXLayer`: the local pay-off of a claim: the reward's painted PNGs (it_coin, it_gem, the
//    pass key, packs...) pop out of the tile and fly into the page header's counter; the summary plaque of a
//    "Claim all". Only ready-made art is drawn (Canvas draws the PNGs, as `FlyingSprites` does).
//  - `ClaimHop`: the tile's short jump; `RewardInfo`: one explaining line per reward kind for the tips
//    (`.rewardTip`) and the first-time toast (`RewardFirstSeen`).
//

import SwiftUI
import UIKit

// MARK: - One pulse per screen

/// Breathes 1 -> 1 + amount -> 1 twice, then rests `rest` seconds. Use it on the single claimable hero of a
/// screen (the first ready "Claim"); every other ready element keeps a static highlight.
struct ClaimPulse: ViewModifier {
    var active: Bool
    var amount: CGFloat = 0.06
    var rest: Double = 2.6
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var scale: CGFloat = 1
    @State private var visible = false

    private var running: Bool {
        active && visible && !decorPaused && !reduceMotion && scenePhase == .active && !SnapshotMode.isActive
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale)
            .onAppear { visible = true }
            .onDisappear { visible = false }
            .task(id: running) {
                guard running else {
                    scale = 1
                    return
                }
                // Let the screen's own appear transition finish first.
                guard await Self.pause(0.45) else { return }
                series: while !Task.isCancelled {
                    for _ in 0..<2 {
                        withAnimation(.easeInOut(duration: 0.22)) { scale = 1 + amount }
                        guard await Self.pause(0.22) else { break series }
                        withAnimation(.easeInOut(duration: 0.26)) { scale = 1 }
                        guard await Self.pause(0.3) else { break series }
                    }
                    guard await Self.pause(max(1, rest)) else { break series }
                }
                scale = 1
            }
    }

    /// Sleeps `seconds`; false when the task was cancelled meanwhile.
    private static func pause(_ seconds: Double) async -> Bool {
        do {
            try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            return !Task.isCancelled
        } catch {
            return false
        }
    }
}

/// One-shot jump of a tile when `trigger` goes up (a reward was claimed): 1 -> 1 + amount -> 1 on springs.
struct ClaimHop: ViewModifier {
    var trigger: Int
    var amount: CGFloat = 0.12
    @State private var up = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(up ? 1 + amount : 1)
            .onChange(of: trigger) { t in
                guard t > 0, !Juice.reduceMotion, !SnapshotMode.isActive else { return }
                withAnimation(.spring(response: 0.16, dampingFraction: 0.5)) { up = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.13) {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.5)) { up = false }
                }
            }
    }
}

extension View {
    /// See `ClaimPulse`: at most one per screen.
    func claimPulse(_ active: Bool, amount: CGFloat = 0.06, rest: Double = 2.6) -> some View {
        modifier(ClaimPulse(active: active, amount: amount, rest: rest))
    }

    /// See `ClaimHop`.
    func claimHop(_ trigger: Int, amount: CGFloat = 0.12) -> some View {
        modifier(ClaimHop(trigger: trigger, amount: amount))
    }
}

// MARK: - Double tap guard

/// Pure cooldown logic of the "Claim" buttons. A claim is named by a `key` ("task:win_levels", "pass:free_3")
/// inside a `group` ("tasks", "pass:<id>"): the same key is refused for `cooldown` seconds after it ran, and
/// every key of a group is refused for `cooldown` seconds after the group's "Claim all".
struct ClaimGuard {
    var cooldown: TimeInterval = 0.6
    private var keys: [String: TimeInterval] = [:]
    private var groups: [String: TimeInterval] = [:]

    init(cooldown: TimeInterval = 0.6) {
        self.cooldown = cooldown
    }

    private func cooling(_ last: TimeInterval?, _ now: TimeInterval) -> Bool {
        guard let last else { return false }
        // A clock that went back (never with the uptime clock) must not lock the button forever.
        return now >= last && now - last < cooldown
    }

    /// True when the single claim may run at `now` (and marks it as run).
    mutating func begin(_ key: String, group: String = "", now: TimeInterval) -> Bool {
        if cooling(groups[group], now) || cooling(keys[group + "/" + key], now) { return false }
        keys[group + "/" + key] = now
        return true
    }

    /// True when the group's "Claim all" may run at `now` (and marks it as run).
    mutating func beginAll(group: String, now: TimeInterval) -> Bool {
        if cooling(groups[group], now) { return false }
        groups[group] = now
        return true
    }
}

/// The app's one `ClaimGuard`, on the monotonic uptime clock.
@MainActor
enum ClaimGate {
    private static var state = ClaimGuard()

    static func begin(_ key: String, group: String = "") -> Bool {
        state.begin(key, group: group, now: ProcessInfo.processInfo.systemUptime)
    }

    static func beginAll(_ group: String) -> Bool {
        state.beginAll(group: group, now: ProcessInfo.processInfo.systemUptime)
    }
}

// MARK: - Claim all

/// "Claim all (N)": what is ready and the claims themselves, in the order the player sees them.
@MainActor
enum ClaimAll {
    struct PassCell: Equatable {
        let track: String
        let step: Int
    }

    struct MonthlyCell: Equatable {
        let day: Int
        let premium: Bool
    }

    /// One reward granted by a "Claim all": `key` names its tile (task id, "free_3", "premium_12").
    struct Claimed: Equatable {
        let key: String
        let reward: RewardBundle
    }

    /// Finished, unclaimed daily tasks.
    static func readyTasks(_ daily: DailySystems) -> [DailyTaskProgress] {
        daily.tasks.filter { $0.isDone && !$0.claimed }
    }

    /// Claims every finished task; what was really granted (a task the model refuses is skipped).
    static func claimTasks(_ daily: DailySystems) -> [Claimed] {
        readyTasks(daily).compactMap { t in
            daily.claimTask(t.id).map { Claimed(key: t.id, reward: $0) }
        }
    }

    /// Reached, unlocked and unclaimed steps of the season pass on `tracks` (step by step, free track first).
    static func readyPassCells(_ events: LiveEvents, _ e: LiveEventDef, tracks: [String]) -> [PassCell] {
        guard e.kind == .pass else { return [] }
        let reached = events.progressValue(for: e)
        guard reached >= 1 else { return [] }
        let p = events.progress(for: e)
        let ids = Set(events.tiers(for: e).map(\.id))
        let claimed = Set(p.claimedTiers)
        var out: [PassCell] = []
        for step in 1...reached {
            for track in tracks {
                let id = "\(track)_\(step)"
                guard ids.contains(id), !claimed.contains(id) else { continue }
                if track == "gold" && !events.hasGoldTrack(e) { continue }
                if track == "platinum" && !events.hasPlatinumTrack(e) { continue }
                out.append(PassCell(track: track, step: step))
            }
        }
        return out
    }

    static func claimPass(_ events: LiveEvents, _ e: LiveEventDef, tracks: [String]) -> [Claimed] {
        readyPassCells(events, e, tracks: tracks).compactMap { c in
            events.claimPassStep(e, step: c.step, track: c.track).map { Claimed(key: "\(c.track)_\(c.step)", reward: $0) }
        }
    }

    /// Claimable days of the monthly pass (day by day, the free reward first).
    static func readyMonthly(_ passes: Passes) -> [MonthlyCell] {
        var out: [MonthlyCell] = []
        for day in 1...max(1, passes.monthlyDays) {
            for premium in [false, true] where passes.canClaimMonthly(day: day, premium: premium) {
                out.append(MonthlyCell(day: day, premium: premium))
            }
        }
        return out
    }

    static func claimMonthly(_ passes: Passes) -> [Claimed] {
        readyMonthly(passes).compactMap { c in
            passes.claimMonthly(day: c.day, premium: c.premium)
                .map { Claimed(key: monthlyKey(day: c.day, premium: c.premium), reward: $0) }
        }
    }

    static func monthlyKey(day: Int, premium: Bool) -> String { "\(premium ? "premium" : "free")_\(day)" }

    /// Everything of `claimed` in one bundle (the summary plaque).
    static func total(_ claimed: [Claimed]) -> RewardBundle {
        claimed.reduce(RewardBundle.empty) { $0 + $1.reward }
    }

    /// Sound of a "Claim all": the coin, then one pop per reward, each a semitone above the one before; the
    /// first already sits a semitone above the usual claim (`SoundEngine.playComboPop`, step 1 = the base note).
    static func playSound(count: Int) {
        SoundEngine.shared.play(.coin)
        Haptics.shared.success()
        for (i, step) in ClaimAllPlan.pitchSteps(count: count).enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + ClaimAllPlan.stagger * Double(i)) {
                SoundEngine.shared.playComboPop(step: step)
                if i > 0 { Haptics.shared.light() }
            }
        }
    }
}

/// Timing and pitch of a "Claim all" (pure).
enum ClaimAllPlan {
    /// Seconds between the bursts (and pops) of a "Claim all".
    static let stagger = 0.09

    /// `playComboPop` steps of a "Claim all" of `count` rewards: 2, 3, 4... (at most 6 pops, never above step 9).
    static func pitchSteps(count: Int) -> [Int] {
        guard count > 0 else { return [] }
        return (0..<min(6, count)).map { min(9, 2 + $0) }
    }
}

// MARK: - Burst sprites (pure plan)

/// One painted sprite of a claim burst.
struct ClaimSprite: Equatable {
    enum Kind: String, Hashable, CaseIterable {
        case coin, gem, token, other
    }

    let art: String
    let kind: Kind
}

enum ClaimSprites {
    static func coinCount(_ amount: Int) -> Int {
        switch amount {
        case ..<1: return 0
        case ..<50: return 3
        case ..<200: return 4
        default: return 5
        }
    }

    static func gemCount(_ amount: Int) -> Int {
        switch amount {
        case ..<1: return 0
        case ..<10: return 2
        case ..<50: return 3
        default: return 4
        }
    }

    /// The sprites of a reward: coins and gems by amount, up to 3 pass keys (when their art ships) and the art
    /// of at most 2 other items. Never more than 14, never an art name that is not given.
    static func plan(coins: Int, gems: Int, tokens: Int, tokenArt: String?, others: [String]) -> [ClaimSprite] {
        var out: [ClaimSprite] = []
        for art in others.prefix(2) { out.append(ClaimSprite(art: art, kind: .other)) }
        if let tokenArt, tokens > 0 {
            out += Array(repeating: ClaimSprite(art: tokenArt, kind: .token), count: min(3, tokens))
        }
        out += Array(repeating: ClaimSprite(art: FlightSprite.gem.art, kind: .gem), count: gemCount(gems))
        out += Array(repeating: ClaimSprite(art: FlightSprite.coin.art, kind: .coin), count: coinCount(coins))
        return out
    }
}

/// Where sprite `j` of `n` is `t` seconds into its burst: pops out of `from` on a fan, hangs for a blink, then
/// flies to `to` (or, with no target, sinks a little and fades).
enum ClaimBurstMath {
    static let pop = 0.32
    static let hold = 0.08
    static let stagger = 0.045
    static let travel = 0.48
    static let fade = 0.36

    struct Pose: Equatable {
        var point: CGPoint
        var scale: CGFloat
        var opacity: Double
    }

    static func landing(_ j: Int) -> Double { pop + hold + Double(max(0, j)) * stagger + travel }

    static func duration(count n: Int, flies: Bool) -> Double {
        flies ? landing(max(0, n - 1)) : pop + hold + fade
    }

    /// Deterministic 0..<1 for sprite `j` of burst `seed`.
    static func noise(_ seed: Int, _ j: Int, _ salt: Int) -> Double {
        let x = sin(Double(seed &* 31 &+ j &* 17 &+ salt &* 101) * 12.9898) * 43_758.5453
        return x - floor(x)
    }

    /// The end of the pop: a fan above the tile, `radius` 30...54 pt.
    static func fanPoint(index j: Int, count n: Int, seed: Int, from: CGPoint) -> CGPoint {
        let spread = min(2.6, 0.55 * Double(max(1, n)))
        let centred = n <= 1 ? 0 : Double(j) / Double(n - 1) - 0.5
        let angle = -Double.pi / 2 + centred * spread + (noise(seed, j, 1) - 0.5) * 0.3
        let radius = 30 + 24 * noise(seed, j, 2)
        return CGPoint(x: from.x + CGFloat(cos(angle) * radius), y: from.y + CGFloat(sin(angle) * radius * 0.85))
    }

    static func state(index j: Int, count n: Int, seed: Int, t: Double, from: CGPoint, to: CGPoint?) -> Pose? {
        guard t >= 0 else { return nil }
        let fan = fanPoint(index: j, count: n, seed: seed, from: from)
        if t < pop {
            let k = t / pop
            let e = CGFloat(Juice.backOut(k))
            let p = CGPoint(x: from.x + (fan.x - from.x) * e, y: from.y + (fan.y - from.y) * e)
            return Pose(point: p, scale: 0.4 + 0.7 * CGFloat(Juice.easeOut(k)), opacity: min(1, t / 0.05))
        }
        guard let to else {
            let u = (t - pop) / (hold + fade)
            guard u < 1 else { return nil }
            return Pose(point: CGPoint(x: fan.x, y: fan.y + 12 * CGFloat(u * u)),
                         scale: 1.1 - 0.2 * CGFloat(u), opacity: 1 - Juice.easeIn(u))
        }
        let start = pop + hold + Double(j) * stagger
        if t < start { return Pose(point: fan, scale: 1.1, opacity: 1) }
        let u = (t - start) / travel
        guard u < 1 else { return nil }
        let e = CGFloat(Juice.easeInOut(u))
        let side: CGFloat = j % 2 == 0 ? -1 : 1
        let ctrl = CGPoint(x: (fan.x + to.x) / 2 + side * CGFloat(18 + 26 * noise(seed, j, 3)),
                           y: min(fan.y, to.y) - 26)
        let x = (1 - e) * (1 - e) * fan.x + 2 * (1 - e) * e * ctrl.x + e * e * to.x
        let y = (1 - e) * (1 - e) * fan.y + 2 * (1 - e) * e * ctrl.y + e * e * to.y
        return Pose(point: CGPoint(x: x, y: y), scale: 1.1 - 0.5 * e, opacity: u > 0.9 ? (1 - u) / 0.1 : 1)
    }
}

// MARK: - Effects of one screen

/// Claim effects of one screen (a `@StateObject` of the screen, drawn by `ClaimFXLayer` on top of it).
@MainActor
final class ClaimFX: ObservableObject {
    struct Burst: Identifiable {
        let id = UUID()
        let sprites: [ClaimSprite]
        let from: CGPoint
        let targets: [ClaimSprite.Kind: CGPoint]
        let start: Date
        let seed: Int

        var flies: Bool { !targets.isEmpty }
        var duration: Double { ClaimBurstMath.duration(count: sprites.count, flies: flies) }
    }

    struct Summary: Identifiable, Equatable {
        let id = UUID()
        let reward: RewardBundle
    }

    @Published private(set) var bursts: [Burst] = []
    @Published private(set) var summary: Summary?
    /// Bumped when the first sprite of a kind lands: its counter in the page header hops (`claimTarget`).
    @Published private(set) var hops: [ClaimSprite.Kind: Int] = [:]

    /// Popups over the home screen: `RewardFlight` already flies the coins and gems into the HUD, so the local
    /// burst leaves them out.
    var skipCurrencies = false
    /// Header counters of the page (global frames). Not published: read when a burst starts.
    private var targets: [ClaimSprite.Kind: CGRect] = [:]
    private var summaryTask: Task<Void, Never>?
    private var seed = 0

    func setTarget(_ kind: ClaimSprite.Kind, frame: CGRect) {
        guard frame.width > 0 else { return }
        targets[kind] = frame
    }

    func removeTarget(_ kind: ClaimSprite.Kind) { targets[kind] = nil }

    /// The reward's sprites pop out of `from` (a global frame; its centre) `delay` seconds from now.
    func burst(_ reward: RewardBundle, from: CGRect, delay: Double = 0) {
        guard !Juice.reduceMotion, !SnapshotMode.isActive, from.width > 0 else { return }
        var coins = reward.coins
        var tokens = reward.eventTokens
        if tokens > 0 && LiveEvents.shared.activePass == nil {
            // No pass runs: the keys were turned into coins (LiveEvents.onTokens).
            coins += tokens * max(0, RemoteConfigService.shared.int(.eventTokensToCoins))
            tokens = 0
        }
        let plain: Set<String> = ["coins", "gems", "tokens"]
        let others = reward.displayItems.filter { !plain.contains($0.id) }.compactMap { RewardIcon.artName($0) }
        let sprites = ClaimSprites.plan(coins: skipCurrencies ? 0 : coins, gems: skipCurrencies ? 0 : reward.gems,
                                        tokens: tokens, tokenArt: EventArt.tokenName(EventArt.passTokenEvent),
                                        others: others)
        guard !sprites.isEmpty else { return }
        var to: [ClaimSprite.Kind: CGPoint] = [:]
        for kind in Set(sprites.map(\.kind)) {
            if let f = targets[kind] { to[kind] = CGPoint(x: f.midX, y: f.midY) }
        }
        seed += 1
        let b = Burst(sprites: sprites, from: CGPoint(x: from.midX, y: from.midY), targets: to,
                      start: Date().addingTimeInterval(delay), seed: seed)
        bursts.append(b)
        for kind in to.keys {
            guard let first = sprites.firstIndex(where: { $0.kind == kind }) else { continue }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay + ClaimBurstMath.landing(first)) { [weak self] in
                self?.hops[kind, default: 0] += 1
                Haptics.shared.light()
            }
        }
        let id = b.id
        DispatchQueue.main.asyncAfter(deadline: .now() + delay + b.duration + 0.1) { [weak self] in
            self?.bursts.removeAll { $0.id == id }
        }
    }

    /// A "Claim all": one burst per claimed tile, a beat apart, then the plaque with the total.
    func burstAll(_ claimed: [ClaimAll.Claimed], frames: ClaimFrames) {
        guard !claimed.isEmpty else { return }
        // At most 8 bursts fly; the plaque still shows the whole total.
        for (i, c) in claimed.prefix(8).enumerated() {
            burst(c.reward, from: frames.rect(c.key), delay: ClaimAllPlan.stagger * Double(i))
        }
        let total = ClaimAll.total(claimed)
        let wait = 0.3 + ClaimAllPlan.stagger * Double(min(8, claimed.count))
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
            self?.showSummary(total)
        }
    }

    /// The "Claim all" plaque with the total, for `seconds`.
    func showSummary(_ reward: RewardBundle, seconds: Double = 1.6) {
        guard !reward.isEmpty else { return }
        summaryTask?.cancel()
        let s = Summary(reward: reward)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.62)) { summary = s }
        summaryTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) { self?.summary = nil }
        }
    }
}

/// Frame of a view in global coordinates, kept in a box that never re-renders the view (as `InfoTip` does).
final class ClaimFrameBox {
    var rect: CGRect = .zero
}

/// The frame boxes of a screen's tiles by key, so a "Claim all" can burst from every claimed tile.
final class ClaimFrames {
    private var boxes: [String: ClaimFrameBox] = [:]

    func box(_ key: String) -> ClaimFrameBox {
        if let b = boxes[key] { return b }
        let b = ClaimFrameBox()
        boxes[key] = b
        return b
    }

    func rect(_ key: String) -> CGRect { boxes[key]?.rect ?? .zero }
}

private struct ClaimFrameReader: ViewModifier {
    let box: ClaimFrameBox

    func body(content: Content) -> some View {
        content.background(GeometryReader { g in
            Color.clear
                .onAppear { box.rect = g.frame(in: .global) }
                .onChange(of: g.frame(in: .global)) { r in box.rect = r }
                // A tile scrolled out of a lazy list must not burst from where it used to be.
                .onDisappear { box.rect = .zero }
        })
    }
}

/// A header counter the sprites of `kind` fly into; hops when the first one lands.
private struct ClaimTarget: ViewModifier {
    @ObservedObject var fx: ClaimFX
    let kind: ClaimSprite.Kind
    @State private var up = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(up ? 1.15 : 1)
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { fx.setTarget(kind, frame: g.frame(in: .global)) }
                    .onChange(of: g.frame(in: .global)) { r in fx.setTarget(kind, frame: r) }
                    .onDisappear { fx.removeTarget(kind) }
            })
            .onChange(of: fx.hops[kind] ?? 0) { _ in
                guard !Juice.reduceMotion else { return }
                withAnimation(.spring(response: 0.16, dampingFraction: 0.45)) { up = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { up = false }
                }
            }
    }
}

extension View {
    /// Keeps this view's global frame in `box` (the tile a claim bursts from).
    func claimFrame(_ box: ClaimFrameBox) -> some View { modifier(ClaimFrameReader(box: box)) }

    /// Marks the page header counter the `kind` sprites of `fx` fly into.
    func claimTarget(_ fx: ClaimFX, _ kind: ClaimSprite.Kind) -> some View {
        modifier(ClaimTarget(fx: fx, kind: kind))
    }

    /// Draws the claim effects of `fx` over this screen.
    func claimFXLayer(_ fx: ClaimFX) -> some View { overlay(ClaimFXLayer(fx: fx)) }
}

/// The bursts and the summary plaque of `fx`, over the whole screen it is attached to.
struct ClaimFXLayer: View {
    @ObservedObject var fx: ClaimFX

    var body: some View {
        GeometryReader { geo in
            let origin = geo.frame(in: .global).origin
            ZStack {
                ForEach(fx.bursts) { b in
                    ClaimBurstView(burst: b, origin: origin)
                }
                if let s = fx.summary {
                    ClaimSummaryPlaque(reward: s.reward)
                        .frame(maxWidth: max(120, min(geo.size.width - 48, 320)))
                        .position(x: geo.size.width / 2, y: geo.size.height * 0.42)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                        .id(s.id)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// One burst: every sprite is a ready PNG drawn in a Canvas; the timeline stops when the last one is gone.
private struct ClaimBurstView: View {
    let burst: ClaimFX.Burst
    let origin: CGPoint
    @State private var finished = false

    private static func size(_ kind: ClaimSprite.Kind) -> CGFloat {
        switch kind {
        case .coin: return 26 * FlightSprite.coin.artScale
        case .gem: return 26 * FlightSprite.gem.artScale
        case .token: return 30
        case .other: return 36
        }
    }

    var body: some View {
        let arts = Array(Set(burst.sprites.map(\.art)))
        let images: [String: UIImage] = Dictionary(uniqueKeysWithValues: arts.compactMap { name in
            UIKitArt.image(name).map { (name, $0) }
        })
        let from = CGPoint(x: burst.from.x - origin.x, y: burst.from.y - origin.y)
        let n = burst.sprites.count
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: finished)) { tl in
            Canvas { ctx, _ in
                let t = tl.date.timeIntervalSince(burst.start)
                guard t >= 0 else { return }
                var resolved: [String: GraphicsContext.ResolvedImage] = [:]
                for (name, ui) in images { resolved[name] = ctx.resolve(Image(uiImage: ui)) }
                for j in 0..<n {
                    let sprite = burst.sprites[j]
                    guard let img = resolved[sprite.art] else { continue }
                    let target = burst.targets[sprite.kind].map { CGPoint(x: $0.x - origin.x, y: $0.y - origin.y) }
                    guard let s = ClaimBurstMath.state(index: j, count: n, seed: burst.seed, t: t, from: from,
                                                       to: target) else { continue }
                    let side = Self.size(sprite.kind) * s.scale
                    var c = ctx
                    c.opacity = s.opacity
                    c.translateBy(x: s.point.x, y: s.point.y)
                    c.draw(img, in: CGRect(x: -side / 2, y: -side / 2, width: side, height: side))
                }
            }
        }
        .task(id: burst.id) {
            finished = false
            let left = burst.start.addingTimeInterval(burst.duration + 0.05).timeIntervalSinceNow
            if left > 0 { try? await Task.sleep(nanoseconds: UInt64(left * 1_000_000_000)) }
            if !Task.isCancelled { finished = true }
        }
        .onDisappear { finished = true }
    }
}

/// "Claim all" total on the painted gold panel.
struct ClaimSummaryPlaque: View {
    let reward: RewardBundle

    var body: some View {
        VStack(spacing: 6) {
            Text(L("common.reward_received"))
                .font(Theme.heading(17))
                .foregroundColor(Theme.ink)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
            RewardRow(reward: Self.shown(reward), iconSize: 24)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(TodayTileBackground(art: "panel_gold", fallback: Theme.gold))
        .shadow(color: .black.opacity(0.45), radius: 10, y: 5)
    }

    /// What the player really got: with no pass running the keys of the bundle became coins.
    @MainActor static func shown(_ reward: RewardBundle) -> RewardBundle {
        guard reward.eventTokens > 0, LiveEvents.shared.activePass == nil else { return reward }
        var r = reward
        r.coins += reward.eventTokens * max(0, RemoteConfigService.shared.int(.eventTokensToCoins))
        r.eventTokens = 0
        return r
    }
}

// MARK: - Page wallet

/// The coin and gem counters of a full-screen page (season pass, monthly pass): the claimed coins and gems fly
/// into them (the home HUD is hidden under the page, `Overlay.coversRewardFlight`).
struct ClaimWallet: View {
    @ObservedObject var fx: ClaimFX
    var size: CGFloat = 14
    @ObservedObject private var economy = Economy.shared

    var body: some View {
        HStack(spacing: 6) {
            CoinLabel(amount: economy.coins, size: size)
                .claimTarget(fx, .coin)
                .infoTip(L("tip.coins"), title: L("tip.coins.title"), id: "coins", longPress: true)
            GemLabel(amount: economy.gems, size: size)
                .claimTarget(fx, .gem)
                .infoTip(L("tip.gems"), title: L("common.gems"), id: "gems", longPress: true)
        }
        .fixedSize()
    }
}

// MARK: - What a reward is (tips and the first-time toast)

@MainActor
enum RewardInfo {
    /// One self-contained line about the reward kind of `id` (`RewardItem.id`), nil for an unknown kind.
    static func text(forID id: String) -> String? {
        switch id {
        case "coins": return L("tip.coins")
        case "gems": return L("tip.gems")
        case "tokens":
            guard let pass = LiveEvents.shared.activePass else { return L("reward.tip.tokens_nopass") }
            return L("reward.tip.tokens") + "\n" + LF("reward.tip.tokens_step", max(1, pass.int("tokens_per_step", 3)))
        case "lives":
            let economy = Economy.shared
            return LF("tip.lives", Int(economy.lifeRegenSeconds / 60), economy.maxLives)
        case "unlimited": return L("reward.tip.unlimited")
        case "booster_random": return L("ladder.tip.random")
        case "stars": return L("reward.tip.blestki")
        case "card": return L("reward.tip.card")
        case "skin": return L("reward.tip.skin")
        case "joker": return L("reward.tip.joker")
        case "photo": return L("reward.tip.photo")
        case "frame": return L("reward.tip.frame")
        case "decor": return L("reward.tip.decor")
        case "chest": return L("reward.tip.chest")
        case "seal":
            let daily = DailySystems.shared
            return LF("ladder.tip.seal", daily.weekSeals, daily.weekSealsTarget)
        case "seeds": return L("reward.tip.seeds")
        case "nectar": return L("tip.nectar")
        case "rolls": return L("reward.tip.rolls")
        default:
            if id.hasPrefix("booster_") { return L("reward.tip.booster") }
            if id.hasPrefix("pack_") { return L("reward.tip.pack") }
            return nil
        }
    }

    /// Bold first line of the tip where the kind has a short name of its own.
    static func title(forID id: String) -> String? {
        switch id {
        case "coins": return L("tip.coins.title")
        case "gems": return L("common.gems")
        case "lives": return L("tip.lives.title")
        case "nectar": return L("gh.nectar")
        default:
            if id.hasPrefix("booster_"), let b = BoosterID(rawValue: String(id.dropFirst("booster_".count))) {
                return b.displayName
            }
            if id.hasPrefix("pack_"), let p = PackType(rawValue: String(id.dropFirst("pack_".count))) {
                return p.displayName
            }
            return nil
        }
    }

    /// Every item of the bundle, one line each (a tile with several rewards).
    static func text(for reward: RewardBundle) -> String {
        var seen: Set<String> = []
        var lines: [String] = []
        for item in reward.displayItems {
            let key = kind(of: item.id)
            guard !seen.contains(key), let line = text(forID: item.id) else { continue }
            seen.insert(key)
            lines.append(line)
        }
        return lines.joined(separator: "\n")
    }

    /// Reward kind for "seen" bookkeeping: every booster is one kind, every pack is one kind.
    nonisolated static func kind(of id: String) -> String {
        if id.hasPrefix("booster_") { return "booster" }
        if id.hasPrefix("pack_") { return "pack" }
        return id
    }
}

/// Remembers which reward kinds the player has already received, for the one-time toast that says what a new
/// kind is. UI-only state: kept in UserDefaults, not in the save.
struct RewardFirstSeen {
    static let defaultsKey = "reward_kinds_seen_v1"
    /// Kinds nobody needs explained (and every player of 1.1 has had many times).
    static let obvious: Set<String> = ["coins", "gems", "lives"]
    /// The least self-explanatory kinds are explained first when one claim brings several new ones.
    static let priority = ["tokens", "stars", "joker", "seal", "nectar", "seeds", "rolls", "photo", "frame",
                           "unlimited", "skin", "decor", "chest", "card", "booster", "pack"]

    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var seen: Set<String> { Set(defaults.stringArray(forKey: Self.defaultsKey) ?? []) }

    /// The one new kind of `kinds` to explain now (marked as seen), nil when nothing is new. The other new kinds
    /// of the same claim stay new: they get their own toast with a later claim.
    func firstNew(in kinds: [String]) -> String? {
        let have = seen
        let fresh = Set(kinds.map { RewardInfo.kind(of: $0) }).subtracting(have).subtracting(Self.obvious)
        guard let pick = Self.priority.first(where: { fresh.contains($0) }) ?? fresh.sorted().first else { return nil }
        defaults.set(Array(have.union([pick])).sorted(), forKey: Self.defaultsKey)
        return pick
    }
}

@MainActor
enum RewardToast {
    /// After a claim: a short toast about the first reward kind of `reward` the player has never had.
    static func noteClaim(_ reward: RewardBundle, store: RewardFirstSeen = RewardFirstSeen()) {
        guard !SnapshotMode.isActive else { return }
        let items = reward.displayItems
        guard let kind = store.firstNew(in: items.map(\.id)),
              let item = items.first(where: { RewardInfo.kind(of: $0.id) == kind }) else { return }
        let text: String?
        if kind == "tokens" {
            text = LiveEvents.shared.activePass == nil ? L("reward.tip.tokens_nopass") : L("reward.tip.tokens")
        } else {
            text = RewardInfo.text(forID: item.id)
        }
        if let text { AppRouter.shared.showToast(text) }
    }
}

extension View {
    /// Explains a reward icon: a tap and a hold both show the tip (for icons with no tap action of their own).
    @MainActor func rewardTip(_ item: RewardItem) -> some View {
        rewardTip(id: item.id)
    }

    /// See `rewardTip(_:)`; `id` is a `RewardItem.id`.
    @MainActor @ViewBuilder func rewardTip(id: String) -> some View {
        if let text = RewardInfo.text(forID: id) {
            let tipID = "reward_" + RewardInfo.kind(of: id)
            self.infoTip(text, title: RewardInfo.title(forID: id), id: tipID)
                .infoTip(text, title: RewardInfo.title(forID: id), id: tipID, longPress: true)
        } else {
            self
        }
    }

    /// One tip for a whole bundle (a tile with several rewards), on tap and on hold.
    @MainActor @ViewBuilder func rewardTip(bundle: RewardBundle) -> some View {
        let text = RewardInfo.text(for: bundle)
        if text.isEmpty {
            self
        } else {
            self.infoTip(text, id: "reward_bundle")
                .infoTip(text, id: "reward_bundle", longPress: true)
        }
    }
}
