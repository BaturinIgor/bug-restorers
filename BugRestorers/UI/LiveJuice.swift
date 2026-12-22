//
//  LiveJuice.swift
//  UI
//
//  Update 1.1 "living game" (Igor, Dec 19: "everything shines, pulses, jumps: the game feels alive").
//  - Rewards fly into the HUD: every coin / gem grant outside a level (daily reward, tasks, passes, purchases,
//    chests, events...) sends a flock of the real coin / gem PNGs from where the player tapped to the HUD
//    counter; the counter hops on each landing and its number ticks up (`RewardFlight`, `RewardFlightHost`).
//    The counter is shown above popups / full-screen pages while its flight runs (a copy at the exact HUD spot),
//    so the coins never fly into a hidden counter.
//  - `TouchTracker`: one non-blocking window gesture recognizer that remembers the last touch-down (the flight's
//    start) and posts `TouchTracker.touchDown` (the idle hint on the board stops on any touch).
//  - `FlightTargetKey` / `flightTarget(in:)`: where a local flight lands (win screen coin counter, pack star meter).
//  - `MenuHop`: a small bounce every ~4 s for the single most important claimable menu button.
//  Reduce Motion: no flights, no hops; the numbers still change.
//  Round 14: `LiveJuice` is the master switch of all of it (RC `juice_v11`, Settings "Fewer effects").
//  Review round 13: a full-screen overlay (shop, pass, events, achievements... `Overlay.coversRewardFlight`) or a
//  sheet over RootView is a cover: only the counter hop, no copy of the counter and no sprites. While the app is
//  inactive (StoreKit sheet, Control Center) new flights wait; in the background pending sprites are dropped and
//  the counters show the true balance at once.
//

import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

// MARK: - Master switch

/// Round 14: one switch for the update 1.1 "living game" effects.
/// - Remote Config `juice_v11` (default true). false = no reward flights, no HUD / menu hops, no restore wave and
///   no idle nudge on the board. Rewards are granted exactly as before (`Economy.earn`): only the show is gone
///   and the counters change at once.
/// - Settings > "Fewer effects" (`Perf.lessEffects`): flights, hops and the wave are off as well. The idle nudge
///   stays (it is help, not decor) as a still glow, because `decorPaused` is on.
@MainActor
enum LiveJuice {
    /// Perf probe (`-nojuice`, App/PerfProbe.swift): everything in this file behaves as switched off.
    nonisolated(unsafe) static var off = false
    /// Remote Config kill switch.
    static var remoteOn: Bool { RemoteConfigService.shared.bool(.juiceV11) }
    /// Reward flights, HUD / menu hops, the restore wave.
    static var motionOn: Bool { !off && allowed(remote: remoteOn, lessEffects: Perf.shared.lessEffects) }
    /// The idle nudge of the board (`BoardView.idleHintAllowed`).
    static var idleHintOn: Bool { remoteOn && !off }

    nonisolated static func allowed(remote: Bool, lessEffects: Bool) -> Bool { remote && !lessEffects }
}

// MARK: - Local flight targets

/// Centre of the view marked `flightTarget(in:)`, in that named coordinate space.
struct FlightTargetKey: PreferenceKey {
    static let defaultValue: CGPoint? = nil
    static func reduce(value: inout CGPoint?, nextValue: () -> CGPoint?) {
        value = value ?? nextValue()
    }
}

extension View {
    /// Publishes this view's centre in the coordinate space `space` (`FlightTargetKey`).
    func flightTarget(in space: String) -> some View {
        background(GeometryReader { g in
            let f = g.frame(in: .named(space))
            Color.clear.preference(key: FlightTargetKey.self, value: CGPoint(x: f.midX, y: f.midY))
        })
    }
}

// MARK: - Touch tracker

/// Remembers the last touch-down anywhere in the app window (window = SwiftUI global coordinates). A gesture
/// recognizer that never recognizes, never cancels or delays touches and runs alongside every other recognizer,
/// so scrolling, buttons and the board drag are untouched. Main thread only.
@MainActor
final class TouchTracker {
    /// Posted on the main thread on every touch-down.
    nonisolated static let touchDown = Notification.Name("TouchTracker.touchDown")

    private(set) static var lastLocation: CGPoint?
    private(set) static var lastTouchAt: Date = .distantPast
    private static weak var installedWindow: UIWindow?

    /// The last touch-down, if it happened within `seconds`.
    static func recentLocation(within seconds: TimeInterval) -> CGPoint? {
        Date().timeIntervalSince(lastTouchAt) <= seconds ? lastLocation : nil
    }

    /// Adds the recognizer to the key window once (again if the window changed).
    static func install() {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
        guard let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first else { return }
        guard window !== installedWindow else { return }
        installedWindow = window
        let r = TouchDownRecorder()
        r.onTouch = { p in
            TouchTracker.lastLocation = p
            TouchTracker.lastTouchAt = Date()
            NotificationCenter.default.post(name: TouchTracker.touchDown, object: nil)
        }
        window.addGestureRecognizer(r)
    }
}

private final class TouchDownRecorder: UIGestureRecognizer, UIGestureRecognizerDelegate {
    var onTouch: ((CGPoint) -> Void)?

    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        requiresExclusiveTouchType = false
        delegate = self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if let t = touches.first, let v = view { onTouch?(t.location(in: v)) }
        // Never leaves .possible here; fails when the touch ends so it never blocks anything.
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }
}

// MARK: - Rewards into the HUD

/// HUD counters a reward can fly into.
enum HUDCurrency: String, CaseIterable, Hashable {
    case coins, gems

    var sprite: FlightSprite { self == .coins ? .coin : .gem }
}

@MainActor
final class RewardFlight: ObservableObject {
    static let shared = RewardFlight()

    struct Flight: Identifiable {
        let id = UUID()
        let currency: HUDCurrency
        let count: Int
        let from: CGPoint
        let to: CGPoint
        let start: Date
    }

    struct Anchor: Equatable {
        var frame: CGRect
        var size: CGFloat
        var token: UUID
    }

    @Published private(set) var flights: [Flight] = []
    /// Granted but not landed yet: the HUD shows `balance - held` so the number ticks up as the coins land.
    @Published private(set) var held: [HUDCurrency: Int] = [:]
    /// Bumped on landings: the counter hops (`hudHop`).
    @Published private(set) var hops: [HUDCurrency: Int] = [:]
    /// Counters drawn above every screen while their flight runs (`RewardFlightHost`).
    @Published private(set) var ghosts: Set<HUDCurrency> = []
    /// HUD counter frames (global), set by the top bar. Not published: read when a flight starts.
    private(set) var anchors: [HUDCurrency: Anchor] = [:]
    private var ghostUntil: [HUDCurrency: Date] = [:]

    /// Grants that fly. Level coins (the win screen has its own flight), the start bundle, refunds and the
    /// in-level crumbs do not.
    private static let flownSources: Set<EarnSource> = [
        .chest, .ad, .iap, .event, .daily, .album, .other, .vip, .achievement, .pass, .exchange,
        .museum, .photo, .joker, .gift, .parcel, .boss,
    ]

    /// The app around the flights in logic tests (RewardFlightTests): where the player is, and a manual clock in
    /// place of the main queue (`advance` runs what is due). The shared instance has none and reads the real app.
    final class TestEnv {
        /// Home screen with no level open (`AppRouter.route == .home && game == nil`).
        var onHome = true
        /// A full-screen RootView overlay hides the HUD.
        var overlayCovers = false
        var reduceMotion = false
        var snapshotMode = false
        private(set) var time: Double = 0
        private var queue: [(at: Double, order: Int, work: () -> Void)] = []
        private var order = 0
        let epoch = Date()
        var date: Date { epoch.addingTimeInterval(time) }

        init() {}

        func schedule(after delay: Double, _ work: @escaping () -> Void) {
            order += 1
            queue.append((time + max(0, delay), order, work))
        }

        /// Moves the clock by `seconds`, running everything due on the way in time order (0 = the next
        /// run-loop tick, including what that work schedules for "now").
        func advance(_ seconds: Double) {
            let target = time + max(0, seconds)
            while let i = queue.indices.filter({ queue[$0].at <= target })
                .min(by: { (queue[$0].at, queue[$0].order) < (queue[$1].at, queue[$1].order) }) {
                let item = queue.remove(at: i)
                time = max(time, item.at)
                item.work()
            }
            time = target
        }
    }

    private let env: TestEnv?

    /// Logic tests: no app observers, no router, no timers of its own (see `TestEnv`).
    init(testEnv: TestEnv) {
        env = testEnv
    }

    private init() {
        env = nil
        let nc = NotificationCenter.default
        nc.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in RewardFlight.shared.resignedActive() }
        }
        nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in RewardFlight.shared.becameActive() }
        }
        nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in RewardFlight.shared.enteredBackground() }
        }
    }

    /// Between willResignActive and didBecomeActive: grants are held (counter keeps the old number) and fly once
    /// the app is active again.
    private var appInactive = false
    /// Bumped when the app goes to the background: landing timers of older flights do nothing.
    private var generation = 0

    // Environment: the real app, or the test stand-in.
    private var onHome: Bool {
        if let env { return env.onHome }
        let router = AppRouter.shared
        return router.route == .home && router.game == nil
    }
    private var reduceMotion: Bool { env?.reduceMotion ?? Juice.reduceMotion }
    private var snapshotMode: Bool { env?.snapshotMode ?? SnapshotMode.isActive }
    private var now: Date { env?.date ?? Date() }
    /// Next run-loop tick.
    private func soon(_ work: @escaping () -> Void) {
        if let env { env.schedule(after: 0, work) } else { DispatchQueue.main.async(execute: work) }
    }
    private func later(_ delay: Double, _ work: @escaping () -> Void) {
        if let env { env.schedule(after: delay, work) } else { DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work) }
    }

    func resignedActive() { appInactive = true }

    func becameActive() {
        appInactive = false
        guard !pending.isEmpty, !flushScheduled else { return }
        flushScheduled = true
        soon { [weak self] in self?.flushPending() }
    }

    /// Background: drop every flight and pending sprite; the counters show the real balance (nothing is lost,
    /// `Economy.earn` already saved it).
    func enteredBackground() {
        generation &+= 1
        pending = [:]
        held = [:]
        flights = []
        ghosts = []
        ghostUntil = [:]
    }

    /// A sheet / cover (`coversRewardFlight()`) or a full-screen RootView overlay is over the home HUD.
    private var covered: Bool {
        coverCount > 0 || (env?.overlayCovers ?? AppRouter.shared.overlays.contains { $0.coversRewardFlight })
    }

    func shown(_ c: HUDCurrency, balance: Int) -> Int { max(0, balance - (held[c] ?? 0)) }

    func register(_ c: HUDCurrency, frame: CGRect, size: CGFloat, token: UUID) {
        guard frame.width > 0 else { return }
        anchors[c] = Anchor(frame: frame, size: size, token: token)
    }

    func unregister(_ c: HUDCurrency, token: UUID) {
        if anchors[c]?.token == token { anchors[c] = nil }
    }

    /// Called by `Economy.earn` for the shared economy.
    func earned(_ currency: Currency, _ amount: Int, source: EarnSource) {
        guard amount > 0, Self.flownSources.contains(source) else { return }
        // Round 14: effects off (RC `juice_v11` false / Settings "Fewer effects"): nothing is held back, the
        // counter shows the new balance at once. No sprites, no hop, no ticks.
        guard LiveJuice.motionOn else { return }
        let c: HUDCurrency
        switch currency {
        case .coins: c = .coins
        case .gems: c = .gems
        default: return
        }
        guard anchors[c] != nil, onHome, !snapshotMode else { return }
        // Reduce Motion, or a system sheet / cover over the home screen (Hall of Fame, Greenhouse): no sprites,
        // sound or haptics behind it, only the counter hop.
        if reduceMotion || covered {
            hops[c, default: 0] += 1
            return
        }
        // Several grants in one run-loop tick (a chest with coins + gems + a bonus) fly as one flight per currency.
        // `held` grows now, so the counter never shows the new balance for a frame before the flight starts.
        held[c, default: 0] += amount
        pending[c, default: 0] += amount
        guard !flushScheduled, !appInactive else { return }
        flushScheduled = true
        soon { [weak self] in self?.flushPending() }
    }

    /// Covers (sheets / full-screen covers) presented over RootView; see `coversRewardFlight()`.
    private var coverCount = 0
    private var pending: [HUDCurrency: Int] = [:]
    private var flushScheduled = false

    func coverAppeared() { coverCount += 1 }
    func coverDisappeared() { coverCount = max(0, coverCount - 1) }

    private func flushPending() {
        flushScheduled = false
        guard !appInactive else { return }
        let batch = pending
        pending = [:]
        for c in HUDCurrency.allCases {
            guard let amount = batch[c], amount > 0 else { continue }
            launch(c, amount)
        }
    }

    /// One flight of `amount` (already added to `held`) into the `c` counter.
    private func launch(_ c: HUDCurrency, _ amount: Int) {
        guard let anchor = anchors[c], onHome, !covered, !reduceMotion, LiveJuice.motionOn else {
            // The target went away within the tick: release the held amount, just hop.
            held[c] = max(0, (held[c] ?? 0) - amount)
            hops[c, default: 0] += 1
            return
        }

        let screen = UIScreen.main.bounds
        let from = TouchTracker.recentLocation(within: 3) ?? CGPoint(x: screen.midX, y: screen.midY)
        // The pill's coin / gem icon: 10 pt padding + half the icon (size + 6) from its leading edge.
        let icon = 10 + (anchor.size + 6) / 2
        let rtl = CoreLocale.isRightToLeft
        let to = CGPoint(x: rtl ? anchor.frame.maxX - icon : anchor.frame.minX + icon, y: anchor.frame.midY)
        let n = Self.spriteCount(amount)
        let lead = 0.2
        let start = now.addingTimeInterval(lead)

        ghostUntil[c] = start.addingTimeInterval(FlyingSprites.duration(count: n) + 0.7)
        withAnimation(.easeOut(duration: 0.2)) { _ = ghosts.insert(c) }
        let flight = Flight(currency: c, count: n, from: from, to: to, start: start)
        flights.append(flight)

        let gen = generation
        var landed = 0
        for j in 0..<n {
            let total = amount * (j + 1) / n
            let chunk = total - landed
            landed = total
            later(lead + FlyingSprites.landing(j)) { [weak self] in
                guard let self, self.generation == gen else { return }
                self.held[c] = max(0, (self.held[c] ?? 0) - chunk)
                if j == 0 || j == n - 1 || j % 2 == 0 { self.hops[c, default: 0] += 1 }
                guard self.env == nil else { return }
                SoundEngine.shared.playCoinTick(j)
                if j % 2 == 0 { Haptics.shared.light() }
            }
        }
        later(lead + FlyingSprites.duration(count: n) + 0.1) { [weak self] in
            self?.flights.removeAll { $0.id == flight.id }
        }
        later(lead + FlyingSprites.duration(count: n) + 0.75) { [weak self] in
            guard let self, self.generation == gen, let until = self.ghostUntil[c],
                  self.now >= until.addingTimeInterval(-0.05) else { return }
            withAnimation(.easeIn(duration: 0.25)) { _ = self.ghosts.remove(c) }
        }
    }

    /// 3 sprites for a handful, up to 10 for a big reward.
    static func spriteCount(_ amount: Int) -> Int {
        switch amount {
        case ..<10: return 3
        case ..<50: return 5
        case ..<200: return 7
        case ..<1000: return 9
        default: return 10
        }
    }
}

/// Above every screen (RootView): the flights and, while they run, the target counters themselves.
struct RewardFlightHost: View {
    @ObservedObject private var flight = RewardFlight.shared
    @ObservedObject private var economy = Economy.shared

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(HUDCurrency.allCases.filter { flight.ghosts.contains($0) }, id: \.self) { c in
                if let a = flight.anchors[c] {
                    ghost(c, size: a.size)
                        .hudHop(c)
                        .position(x: a.frame.midX, y: a.frame.midY)
                        .transition(.opacity)
                }
            }
            ForEach(flight.flights) { f in
                FlyingSprites(count: f.count, from: f.from, to: f.to, start: f.start, sprite: f.currency.sprite, size: 30)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { TouchTracker.install() }
    }

    /// The same pill as the top bar (with its "+"), so it sits exactly over the real one.
    @ViewBuilder private func ghost(_ c: HUDCurrency, size: CGFloat) -> some View {
        switch c {
        case .coins:
            CoinLabel(amount: flight.shown(.coins, balance: economy.coins), size: size, onPlus: {})
        case .gems:
            GemLabel(amount: flight.shown(.gems, balance: economy.gems), size: size, onPlus: {})
        }
    }
}

// MARK: - HUD modifiers

/// On the root of a `.sheet` / `.fullScreenCover` presented over RootView: while it is up, reward flights
/// (drawn under it, in RootView) only hop the counter - no sprites, sound or haptics.
private struct RewardFlightCover: ViewModifier {
    @State private var counted = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard !counted else { return }
                counted = true
                RewardFlight.shared.coverAppeared()
            }
            .onDisappear {
                guard counted else { return }
                counted = false
                RewardFlight.shared.coverDisappeared()
            }
    }
}

extension View {
    /// See `RewardFlightCover`.
    func coversRewardFlight() -> some View { modifier(RewardFlightCover()) }
}

private struct HUDAnchorReader: ViewModifier {
    let currency: HUDCurrency
    let size: CGFloat
    @State private var token = UUID()

    func body(content: Content) -> some View {
        content.background(GeometryReader { g in
            let f = g.frame(in: .global)
            Color.clear
                .onAppear { RewardFlight.shared.register(currency, frame: f, size: size, token: token) }
                .onChange(of: f) { nf in RewardFlight.shared.register(currency, frame: nf, size: size, token: token) }
                .onDisappear { RewardFlight.shared.unregister(currency, token: token) }
        })
    }
}

/// Scale 1 -> 1.15 -> 1 (spring) on every landing of a reward flight into this counter.
private struct HUDHop: ViewModifier {
    let currency: HUDCurrency
    @ObservedObject private var flight = RewardFlight.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var up = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(up ? 1.15 : 1)
            .onChange(of: flight.hops[currency] ?? 0) { _ in
                // Reduce Motion: no spring, the number just changes.
                guard !reduceMotion, !Juice.reduceMotion, LiveJuice.motionOn else { return }
                withAnimation(.spring(response: 0.16, dampingFraction: 0.45)) { up = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { up = false }
                }
            }
    }
}

extension View {
    /// Marks the HUD counter reward flights land on (top bar only).
    func hudAnchor(_ c: HUDCurrency, size: CGFloat) -> some View { modifier(HUDAnchorReader(currency: c, size: size)) }
    /// Hops on each landing of a reward flight into `c`.
    func hudHop(_ c: HUDCurrency) -> some View { modifier(HUDHop(currency: c)) }
    /// Small bounce every `period` seconds while `active` (claimable menu button). Only one per screen.
    func menuHop(_ active: Bool, period: Double = 4) -> some View { modifier(MenuHop(active: active, period: period)) }
}

// MARK: - Menu "new" hop

/// A claimable menu button jumps up 7 pt and lands with a little squash, once every `period` seconds. Driven by a
/// sleeping task + one-shot SwiftUI springs (no TimelineView, nothing runs between hops); stops off screen, in
/// the background, when the device is hot (`decorPaused`) and under Reduce Motion.
struct MenuHop: ViewModifier {
    var active: Bool
    var period: Double = 4
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var lift: CGFloat = 0
    @State private var squash: CGFloat = 1
    @State private var visible = false

    @MainActor private var running: Bool {
        active && visible && !decorPaused && !reduceMotion && scenePhase == .active && !SnapshotMode.isActive
            && LiveJuice.motionOn
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(x: 2 - squash, y: squash, anchor: .bottom)
            .offset(y: lift)
            .onAppear { visible = true }
            .onDisappear { visible = false }
            .task(id: running) {
                guard running else { return }
                let ns = UInt64(max(1.5, period) * 1_000_000_000)
                while !Task.isCancelled {
                    do { try await Task.sleep(nanoseconds: ns) } catch { break }
                    withAnimation(.easeOut(duration: 0.16)) { lift = -7; squash = 1.04 }
                    do { try await Task.sleep(nanoseconds: 160_000_000) } catch { break }
                    withAnimation(.easeIn(duration: 0.14)) { lift = 0; squash = 1 }
                    do { try await Task.sleep(nanoseconds: 140_000_000) } catch { break }
                    withAnimation(.spring(response: 0.18, dampingFraction: 0.4)) { squash = 0.94 }
                    do { try await Task.sleep(nanoseconds: 90_000_000) } catch { break }
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { squash = 1 }
                }
                lift = 0
                squash = 1
            }
    }
}

// MARK: - Restore wave

/// Update 1.1: the colour wave of a restoration. While a grime wipe runs (`progress` 0 -> 1, left to right), a
/// warm band trailing the wipe edge makes the freshly cleaned paint glow (overlay blend: colours pop, nothing is
/// painted on top) and painted sparkles (it_sparkle PNG) twinkle up where the edge passes. Animatable: SwiftUI
/// drives it with the wipe's own animation (no TimelineView); invisible at rest and under Reduce Motion.
struct RestoreWave: View, Animatable {
    var progress: CGFloat
    var sparkles: Int = 12
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let band = max(24, w * 0.38)
            let live = !reduceMotion && progress > 0.001 && progress < 0.999 && LiveJuice.motionOn
            if live {
                ZStack(alignment: .topLeading) {
                    LinearGradient(colors: [Color(hex: "#FFD36B").opacity(0), Color(hex: "#FFD36B").opacity(0.55),
                                            Color(hex: "#FFF6D8").opacity(0.75), Color(hex: "#FF9E6B").opacity(0.45),
                                            Color(hex: "#FF9E6B").opacity(0)],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: band, height: h)
                        // trails the wipe edge: the glow sits on the paint that was just cleaned
                        .position(x: w * progress - band * 0.35, y: h / 2)
                        .blendMode(.overlay)
                        // fades in at the start and out at the end of the sweep
                        .opacity(Double(min(1, progress * 6, (1 - progress) * 6)))
                    sparkleLayer(width: w, height: h)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func sparkleLayer(width w: CGFloat, height h: CGFloat) -> some View {
        let ui = UIKitArt.image("it_sparkle")
        let p = progress
        let n = sparkles
        return Canvas { ctx, _ in
            guard let ui, n > 0 else { return }
            let img = ctx.resolve(Image(uiImage: ui))
            for i in 0..<n {
                let nx = (CGFloat(i) + 0.2 + 0.6 * BoardRenderer.noise(i, 17, 5)) / CGFloat(n)
                let age = (p - nx) / 0.2
                guard age >= 0, age < 1 else { continue }
                let k = sin(Double(age) * .pi)
                let s = (8 + 12 * BoardRenderer.noise(i, 3, 29)) * CGFloat(0.5 + 0.5 * k)
                let x = w * nx
                let y = h * (0.1 + 0.8 * BoardRenderer.noise(i, 11, 7)) - 14 * age
                var c = ctx
                c.opacity = k
                c.translateBy(x: x, y: y)
                c.rotate(by: .degrees(Double(age) * 90))
                c.draw(img, in: CGRect(x: -s / 2, y: -s / 2, width: s, height: s))
            }
        }
    }
}

// MARK: - Covers

extension Overlay {
    /// Review round 13: full-screen pages over the home screen (many with their own currency header: shop, pass,
    /// events). A reward granted under one only hops the hidden HUD counter: no copy of the counter over the
    /// page's title and no sprites. Popups (dimmed, the HUD stays visible around them) keep the flight.
    var coversRewardFlight: Bool {
        switch self {
        case .dailyReward, .dailyTasks, .dailyPuzzle, .adLadder, .luckyWheel, .starChest, .surpriseChest, .offer,
             .livesEmpty, .levelStart, .notificationsAsk, .museumTask, .purchaseReward, .today:
            return false
        default:
            return true
        }
    }
}
