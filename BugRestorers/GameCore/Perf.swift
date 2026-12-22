//
//  Perf.swift
//  Heat governor (Igor, Dec 11: "the phone gets very hot"). When iOS reports the device as hot
//  (thermal state serious / critical) or Low Power Mode is on, every purely decorative loop
//  (museum visitors, glints, flames, foil, idle bug life, pulses) pauses; gameplay animations keep running.
//  Dec 11 heat audit: an earlier "eco" tier at thermal state .fair halves the frame rate of decorative
//  TimelineViews (`decorFPSScale` 0.5), and `decorLoop` stops repeatForever loops while paused / hidden.
//

import Foundation
import SwiftUI

@MainActor
final class Perf: ObservableObject {
    static let shared = Perf()
    @Published private(set) var hot = false
    /// Warm (thermal .fair) but not hot yet: decorative timelines run at half rate.
    @Published private(set) var eco = false
    /// Round 14: Settings > "Fewer effects" (`PlayerSettings.lessEffects`, synced by RootView). Pauses every
    /// decorative loop exactly like a hot device and turns the LiveJuice flights / hops off.
    @Published var lessEffects = false

    /// What the app injects as `decorPaused`: hot device / Low Power Mode, or the player asked for fewer effects.
    var decorOff: Bool { Perf.decorOff(hot: hot, lessEffects: lessEffects) }

    nonisolated static func decorOff(hot: Bool, lessEffects: Bool) -> Bool { hot || lessEffects }

    /// Multiplier for decorative TimelineView frame rates (1 normal, 0.5 eco).
    var fpsScale: Double { eco ? 0.5 : 1 }

    /// Perf probe `-nodecor`: every decorative loop pauses as on a hot device, whatever iOS reports.
    private var forcedHot = false
    func forceHot(_ on: Bool) {
        forcedHot = on
        update()
    }

    private init() {
        update()
        let nc = NotificationCenter.default
        nc.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in Perf.shared.update() }
        }
        nc.addObserver(forName: Notification.Name.NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { _ in
            Task { @MainActor in Perf.shared.update() }
        }
    }

    private func update() {
        let p = ProcessInfo.processInfo
        let now = forcedHot || p.thermalState == .serious || p.thermalState == .critical || p.isLowPowerModeEnabled
        if now != hot {
            hot = now
            Analytics.log(.perfThrottle(on: now, thermal: p.thermalState.rawValue))
        }
        let warm = !now && p.thermalState == .fair
        if warm != eco { eco = warm }
    }
}

private struct DecorPausedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True while the device is hot / in Low Power Mode: decorative TimelineViews pause.
    var decorPaused: Bool {
        get { self[DecorPausedKey.self] }
        set { self[DecorPausedKey.self] = newValue }
    }
}

private struct DecorFPSScaleKey: EnvironmentKey {
    static let defaultValue: Double = 1
}

extension EnvironmentValues {
    /// 1 normally, 0.5 in the eco tier (thermal .fair): decorative TimelineViews use
    /// `minimumInterval: 1.0 / (fps * decorFPSScale)`.
    var decorFPSScale: Double {
        get { self[DecorFPSScaleKey.self] }
        set { self[DecorFPSScaleKey.self] = newValue }
    }
}

/// Starts a decorative `repeatForever` loop only while the view is on screen, the app is active, the device
/// is not hot (`decorPaused`) and Reduce Motion is off; stops it (state reset without animation) otherwise.
/// SwiftUI interpolates repeatForever animations on the main thread every display frame, so a loop left
/// running behind a popup / another screen kept the phone busy forever.
struct DecorLoop: ViewModifier {
    var enabled: Bool = true
    let start: () -> Void
    let stop: () -> Void
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    @State private var running = false

    private var shouldRun: Bool {
        enabled && visible && !decorPaused && !reduceMotion && scenePhase == .active && !SnapshotMode.isActive
    }

    func body(content: Content) -> some View {
        content
            .onAppear { visible = true; sync() }
            .onDisappear { visible = false; sync() }
            .onChange(of: shouldRun) { _ in sync() }
    }

    private func sync() {
        let want = shouldRun
        guard want != running else { return }
        running = want
        if want {
            start()
        } else {
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { stop() }
        }
    }
}

extension View {
    /// See `DecorLoop`. `start` sets the state inside `withAnimation(... .repeatForever ...)`, `stop` resets it.
    func decorLoop(enabled: Bool = true, start: @escaping () -> Void, stop: @escaping () -> Void) -> some View {
        modifier(DecorLoop(enabled: enabled, start: start, stop: stop))
    }
}
