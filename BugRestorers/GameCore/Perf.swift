//
//  Perf.swift
//  Heat governor (Igor, Dec 11: "the phone gets very hot"). When iOS reports the device as hot
//  (thermal state serious / critical) or Low Power Mode is on, every purely decorative loop
//  (museum visitors, glints, flames, foil, idle bug life, pulses) pauses; gameplay animations keep running.
//

import Foundation
import SwiftUI

@MainActor
final class Perf: ObservableObject {
    static let shared = Perf()
    @Published private(set) var hot = false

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
        let now = p.thermalState == .serious || p.thermalState == .critical || p.isLowPowerModeEnabled
        if now != hot {
            hot = now
            Analytics.log(.perfThrottle(on: now, thermal: p.thermalState.rawValue))
        }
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
