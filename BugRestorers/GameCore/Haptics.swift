//
//  Haptics.swift
//  GameCore
//
//  Thin wrapper over UIKit feedback generators plus CoreHaptics patterns for the big moments
//  (docs/08-game-feel.md section 9). Devices without CoreHaptics fall back to UIImpactFeedback
//  sequences. Respects Settings > Vibration.
//

import UIKit
import CoreHaptics

@MainActor
final class Haptics {
    static let shared = Haptics()

    /// Named multi-hit patterns.
    enum Pattern {
        case glutton      // 3 rising taps (10+ cells)
        case feast        // 250 ms rumble + 4 taps (15+ cells)
        case win          // 3 rising taps + swell (fragment cleaned)
        case stamp        // hard hit + short rumble ("Restoration complete")
        case packCharge   // rumble rising over 900 ms, then a hit
        case starLand     // one crisp heavy tap
    }

    private let lightGen = UIImpactFeedbackGenerator(style: .light)
    private let mediumGen = UIImpactFeedbackGenerator(style: .medium)
    private let heavyGen = UIImpactFeedbackGenerator(style: .heavy)
    private let softGen = UIImpactFeedbackGenerator(style: .soft)
    private let rigidGen = UIImpactFeedbackGenerator(style: .rigid)
    private let notifyGen = UINotificationFeedbackGenerator()
    private let selectionGen = UISelectionFeedbackGenerator()

    private var engine: CHHapticEngine?
    private var engineRunning = false
    private lazy var supportsCore: Bool = CHHapticEngine.capabilitiesForHardware().supportsHaptics

    /// Reads Settings > Vibration.
    var enabled: Bool { SaveStore.shared.state.settings.vibrationOn }

    /// Warms up the Taptic Engine (call when a level appears).
    func prepare() {
        guard enabled else { return }
        lightGen.prepare()
        mediumGen.prepare()
        notifyGen.prepare()
        startEngineIfNeeded()
    }

    /// Button tap.
    func tap() {
        guard enabled else { return }
        softGen.impactOccurred()
    }

    /// One eaten cell; `step` = index of the cell in the move (gets slightly stronger).
    func crunch(step: Int) {
        guard enabled else { return }
        let intensity = CGFloat(min(1.0, 0.35 + Double(step) * 0.06))
        lightGen.impactOccurred(intensity: intensity)
    }

    func light() { if enabled { lightGen.impactOccurred() } }
    func soft() { if enabled { softGen.impactOccurred() } }
    func medium() { if enabled { mediumGen.impactOccurred() } }
    /// "Glutton!" (10+ cells) and other big moments.
    func heavy() { if enabled { heavyGen.impactOccurred() } }
    func rigid() { if enabled { rigidGen.impactOccurred() } }
    func success() { if enabled { notifyGen.notificationOccurred(.success) } }
    func warning() { if enabled { notifyGen.notificationOccurred(.warning) } }
    func error() { if enabled { notifyGen.notificationOccurred(.error) } }
    func selection() { if enabled { selectionGen.selectionChanged() } }

    /// Plays a named pattern: CoreHaptics where available, otherwise a short UIKit sequence.
    func play(_ pattern: Pattern) {
        guard enabled else { return }
        if supportsCore, playCore(pattern) { return }
        fallback(pattern)
    }

    // MARK: CoreHaptics

    private func startEngineIfNeeded() {
        guard supportsCore else { return }
        if engine == nil {
            do {
                let e = try CHHapticEngine()
                e.isAutoShutdownEnabled = true
                e.playsHapticsOnly = true
                e.resetHandler = { [weak self] in
                    Task { @MainActor in
                        self?.engineRunning = false
                        self?.startEngineIfNeeded()
                    }
                }
                e.stoppedHandler = { [weak self] _ in
                    Task { @MainActor in self?.engineRunning = false }
                }
                engine = e
            } catch {
                supportsCore = false
                return
            }
        }
        guard !engineRunning, let engine else { return }
        do {
            try engine.start()
            engineRunning = true
        } catch {
            engineRunning = false
        }
    }

    private func tapEvent(_ time: TimeInterval, intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient,
                      parameters: [CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                                   CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)],
                      relativeTime: time)
    }

    private func rumbleEvent(_ time: TimeInterval, duration: TimeInterval, intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticContinuous,
                      parameters: [CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                                   CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)],
                      relativeTime: time, duration: duration)
    }

    private func events(for pattern: Pattern) -> ([CHHapticEvent], [CHHapticParameterCurve]) {
        switch pattern {
        case .glutton:
            return ([tapEvent(0, intensity: 0.6, sharpness: 0.5), tapEvent(0.06, intensity: 0.8, sharpness: 0.5),
                     tapEvent(0.12, intensity: 1.0, sharpness: 0.55)], [])
        case .feast:
            return ([rumbleEvent(0, duration: 0.25, intensity: 0.7, sharpness: 0.3),
                     tapEvent(0.05, intensity: 0.8, sharpness: 0.6), tapEvent(0.12, intensity: 0.9, sharpness: 0.6),
                     tapEvent(0.19, intensity: 1.0, sharpness: 0.7), tapEvent(0.3, intensity: 1.0, sharpness: 0.8)], [])
        case .win:
            return ([tapEvent(0, intensity: 0.5, sharpness: 0.4), tapEvent(0.09, intensity: 0.75, sharpness: 0.5),
                     tapEvent(0.18, intensity: 1.0, sharpness: 0.6),
                     rumbleEvent(0.2, duration: 0.35, intensity: 0.5, sharpness: 0.2)], [])
        case .stamp:
            return ([tapEvent(0, intensity: 1.0, sharpness: 0.9), rumbleEvent(0.01, duration: 0.12, intensity: 0.8, sharpness: 0.1)], [])
        case .packCharge:
            let curve = CHHapticParameterCurve(parameterID: .hapticIntensityControl,
                                               controlPoints: [CHHapticParameterCurve.ControlPoint(relativeTime: 0, value: 0.15),
                                                               CHHapticParameterCurve.ControlPoint(relativeTime: 0.9, value: 1.0)],
                                               relativeTime: 0)
            return ([rumbleEvent(0, duration: 0.9, intensity: 0.8, sharpness: 0.3), tapEvent(0.92, intensity: 1.0, sharpness: 0.9)], [curve])
        case .starLand:
            return ([tapEvent(0, intensity: 1.0, sharpness: 0.7)], [])
        }
    }

    /// False when CoreHaptics could not play (falls back to UIKit).
    private func playCore(_ pattern: Pattern) -> Bool {
        startEngineIfNeeded()
        guard let engine, engineRunning else { return false }
        let (evs, curves) = events(for: pattern)
        do {
            let p = try CHHapticPattern(events: evs, parameterCurves: curves)
            let player = try engine.makePlayer(with: p)
            try player.start(atTime: CHHapticTimeImmediate)
            return true
        } catch {
            return false
        }
    }

    // MARK: UIKit fallback

    private func after(_ seconds: Double, _ body: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            body()
        }
    }

    private func fallback(_ pattern: Pattern) {
        switch pattern {
        case .glutton:
            mediumGen.impactOccurred(intensity: 0.6)
            after(0.06) { self.heavyGen.impactOccurred(intensity: 0.8) }
            after(0.12) { self.heavyGen.impactOccurred(intensity: 1.0) }
        case .feast:
            heavyGen.impactOccurred(intensity: 0.8)
            after(0.08) { self.heavyGen.impactOccurred(intensity: 0.9) }
            after(0.16) { self.rigidGen.impactOccurred(intensity: 1.0) }
            after(0.3) { self.notifyGen.notificationOccurred(.success) }
        case .win:
            notifyGen.notificationOccurred(.success)
            after(0.2) { self.heavyGen.impactOccurred(intensity: 0.7) }
        case .stamp:
            heavyGen.impactOccurred(intensity: 1.0)
            after(0.05) { self.rigidGen.impactOccurred(intensity: 0.8) }
        case .packCharge:
            softGen.impactOccurred(intensity: 0.4)
            after(0.3) { self.mediumGen.impactOccurred(intensity: 0.6) }
            after(0.6) { self.heavyGen.impactOccurred(intensity: 0.8) }
            after(0.9) { self.heavyGen.impactOccurred(intensity: 1.0) }
        case .starLand:
            heavyGen.impactOccurred()
        }
    }
}
