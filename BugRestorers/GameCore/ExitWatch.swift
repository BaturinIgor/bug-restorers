//  ExitWatch.swift
//  Finds out why the app died when no crash report exists (iOS memory kill / watchdog leave none).
//  Keeps the last ~40 breadcrumbs (screens, analytics events, win-screen steps) plus the memory footprint
//  in UserDefaults. If the previous run ended while in the foreground (no clean background), the next
//  launch sends them as a Crashlytics non-fatal "UncleanExit" and as `lastExit` on the Firestore player doc.

import Foundation
import UIKit
#if canImport(FirebaseCrashlytics)
import FirebaseCrashlytics
#endif
#if canImport(FirebaseCore)
import FirebaseCore
#endif

final class ExitWatch {
    static let shared = ExitWatch()

    private let d = UserDefaults.standard
    private let lock = NSLock()
    private var crumbs: [String] = []
    private var peakMB = 0
    private var memWarnings = 0
    private var timer: Timer?
    private var started = false
    private let t0 = Date()

    /// Summary of the previous unclean exit (sent once), for CloudProgress.
    private(set) var lastExitSummary: String?

    private enum K {
        static let running = "exitwatch.running"
        static let crumbs = "exitwatch.crumbs"
        static let peak = "exitwatch.peakMB"
        static let last = "exitwatch.lastMB"
        static let warn = "exitwatch.memWarnings"
        static let build = "exitwatch.build"
        static let at = "exitwatch.at"
    }

    /// Current physical footprint in MB (what jetsam counts).
    static func footprintMB() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return -1 }
        return Int(info.phys_footprint / 1_048_576)
    }

    /// Call once at launch, after FirebaseApp.configure().
    func start() {
        guard !started else { return }
        started = true
        reportPreviousIfUnclean()
        d.set(true, forKey: K.running)
        d.set(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?", forKey: K.build)
        crumb("launch")
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.memWarnings += 1
            self.d.set(self.memWarnings, forKey: K.warn)
            self.crumb("MEMORY WARNING")
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            // `crumb` stores the footprint; `sample` also stamps the "alive at" time before the app is suspended.
            self?.crumb("background")
            self?.sample()
            self?.d.set(false, forKey: K.running)
        }
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            self?.d.set(true, forKey: K.running)
            self?.crumb("foreground")
        }
        NotificationCenter.default.addObserver(forName: UIApplication.willTerminateNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            self?.d.set(false, forKey: K.running)
        }
        // Memory sample so the last value before a kill is known. Round 14 (heat): every 5 s (was every second:
        // two UserDefaults writes = cfprefsd IPC each tick, all session long), with a tolerance so the system can
        // batch the wake-up. A memory warning, a breadcrumb and the move to the background store it at once.
        let t = Timer(timeInterval: ExitWatch.sampleInterval, repeats: true) { [weak self] _ in self?.sample() }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// Seconds between two periodic memory samples.
    static let sampleInterval: TimeInterval = 5

    private func sample() {
        let mb = Self.footprintMB()
        guard mb >= 0 else { return }
        d.set(mb, forKey: K.last)
        d.set(Date().timeIntervalSince1970, forKey: K.at)
        if mb > peakMB {
            peakMB = mb
            d.set(mb, forKey: K.peak)
        }
    }

    /// Adds a breadcrumb (thread-safe, cheap).
    func crumb(_ s: String) {
        let mb = Self.footprintMB()
        let line = String(format: "%.1fs %dMB %@", Date().timeIntervalSince(t0), mb, s)
        lock.lock()
        crumbs.append(line)
        if crumbs.count > 40 { crumbs.removeFirst(crumbs.count - 40) }
        let copy = crumbs
        lock.unlock()
        d.set(copy, forKey: K.crumbs)
        d.set(Date().timeIntervalSince1970, forKey: "exitwatch.crumbAt")
        if mb > peakMB { peakMB = mb; d.set(mb, forKey: K.peak) }
        d.set(mb, forKey: K.last)
    }

    private func reportPreviousIfUnclean() {
        guard d.bool(forKey: K.running) else { return }
        let crumbs = d.stringArray(forKey: K.crumbs) ?? []
        let peak = d.integer(forKey: K.peak)
        let last = d.integer(forKey: K.last)
        let warn = d.integer(forKey: K.warn)
        let build = d.string(forKey: K.build) ?? "?"
        let aliveAt = d.double(forKey: K.at)
        let lastCrumbAt = d.double(forKey: "exitwatch.crumbAt")
        let quiet = aliveAt > 0 && lastCrumbAt > 0 ? Int(aliveAt - lastCrumbAt) : -1
        let tail = crumbs.suffix(12).joined(separator: " | ")
        let summary = "build \(build) peak \(peak)MB last \(last)MB memwarn \(warn) alive \(quiet)s after last crumb :: \(tail)"
        lastExitSummary = String(summary.prefix(1400))
        #if canImport(FirebaseCrashlytics) && canImport(FirebaseCore)
        if FirebaseApp.app() != nil {
            let c = Crashlytics.crashlytics()
            for line in crumbs { c.log("prev: \(line)") }
            let err = NSError(domain: "UncleanExit", code: warn > 0 ? 2 : 1, userInfo: [
                NSLocalizedDescriptionKey: "App died in foreground without a crash report",
                "build": build, "peakMB": peak, "lastMB": last, "memWarnings": warn,
                "lastCrumbs": String(tail.prefix(900))
            ])
            c.record(error: err)
        }
        #endif
        // Fresh run.
        d.set(0, forKey: K.peak)
        d.set(0, forKey: K.warn)
        d.set([String](), forKey: K.crumbs)
    }
}
