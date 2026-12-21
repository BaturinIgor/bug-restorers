//
//  Persistence.swift
//  GameCore
//
//  SaveStore owns the one PlayerState. Every change goes through `update(_:)`,
//  which writes JSON atomically to Application Support right away and mirrors
//  the save to iCloud Key-Value Store (throttled). iCloud KVS needs the
//  "iCloud > Key-value storage" capability; without it the calls are no-ops.
//

import Foundation
import Combine

@MainActor
final class SaveStore: ObservableObject {
    static let shared = SaveStore()

    /// Current player state. Read freely; change only through `update(_:)`.
    @Published private(set) var state: PlayerState

    private let fileURL: URL?
    private let cloudSync: Bool
    private static let cloudKeyName = "player_state_v1"
    private var cloudKey: String { SaveStore.cloudKeyName }
    private var lastCloudPush: Date = .distantPast
    private var cloudPushScheduled = false
    private var observers: [NSObjectProtocol] = []
    /// Fields that did not decode when the save was read; sent as `save_field_fallback` by `reportDecodeFallbacks()`.
    private(set) var pendingDecodeReports: [SaveDecodeReport] = []

    /// Default save location: Application Support/GameCore/save.json
    nonisolated static var defaultURL: URL? {
        let fm = FileManager.default
        guard let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent("GameCore", isDirectory: true)
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir.appendingPathComponent("save.json")
    }

    /// - Parameters:
    ///   - fileURL: where to store the JSON; `nil` keeps the state in memory only (tests).
    ///   - cloudSync: mirror to iCloud KVS.
    init(fileURL: URL? = SaveStore.defaultURL, cloudSync: Bool = true) {
        self.fileURL = fileURL
        self.cloudSync = cloudSync
        var loaded: PlayerState = PlayerState()
        var reports: [SaveDecodeReport] = []
        if let url = fileURL, let data = try? Data(contentsOf: url) {
            let (s, fallbacks, schema) = SaveStore.decodeReporting(data)
            if let s {
                loaded = s
                if !fallbacks.isEmpty {
                    // A field was reset to its default: keep the original file for support (the next save overwrites it).
                    SaveStore.keepCopy(of: url, suffix: "fallback.json")
                }
            } else {
                // Keep the unreadable file for support instead of silently overwriting it.
                SaveStore.keepCopy(of: url, suffix: "corrupt.json")
            }
            if !fallbacks.isEmpty {
                reports.append(SaveDecodeReport(source: "local", schema: schema, fallbacks: fallbacks))
            }
        }
        if cloudSync, let cloudData = NSUbiquitousKeyValueStore.default.data(forKey: SaveStore.cloudKeyName) {
            let (cloudState, fallbacks, schema) = SaveStore.decodeReporting(cloudData)
            if !fallbacks.isEmpty {
                reports.append(SaveDecodeReport(source: "cloud", schema: schema, fallbacks: fallbacks))
            }
            if let cloudState, SaveStore.shouldAdoptCloud(cloudState, over: loaded) {
                loaded = cloudState
            }
        }
        self.state = loaded
        self.pendingDecodeReports = reports
        if cloudSync { observeCloud() }
    }

    /// Mutates the state and saves immediately.
    func update(_ change: (inout PlayerState) -> Void) {
        var s = state
        change(&s)
        s.savedAt = Date()
        state = s
        save()
    }

    /// Writes the current state to disk (atomic) and schedules an iCloud push.
    func save() {
        guard let url = fileURL else { return }
        guard let data = SaveStore.encode(state) else { return }
        do {
            try data.write(to: url, options: [.atomic])
        } catch {
            print("[SaveStore] write failed: \(error)")
        }
        scheduleCloudPush()
    }

    /// Pushes the save to iCloud now (call when the app goes to background).
    func flushToCloud() {
        guard cloudSync, let data = SaveStore.encode(state) else { return }
        // KVS limit is 1 MB per key; our save is far below that.
        guard data.count < 900_000 else { return }
        NSUbiquitousKeyValueStore.default.set(data, forKey: cloudKey)
        NSUbiquitousKeyValueStore.default.synchronize()
        lastCloudPush = Date()
    }

    /// "Delete data" in Settings: wipes local and cloud saves and starts fresh.
    func resetAll() {
        if let url = fileURL { try? FileManager.default.removeItem(at: url) }
        if cloudSync {
            NSUbiquitousKeyValueStore.default.removeObject(forKey: cloudKey)
            NSUbiquitousKeyValueStore.default.synchronize()
        }
        state = PlayerState()
        save()
    }

    /// Replaces the whole state (tests, debug menu).
    func replace(with newState: PlayerState) {
        state = newState
        save()
    }

    // MARK: - Private

    private func scheduleCloudPush() {
        guard cloudSync, !cloudPushScheduled else { return }
        let elapsed = Date().timeIntervalSince(lastCloudPush)
        if elapsed > 30 {
            flushToCloud()
            return
        }
        cloudPushScheduled = true
        let delay = max(1, 30 - elapsed)
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard let self else { return }
            self.cloudPushScheduled = false
            self.flushToCloud()
        }
    }

    private func observeCloud() {
        let token = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: NSUbiquitousKeyValueStore.default,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.mergeFromCloud() }
        }
        observers.append(token)
        NSUbiquitousKeyValueStore.default.synchronize()
    }

    private func mergeFromCloud() {
        guard let data = NSUbiquitousKeyValueStore.default.data(forKey: cloudKey) else { return }
        let (decoded, fallbacks, schema) = SaveStore.decodeReporting(data)
        if !fallbacks.isEmpty {
            pendingDecodeReports.append(SaveDecodeReport(source: "cloud", schema: schema, fallbacks: fallbacks))
            reportDecodeFallbacks()
        }
        guard let cloudState = decoded else { return }
        // Only take the cloud save if it has strictly more progress (another device played further).
        if SaveStore.shouldAdoptCloud(cloudState, over: state) {
            state = cloudState
            save()
        }
    }

    /// The cloud save replaces the local one only with strictly more progress AND when it already
    /// contains every purchase granted on this device: a paid grant (gems, coins, passes) that was
    /// not pushed yet is never overwritten by another device's older economy.
    nonisolated static func shouldAdoptCloud(_ cloud: PlayerState, over local: PlayerState) -> Bool {
        guard cloud.progressScore > local.progressScore else { return false }
        let cloudTx = Set(cloud.purchases.processedTransactionIds)
        return local.purchases.processedTransactionIds.allSatisfy { cloudTx.contains($0) }
    }

    nonisolated static func encode(_ s: PlayerState) -> Data? {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .secondsSince1970
        return try? enc.encode(s)
    }

    nonisolated static func decode(_ data: Data) -> PlayerState? {
        decodeReporting(data).0
    }

    /// Decodes a save and also returns the fields that were present but did not decode (their defaults were used).
    /// A file that does not decode at all gives `nil` and one `_file` entry. `schema` is the version written in
    /// the save, before migration (0 = unreadable).
    nonisolated static func decodeReporting(_ data: Data) -> (state: PlayerState?, fallbacks: [SaveFieldFallback], schema: Int) {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .secondsSince1970
        var failure: Error?
        let (decoded, fallbacks) = SaveDecodeLog.collect { () -> PlayerState? in
            do {
                return try dec.decode(PlayerState.self, from: data)
            } catch {
                failure = error
                return nil
            }
        }
        guard var s = decoded else {
            let reason = failure.map { SaveDecodeLog.reason($0) } ?? "other"
            return (nil, [SaveFieldFallback(field: "_file", reason: reason == "other" ? "unreadable" : reason)], 0)
        }
        let schema = s.schemaVersion
        s.migrateToV2()
        return (s, fallbacks, schema)
    }

    /// Sends one `save_field_fallback` per field collected while the save was read, then forgets them.
    /// Called after analytics is configured (`AppBootstrap.launch`) and after a cloud merge.
    func reportDecodeFallbacks() {
        let reports = pendingDecodeReports
        pendingDecodeReports = []
        for params in SaveStore.fallbackEvents(reports) {
            Analytics.log(name: "save_field_fallback", params: params)
        }
    }

    /// Parameters of the `save_field_fallback` events for the given decode reports: one event per field,
    /// at most `SaveDecodeReport.maxEventsPerDecode` per save (`fields_total` keeps the real count).
    nonisolated static func fallbackEvents(_ reports: [SaveDecodeReport]) -> [[String: Any]] {
        var out: [[String: Any]] = []
        for report in reports {
            for item in report.fallbacks.prefix(SaveDecodeReport.maxEventsPerDecode) {
                out.append([
                    "field": String(item.field.prefix(100)),
                    "reason": item.reason,
                    "source": report.source,
                    "save_schema": report.schema,
                    "fields_total": report.fallbacks.count
                ])
            }
        }
        return out
    }

    private nonisolated static func keepCopy(of url: URL, suffix: String) {
        let backup = url.deletingPathExtension().appendingPathExtension(suffix)
        try? FileManager.default.removeItem(at: backup)
        try? FileManager.default.copyItem(at: url, to: backup)
    }
}

/// What went wrong while one save (local file or iCloud copy) was decoded.
struct SaveDecodeReport: Equatable {
    /// "local" or "cloud".
    let source: String
    /// `schemaVersion` written in that save, before migration (0 = the file did not decode at all).
    let schema: Int
    let fallbacks: [SaveFieldFallback]

    /// Analytics events sent per decoded save at most.
    static let maxEventsPerDecode = 10
}
