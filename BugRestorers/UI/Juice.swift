//
//  Juice.swift
//  UI
//
//  Shared game-feel layer (docs/08-game-feel.md): move tiers (Yum / Glutton / Feast), the combo
//  between moves, the Russian plural helper, easing curves, a fixed-capacity particle pool drawn in
//  one Canvas (TimelineView runs only while particles live), the shake + zoom kick, a counting
//  number, holo foil, streak flames, burst rays, wobble / pulse modifiers and the
//  "Restoration complete" stamp. Reduce Motion: no shake, zoom, confetti, flames, wobble or hops;
//  fades stay.
//

import SwiftUI
import UIKit

// MARK: - Curves and flags

enum Juice {
    /// Reduce Motion from outside a view (inside views prefer `@Environment(\.accessibilityReduceMotion)`).
    static var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled }

    static func clamp01(_ x: Double) -> Double { min(1, max(0, x)) }
    static func easeOut(_ x: Double) -> Double { let k = clamp01(x); return 1 - pow(1 - k, 3) }
    static func easeIn(_ x: Double) -> Double { let k = clamp01(x); return k * k }
    static func easeInOut(_ x: Double) -> Double {
        let k = clamp01(x)
        return k < 0.5 ? 4 * k * k * k : 1 - pow(-2 * k + 2, 3) / 2
    }
    /// Ease-out back (overshoot 1.70158).
    static func backOut(_ x: Double) -> Double {
        let k = clamp01(x), c1 = 1.70158, c3 = c1 + 1
        return 1 + c3 * pow(k - 1, 3) + c1 * pow(k - 1, 2)
    }
    /// Damped shake offset: A * e^(-6k) * sin(2 pi n k), k = 0...1.
    static func damped(_ k: Double, amplitude: Double, shakes: Double) -> Double {
        guard k > 0, k < 1 else { return 0 }
        return amplitude * exp(-6 * k) * sin(2 * .pi * shakes * k)
    }
    /// Zoom punch over the kick: 1/3 of the time in (ease-out), 2/3 back (ease-in-out).
    static func punch(_ k: Double, amount: Double) -> Double {
        guard k > 0, k < 1 else { return 0 }
        if k < 1.0 / 3 { return amount * easeOut(k * 3) }
        return amount * (1 - easeInOut((k - 1.0 / 3) * 1.5))
    }
}

// MARK: - Move tiers

/// Live tier of a move (section 2): reached at the 6th, 10th and 15th eaten cell.
enum MoveTier: Int, Comparable {
    case none = 0, yum, glutton, feast

    static func < (a: MoveTier, b: MoveTier) -> Bool { a.rawValue < b.rawValue }

    static func forCells(_ n: Int) -> MoveTier { n >= 15 ? .feast : n >= 10 ? .glutton : n >= 6 ? .yum : .none }
    /// The tier reached exactly when the n-th cell (1-based) is eaten, else `.none`.
    static func reached(atCell n: Int) -> MoveTier { n == 15 ? .feast : n == 10 ? .glutton : n == 6 ? .yum : .none }

    var textKey: String {
        switch self {
        case .none, .yum: return "game.yum"
        case .glutton: return "game.glutton"
        case .feast: return "game.feast"
        }
    }
    var fontSize: CGFloat { self == .feast ? 64 : self == .glutton ? 54 : 44 }
    var shake: CGFloat { self == .feast ? 10 : self == .glutton ? 6 : 0 }
    var shakes: CGFloat { self == .feast ? 4 : 3 }
    var kickDuration: Double { self == .feast ? 0.48 : self == .glutton ? 0.32 : 0.27 }
    var zoom: CGFloat { self == .feast ? 0.08 : self == .glutton ? 0.05 : 0.025 }
    var flash: Double { self == .feast ? 0.35 : self == .glutton ? 0.22 : 0 }

    /// Sound + haptic of reaching the tier.
    @MainActor func fire() {
        switch self {
        case .none: break
        case .yum:
            SoundEngine.shared.play(.yum)
            Haptics.shared.medium()
        case .glutton:
            SoundEngine.shared.play(.glutton)
            Haptics.shared.play(.glutton)
        case .feast:
            SoundEngine.shared.play(.feast)
            Haptics.shared.play(.feast)
        }
    }
}

// MARK: - Combo

/// Combo between moves (section 3). A good move eats >= `goodThreshold` cells; the ladybug is neutral.
struct ComboState: Equatable {
    var streak = 0
    var mult = 1
    var points = 0

    static let zero = ComboState()

    /// ceil(grime layers of the level / par), at least 1.
    static func goodThreshold(_ level: LevelDef) -> Int {
        var layers = 0
        for (i, g) in level.grime.enumerated() where g >= 0 {
            layers += max(1, i < level.layers.count ? level.layers[i] : 1)
        }
        let par = max(1, level.par)
        return max(1, (layers + par - 1) / par)
    }

    static func multiplier(streak: Int) -> Int { min(5, 1 + streak / 2) }

    func after(cells: Int, threshold: Int, species: Species) -> ComboState {
        if species == .ladybug { return self }
        let good = cells >= threshold
        let s = good ? streak + 1 : 0
        let m = ComboState.multiplier(streak: s)
        return ComboState(streak: s, mult: m, points: points + (good ? m - 1 : 0))
    }

    /// Coins at the end of the level: 5 per point, at most 40.
    var bonusCoins: Int { min(40, 5 * points) }
}

// MARK: - Plural

/// Plural form of `base` + ".one" / ".few" / ".many" for `n`, formatted with `n`.
/// Russian / Ukrainian and Polish use their own rules; every other language uses one / many.
func LP(_ base: String, _ n: Int) -> String {
    let form: String
    let m10 = n % 10, m100 = n % 100
    switch CoreLocale.language {
    case .ru, .uk:
        if m10 == 1 && m100 != 11 { form = "one" }
        else if (2...4).contains(m10) && !(12...14).contains(m100) { form = "few" }
        else { form = "many" }
    case .pl:
        if n == 1 { form = "one" }
        else if (2...4).contains(m10) && !(12...14).contains(m100) { form = "few" }
        else { form = "many" }
    default:
        form = n == 1 ? "one" : "many"
    }
    return LF("\(base).\(form)", n)
}

// MARK: - Particles

enum ParticleShape: UInt8 { case square, spark, dot, coin }

/// One particle; its motion is a pure function of the time since `birth` (no per-frame state).
struct Particle {
    var x: CGFloat = 0
    var y: CGFloat = 0
    var vx: CGFloat = 0
    var vy: CGFloat = 0
    var gravity: CGFloat = 0
    var birth: Double = 0
    var life: Double = 0
    var size: CGFloat = 4
    var rot: CGFloat = 0
    var spin: CGFloat = 0
    var color: Color = Theme.goldLight
    var shape: ParticleShape = .square
}

/// Fixed-capacity ring buffer of particles (<= 300 alive, the oldest is overwritten). The storage is
/// allocated once; `active` is published only when the field wakes up or goes quiet, never per frame.
final class ParticleField: ObservableObject {
    static let capacity = 300

    private(set) var items: [Particle]
    private var next = 0
    private var until: Double = 0
    private var generation = 0
    @Published private(set) var active = false

    init(capacity: Int = ParticleField.capacity) {
        items = Array(repeating: Particle(), count: max(1, capacity))   // never 0: spawn() takes % count
    }

    static var now: Double { Date().timeIntervalSinceReferenceDate }

    func spawn(_ p: Particle) {
        items[next] = p
        next = (next + 1) % items.count
        wake(until: p.birth + p.life)
    }

    func clear() {
        for i in items.indices { items[i].life = 0 }
        until = 0
        generation += 1
        if active { active = false }
    }

    private func wake(until t: Double) {
        guard t > until else { return }
        until = t
        generation += 1
        let gen = generation
        if !active { active = true }
        let delay = max(0, t - ParticleField.now) + 0.05
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.generation == gen else { return }
            self.active = false
        }
    }

    // MARK: Emitters (no-ops under Reduce Motion)

    /// Confetti / pixel squares bursting from `point`. `up` biases the burst upward.
    func confetti(at point: CGPoint, count: Int, colors: [Color], speed: CGFloat = 420, up: Bool = true,
                  life: Double = 1.6, size: CGFloat = 7, delay: Double = 0) {
        guard !Juice.reduceMotion, !colors.isEmpty else { return }
        let t0 = ParticleField.now + delay
        for i in 0..<count {
            let a: CGFloat = up ? CGFloat.random(in: -.pi * 0.95 ... -.pi * 0.05) : CGFloat.random(in: 0 ... 2 * .pi)
            let v = speed * CGFloat.random(in: 0.45...1.0)
            spawn(Particle(x: point.x, y: point.y, vx: cos(a) * v, vy: sin(a) * v, gravity: speed * 1.5,
                           birth: t0 + Double(i % 6) * 0.01, life: life * Double.random(in: 0.75...1.0),
                           size: size * CGFloat.random(in: 0.7...1.3), rot: CGFloat.random(in: 0...6),
                           spin: CGFloat.random(in: -9...9), color: colors[i % colors.count], shape: .square))
        }
    }

    /// Ring of sparks (star landing, new card, node unlock).
    func sparks(at point: CGPoint, count: Int, color: Color = Theme.goldLight, speed: CGFloat = 160,
                life: Double = 0.55, size: CGFloat = 7, delay: Double = 0) {
        guard !Juice.reduceMotion else { return }
        let t0 = ParticleField.now + delay
        for i in 0..<count {
            let a = CGFloat(i) / CGFloat(max(1, count)) * 2 * .pi + CGFloat.random(in: -0.2...0.2)
            let v = speed * CGFloat.random(in: 0.7...1.1)
            spawn(Particle(x: point.x, y: point.y, vx: cos(a) * v, vy: sin(a) * v, gravity: speed * 0.6,
                           birth: t0, life: life, size: size * CGFloat.random(in: 0.7...1.2), rot: 0,
                           spin: CGFloat.random(in: -4...4), color: color, shape: .spark))
        }
    }

    func draw(_ ctx: GraphicsContext, now: Double) {
        for p in items {
            let age = now - p.birth
            guard p.life > 0, age >= 0, age < p.life else { continue }
            let t = CGFloat(age)
            let k = age / p.life
            let x = p.x + p.vx * t
            let y = p.y + p.vy * t + 0.5 * p.gravity * t * t
            var c = ctx
            c.opacity = k > 0.7 ? (1 - k) / 0.3 : 1
            c.translateBy(x: x, y: y)
            c.rotate(by: .radians(Double(p.rot + p.spin * t)))
            let s = p.size
            switch p.shape {
            case .square:
                // flutter: the square flips around one axis
                let w = s * CGFloat(abs(cos(Double(p.spin * t) * 0.7)) * 0.8 + 0.2)
                c.fill(Path(CGRect(x: -w / 2, y: -s / 2, width: w, height: s)), with: .color(p.color))
            case .spark:
                let g = s * CGFloat(1 - k * 0.6)
                c.fill(BugPainter.drawSparkleShape(center: .zero, size: g), with: .color(p.color))
            case .dot:
                c.fill(Path(ellipseIn: CGRect(x: -s / 2, y: -s / 2, width: s, height: s)), with: .color(p.color))
            case .coin:
                CanvasArt.drawCoin(c, in: CGRect(x: -s / 2, y: -s / 2, width: s, height: s))
            }
        }
    }
}

/// Full-size particle layer; animates only while particles live.
struct ParticleLayer: View {
    @ObservedObject var field: ParticleField

    var body: some View {
        // 60 fps cap: uncapped it ran at 120 Hz on ProMotion iPhones during every burst (win reveal, stars).
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !field.active)) { timeline in
            Canvas { ctx, _ in
                field.draw(ctx, now: timeline.date.timeIntervalSinceReferenceDate)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Kick (shake + zoom punch)

/// Damped shake plus a zoom punch. Animate `progress` by +1 with `.linear(duration:)` per kick; the
/// fractional part is the kick time (0 at rest).
struct KickEffect: GeometryEffect {
    var progress: CGFloat
    var shake: CGFloat
    var shakes: CGFloat
    var zoom: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let k = Double(progress - floor(progress))
        let dx = CGFloat(Juice.damped(k, amplitude: Double(shake), shakes: Double(shakes)))
        let dy = CGFloat(Juice.damped(k, amplitude: Double(shake) * 0.35, shakes: Double(shakes) * 1.3))
        let s = 1 + CGFloat(Juice.punch(k, amount: Double(zoom)))
        var t = CGAffineTransform(translationX: size.width / 2, y: size.height / 2)
        t = t.scaledBy(x: s, y: s)
        t = t.translatedBy(x: -size.width / 2 + dx, y: -size.height / 2 + dy)
        return ProjectionTransform(t)
    }
}

// MARK: - Counting number

/// A number that rolls between values when animated (coin counter, star meter).
struct CountingText: View, Animatable {
    var value: Double
    var font: Font = Theme.font(18, .heavy)
    var color: Color = Theme.textOnDark

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text("\(Int(value.rounded()))")
            .font(font)
            .foregroundColor(color)
            .monospacedDigit()
    }
}

// MARK: - Modifiers

/// Wobble +-angle three times over 0.6 s every `period` seconds while `active` (daily gift, chest).
struct WobbleModifier: ViewModifier {
    var active: Bool
    var angle: Double = 8
    var period: Double = 2.4
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if active && !reduceMotion {
            // Ticks (30 fps) only during the 0.6 s wobble of each period, and only while on screen and active.
            PeriodicBurst(period: period, sweep: 0.6) { t in
                let a: Double = t.map { (x: Double) -> Double in angle * sin(x / 0.6 * 6 * Double.pi) * (1 - x / 0.6) } ?? 0
                content.rotationEffect(.degrees(a))
            }
        } else {
            content
        }
    }
}

/// Soft breathing scale 1 ... 1 + amount (CTA buttons, near-miss text). Static under Reduce Motion.
/// Build 103 (Igor, iPhone 16: the pulsing buttons stuttered): was a 20 fps TimelineView that rebuilt the content
/// every tick, visibly stepping, and swapped the view identity whenever `active` changed. Now one repeatForever
/// scale on the finished layer (no body re-evaluation per frame, smooth at the display rate), gated by
/// `decorLoop` (only on screen, app active, not hot / covered, Reduce Motion off).
struct PulseModifier: ViewModifier {
    var active: Bool
    var amount: CGFloat = 0.04
    var period: Double = 1.2
    @State private var up = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(up ? 1 + amount : 1)
            .decorLoop(enabled: active, start: {
                withAnimation(.easeInOut(duration: max(0.2, period / 2)).repeatForever(autoreverses: true)) { up = true }
            }, stop: { up = false })
    }
}

/// Plays a short burst of `sweep` seconds every `period` seconds (aligned to the reference clock, so glints on one
/// screen stay in sync). Uses only the built-in `.animation(minimumInterval: 1/30, paused:)` schedule: the timeline
/// is paused between bursts, off screen (`.task` is cancelled on disappear) and while the app is not active.
/// Replaces the custom `GlintSchedule` TimelineSchedule (audit 13.1: a custom schedule once walked millions of
/// entries on the main thread and froze the win screen, TF 43-63). `content` gets the burst time 0..<sweep, or nil
/// between bursts.
struct PeriodicBurst<Content: View>: View {
    let period: Double
    let sweep: Double
    @ViewBuilder let content: (Double?) -> Content
    @Environment(\.scenePhase) private var scenePhase
    /// Review round 13: also stops under popups / covers (RootView `decorPaused`), when hot, in the eco thermal tier
    /// (`decorFPSScale` < 1), off screen, under Reduce Motion and in SnapshotMode.
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.decorFPSScale) private var decorFPSScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var burstStart: Date?
    @State private var visible = false

    private var running: Bool {
        scenePhase == .active && visible && !decorPaused && decorFPSScale >= 1 && !reduceMotion
            && !SnapshotMode.isActive
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: burstStart == nil || !running)) { tl in
            content(running ? phase(at: tl.date) : nil)
        }
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .task(id: running) {
            guard running else { burstStart = nil; return }
            let period = max(0.2, self.period)
            while !Task.isCancelled {
                let now = Date().timeIntervalSinceReferenceDate
                let next = ((now / period).rounded(.down) + 1) * period
                do { try await Task.sleep(nanoseconds: UInt64(max(0.01, next - now) * 1_000_000_000)) } catch { break }
                burstStart = Date(timeIntervalSinceReferenceDate: next)
                do { try await Task.sleep(nanoseconds: UInt64(min(sweep, period - 0.05) * 1_000_000_000)) } catch { break }
                burstStart = nil
            }
            burstStart = nil
        }
    }

    private func phase(at date: Date) -> Double? {
        guard let start = burstStart else { return nil }
        let t = date.timeIntervalSince(start)
        return t < sweep ? max(0, t) : nil
    }
}

struct GlintModifier: ViewModifier {
    var active: Bool
    var period: Double = 2.5
    var opacity: Double = 0.55
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if active && !reduceMotion {
            content.overlay(
                GeometryReader { geo in
                    // Ticks only during the 0.7 s sweep (30 fps) and is paused until the next period (built-in schedule).
                    PeriodicBurst(period: period, sweep: 0.7) { t in
                        let k: Double = min(1, (t ?? 0) / 0.7)
                        LinearGradient(colors: [Color.white.opacity(0), Color.white.opacity(opacity), Color.white.opacity(0)],
                                       startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 0.35)
                            .rotationEffect(.degrees(20))
                            .offset(x: -geo.size.width * 0.5 + geo.size.width * 1.6 * CGFloat(k))
                            .opacity(t == nil ? 0 : 1)
                    }
                }
                .mask { content }
                .allowsHitTesting(false)
            )
        } else {
            content
        }
    }
}

extension View {
    func juiceWobble(_ active: Bool, angle: Double = 8, period: Double = 2.4) -> some View {
        modifier(WobbleModifier(active: active, angle: angle, period: period))
    }
    func juicePulse(_ active: Bool, amount: CGFloat = 0.04, period: Double = 1.2) -> some View {
        modifier(PulseModifier(active: active, amount: amount, period: period))
    }
    func juiceGlint(_ active: Bool, period: Double = 2.5, opacity: Double = 0.55) -> some View {
        modifier(GlintModifier(active: active, period: period, opacity: opacity))
    }
}

// MARK: - Shapes and overlays

/// Rotating light rays behind a card / burst (rarity glow, NEW burst).
struct BurstRays: View {
    var color: Color
    var rays: Int = 12
    var spinning = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.decorFPSScale) private var decorFPSScale
    @State private var onScreen = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / (30 * decorFPSScale),
                                paused: !spinning || reduceMotion || !onScreen || scenePhase != .active || decorPaused)) { tl in
            Canvas { ctx, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let r = min(size.width, size.height) / 2
                let a0 = spinning && !reduceMotion ? tl.date.timeIntervalSinceReferenceDate * 0.5 : 0
                for i in 0..<rays {
                    let a = a0 + Double(i) / Double(rays) * 2 * .pi
                    let w = .pi / Double(rays) * 0.55
                    var p = Path()
                    p.move(to: c)
                    p.addLine(to: CGPoint(x: c.x + r * CGFloat(cos(a - w)), y: c.y + r * CGFloat(sin(a - w))))
                    p.addLine(to: CGPoint(x: c.x + r * CGFloat(cos(a + w)), y: c.y + r * CGFloat(sin(a + w))))
                    p.closeSubpath()
                    ctx.fill(p, with: .radialGradient(Gradient(colors: [color.opacity(0.75), color.opacity(0)]),
                                                      center: c, startRadius: 0, endRadius: r))
                }
            }
        }
        .allowsHitTesting(false)
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        .accessibilityHidden(true)
    }
}

/// Holographic foil for 4-5 star cards: a rainbow band crossing diagonally every 1.6 s plus twinkles.
struct HoloFoil: View {
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.decorFPSScale) private var decorFPSScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / (30 * decorFPSScale), paused: reduceMotion || !onScreen || scenePhase != .active || decorPaused)) { tl in
            Canvas { ctx, size in
                let t = tl.date.timeIntervalSinceReferenceDate
                let k = CGFloat((t / 1.6).truncatingRemainder(dividingBy: 1))
                let d = size.width + size.height
                let x = -size.height + d * 1.2 * k - d * 0.1
                var band = Path()
                band.move(to: CGPoint(x: x, y: size.height))
                band.addLine(to: CGPoint(x: x + size.width * 0.45, y: size.height))
                band.addLine(to: CGPoint(x: x + size.width * 0.45 + size.height, y: 0))
                band.addLine(to: CGPoint(x: x + size.height, y: 0))
                band.closeSubpath()
                var c = ctx
                c.blendMode = .screen
                c.opacity = 0.55
                c.fill(band, with: .linearGradient(Gradient(colors: [Theme.red.opacity(0), Theme.coin, Theme.green, Theme.blue, Theme.purple.opacity(0)]),
                                                   startPoint: CGPoint(x: x, y: size.height),
                                                   endPoint: CGPoint(x: x + size.width * 0.45, y: size.height)))
                for i in 0..<7 {
                    let ph = (t * 1.3 + Double(i) * 0.37).truncatingRemainder(dividingBy: 1)
                    let a = sin(ph * .pi)
                    let px = size.width * BoardRenderer.noise(i, 3, 7)
                    let py = size.height * BoardRenderer.noise(i, 5, 11)
                    var s = ctx
                    s.opacity = a
                    s.fill(BugPainter.drawSparkleShape(center: CGPoint(x: px, y: py), size: 5 + 4 * CGFloat(a)),
                           with: .color(Color.white))
                }
            }
        }
        .allowsHitTesting(false)
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        .accessibilityHidden(true)
    }
}

/// Flames licking around a round button (first-try streak >= 3). 9 tongues flickering at 24 fps.
struct StreakFlames: View {
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.decorFPSScale) private var decorFPSScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / (24 * decorFPSScale), paused: reduceMotion || !onScreen || scenePhase != .active || decorPaused)) { tl in
            Canvas { ctx, size in
                let t = reduceMotion ? 0 : tl.date.timeIntervalSinceReferenceDate
                let w = size.width
                let base = size.height * 0.62
                for i in 0..<9 {
                    let fx = w * (0.08 + 0.84 * CGFloat(i) / 8)
                    let flick = 0.75 + 0.25 * sin(t * (9 + Double(i)) + Double(i) * 1.7)
                    let h = size.height * 0.6 * CGFloat(flick) * (i == 4 ? 1.15 : (i % 2 == 0 ? 0.9 : 0.75))
                    let fw = w * 0.085
                    let sway = CGFloat(sin(t * 6 + Double(i))) * fw * 0.5
                    for (scale, color) in [(1.0, Theme.accentDark), (0.7, Theme.accent), (0.4, Theme.goldLight)] {
                        let sh = h * CGFloat(scale), sw = fw * CGFloat(scale)
                        var p = Path()
                        p.move(to: CGPoint(x: fx - sw, y: base))
                        p.addQuadCurve(to: CGPoint(x: fx + sway, y: base - sh), control: CGPoint(x: fx - sw * 1.2, y: base - sh * 0.6))
                        p.addQuadCurve(to: CGPoint(x: fx + sw, y: base), control: CGPoint(x: fx + sw * 1.2, y: base - sh * 0.5))
                        p.closeSubpath()
                        ctx.fill(p, with: .color(color.opacity(0.92)))
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        .accessibilityHidden(true)
    }
}

/// Expanding ring (star landing, node unlock, combo up). Plays once when `trigger` changes.
struct RingFlash: View {
    var trigger: Int
    var color: Color = Theme.goldLight
    @State private var k: CGFloat = 1

    var body: some View {
        Circle()
            .strokeBorder(color, lineWidth: 4 * (1 - k) + 0.5)
            .scaleEffect(0.4 + 1.2 * k)
            .opacity(Double(1 - k))
            .allowsHitTesting(false)
            .onChange(of: trigger) { _ in
                k = 0
                withAnimation(.easeOut(duration: 0.5)) { k = 1 }
            }
    }
}

// MARK: - Stamp

/// "Restoration complete" stamp: double red border, slightly rotated, worn ink.
struct RestoredStamp: View {
    var text: String

    var body: some View {
        Text(text.uppercased())
            .font(Theme.display(22))
            .tracking(1.5)
            .multilineTextAlignment(.center)
            .foregroundColor(Theme.redDark)
            .lineLimit(2)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.redDark, lineWidth: 4))
            .padding(4)
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Theme.redDark.opacity(0.8), lineWidth: 1.5))
            .background(RoundedRectangle(cornerRadius: 11).fill(Theme.cream.opacity(0.35)))
            .opacity(0.92)
            .accessibilityLabel(Text(text))
    }
}

// MARK: - Bursts and flights

extension Juice {
    static let confettiColors: [Color] = [Theme.goldLight, Theme.accent, Theme.cream, Theme.coin, Theme.red,
                                          Theme.green, Theme.blue, Theme.purple]

    /// Five-pointed star centred on `c` with outer radius `r`.
    static func starPath(center c: CGPoint, radius r: CGFloat) -> Path {
        var p = Path()
        for k in 0..<10 {
            let rr = k % 2 == 0 ? r : r * 0.45
            let a = -Double.pi / 2 + Double(k) * .pi / 5
            let pt = CGPoint(x: c.x + rr * CGFloat(cos(a)), y: c.y + rr * CGFloat(sin(a)))
            if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

/// Sparks (or confetti) bursting from the centre of this view each time `trigger` changes.
/// Has its own small pool (80); particles may fly outside the view.
struct SparkBurst: View {
    var trigger: Int
    var count: Int = 10
    var color: Color = Theme.goldLight
    var speed: CGFloat = 140
    var confetti = false
    @StateObject private var field = ParticleField(capacity: 80)

    var body: some View {
        GeometryReader { geo in
            ParticleLayer(field: field)
                .onChange(of: trigger) { _ in
                    let c = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                    if confetti {
                        field.confetti(at: c, count: count, colors: Juice.confettiColors, speed: speed, up: false, life: 1.3)
                    } else {
                        field.sparks(at: c, count: count, color: color, speed: speed)
                    }
                }
        }
        .allowsHitTesting(false)
    }
}

/// Painted PNGs drawn inside a `Canvas` / `GraphicsContext` (resolved once; review round 13: no code-drawn coins).
enum CanvasArt {
    static let coin: Image? = UIKitArt.image("it_coin").map { Image(uiImage: $0) }

    /// Draws the painted coin centred in `rect` (its PNG margin compensated like `CoinIcon`).
    static func drawCoin(_ ctx: GraphicsContext, in rect: CGRect) {
        guard let coin else { return }
        let k = FlightSprite.coin.artScale
        ctx.draw(coin, in: rect.insetBy(dx: -rect.width * (k - 1) / 2, dy: -rect.height * (k - 1) / 2))
    }
}

/// Which painted PNG a flight carries (the same pictures as the HUD counters: `CoinIcon` / `GemIcon` / `KitStar`).
enum FlightSprite: Equatable {
    case coin, gem, star

    var art: String {
        switch self {
        case .coin: return "it_coin"
        case .gem: return "it_gem"
        case .star: return "ui_star_gold"
        }
    }
    /// The PNGs have a little transparent margin; draw them this much larger than `size` (as CoinIcon / GemIcon).
    var artScale: CGFloat { self == .gem ? 1.2 : 1.15 }
}

/// Coins / gems / stars flying as a flock along arcs from `from` to `to` in this view's space: one every 60 ms,
/// 550 ms each (win screen coins, duplicate card stars, rewards into the HUD). Every sprite is the real PNG
/// (Igor's rule: no art drawn in code). Remove the view when the flight is over.
struct FlyingSprites: View {
    let count: Int
    let from: CGPoint
    let to: CGPoint
    let start: Date
    var sprite: FlightSprite = .coin
    var size: CGFloat = 24

    init(count: Int, from: CGPoint, to: CGPoint, start: Date, stars: Bool = false, sprite: FlightSprite? = nil,
         size: CGFloat = 24) {
        self.count = count
        self.from = from
        self.to = to
        self.start = start
        self.sprite = sprite ?? (stars ? .star : .coin)
        self.size = size
    }

    static let stagger = 0.06
    static let travel = 0.55
    static func duration(count: Int) -> Double { Double(max(0, count - 1)) * stagger + travel }
    /// Seconds after `start` when sprite `j` lands.
    static func landing(_ j: Int) -> Double { Double(j) * stagger + travel }

    /// Set once the last sprite has landed (or the view left the screen): the timeline pauses (review 9: it ran at
    /// 60 fps for as long as the view stayed in the hierarchy).
    @State private var finished = false

    var body: some View {
        let ui = UIKitArt.image(sprite.art)
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: finished)) { tl in
            Canvas { ctx, _ in
                guard let ui else { return }
                let img = ctx.resolve(Image(uiImage: ui))
                let t = tl.date.timeIntervalSince(start)
                for j in 0..<count {
                    let u = (t - Double(j) * FlyingSprites.stagger) / FlyingSprites.travel
                    guard u >= 0, u < 1 else { continue }
                    let e = CGFloat(Juice.easeInOut(u))
                    // A flock, not a queue: every sprite takes its own arc (alternating sides, varied bulge).
                    let side: CGFloat = j % 2 == 0 ? -1 : 1
                    let ctrl = CGPoint(x: (from.x + to.x) / 2 + side * CGFloat(30 + (j * 17) % 50),
                                       y: min(from.y, to.y) - 70 - CGFloat((j * 23) % 40))
                    let x = (1 - e) * (1 - e) * from.x + 2 * (1 - e) * e * ctrl.x + e * e * to.x
                    let y = (1 - e) * (1 - e) * from.y + 2 * (1 - e) * e * ctrl.y + e * e * to.y
                    // Pops in (0.6 -> 1.1 in the first 15 %), then shrinks toward the counter's icon size.
                    let pop: CGFloat = u < 0.15 ? 0.6 + 0.5 * CGFloat(u / 0.15) : 1.1 - 0.45 * e
                    let s = size * pop * sprite.artScale
                    var c = ctx
                    c.opacity = u < 0.08 ? u / 0.08 : 1
                    c.translateBy(x: x, y: y)
                    c.rotate(by: .degrees(Double(side) * 12 * Double(1 - e)))
                    c.draw(img, in: CGRect(x: -s / 2, y: -s / 2, width: s, height: s))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: start) {
            finished = false
            let left = start.addingTimeInterval(FlyingSprites.duration(count: count) + 0.05).timeIntervalSinceNow
            if left > 0 { try? await Task.sleep(nanoseconds: UInt64(left * 1_000_000_000)) }
            if !Task.isCancelled { finished = true }
        }
        .onDisappear { finished = true }
    }
}

// MARK: - Safe cyclic indexing

extension Array {
    /// `self[i mod count]` that never traps: negative `i` wraps around (Swift's `%` keeps the sign, so
    /// `colors[-1 % n]` was an out-of-range crash). Only for non-empty constant tables (palettes).
    subscript(wrapping i: Int) -> Element {
        let n = count
        return self[((i % n) + n) % n]
    }
}
