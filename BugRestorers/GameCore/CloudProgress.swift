//
//  CloudProgress.swift
//  Per-player progress snapshot in Firestore `players/{uid}` (anonymous Firebase Auth).
//  Purpose: data foundation for future server features (alliances, alliance leaderboards,
//  real-player races) once DAU > 1000. The game never READS it back yet; local save stays the truth.
//
//  Written once per session (after launch) and after every 5 level wins. One small doc (< 60 fields),
//  so it stays inside the Firestore free tier for a long time (1 write ~ per 5 levels per player).
//  Rules (published Dec 2026): owner-only read/create/update, no delete, everything else denied.
//  Without GoogleService-Info.plist (CI without secrets, previews) it does nothing.
//

import Foundation
import Combine
import GameKit
#if canImport(FirebaseCore)
import FirebaseCore
#endif
#if canImport(FirebaseAuth)
import FirebaseAuth
#endif
#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif

@MainActor
final class CloudProgress {
    static let shared = CloudProgress()

    /// Firebase anonymous uid (nil until signed in).
    private(set) var uid: String?
    private var cancellables = Set<AnyCancellable>()
    private var winsSinceWrite = 0
    private var writing = false
    private let defaults = UserDefaults.standard
    static let writeEveryWins = 5

    private init() {
        CoreBus.signals
            .sink { [weak self] signal in
                guard let self, case .levelWon(_, let stars, _) = signal else { return }
                self.countWeekly(stars: stars)
                self.winsSinceWrite += 1
                if self.winsSinceWrite >= Self.writeEveryWins { self.push(reason: "wins") }
            }
            .store(in: &cancellables)
    }

    /// Call once at the end of the splash.
    func start() {
        push(reason: "session")
    }

    // MARK: Weekly activity (local counters, reset each ISO week)

    private var weekKey: String { DayKey.weekKey(for: Date()) }

    private func countWeekly(stars: Int) {
        let wk = weekKey
        if defaults.string(forKey: "cloud.week") != wk {
            defaults.set(wk, forKey: "cloud.week")
            defaults.set(0, forKey: "cloud.weekWins")
            defaults.set(0, forKey: "cloud.weekStars")
        }
        defaults.set(defaults.integer(forKey: "cloud.weekWins") + 1, forKey: "cloud.weekWins")
        defaults.set(defaults.integer(forKey: "cloud.weekStars") + max(0, stars), forKey: "cloud.weekStars")
    }

    // MARK: Snapshot

    /// Flat dictionary of plain values (keeps the rules' field-count limit and makes BigQuery export easy).
    func snapshot(now: Date = Date()) -> [String: Any] {
        let s = SaveStore.shared.state
        let wk = weekKey
        let sameWeek = defaults.string(forKey: "cloud.week") == wk
        let roomsDone = s.museum.rooms.values.filter { $0.completed }.count
        let gcId = GKLocalPlayer.local.isAuthenticated ? GKLocalPlayer.local.teamPlayerID : ""
        let gcName = GKLocalPlayer.local.isAuthenticated ? GKLocalPlayer.local.displayName : ""
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return [
            "v": 1,
            "localId": s.playerId,
            "gcId": gcId,
            "name": gcName.isEmpty ? s.settings.playerName : gcName,
            "maxLevel": s.maxLevel,
            "levelsWon": s.levelsCompletedTotal,
            "starsTotal": s.levelStars.values.reduce(0, +),
            "threeStars": s.levelStars.values.filter { $0 >= 3 }.count,
            "museumStars": s.museum.stars,
            "museumEarned": s.museum.earnedTotal,
            "roomsDone": roomsDone,
            "hallsDone": s.completedHalls.count,
            "paintingsDone": s.completedPaintings.count,
            "albumSeason": s.album.seasonId,
            "cards": s.album.cards.count,
            "setsDone": s.album.completedSets.count,
            "skins": s.ownedSkins.count,
            "coins": s.coins,
            "gems": s.gems,
            "purchaseCount": s.purchases.purchaseCount,
            "spentUSD": (s.purchases.totalSpent * 100).rounded() / 100,
            "vip": (s.vip.expiresAt ?? .distantPast) > now,
            "loginStreak": s.daily.loginStreak,
            "sessions": s.sessionCount,
            "firstInstall": s.firstInstallDate,
            "weekKey": wk,
            "weekWins": sameWeek ? defaults.integer(forKey: "cloud.weekWins") : 0,
            "weekStars": sameWeek ? defaults.integer(forKey: "cloud.weekStars") : 0,
            "lang": Locale.current.language.languageCode?.identifier ?? "?",
            "region": Locale.current.region?.identifier ?? "?",
            "appVersion": "\(version) (\(build))",
            "platform": "ios",
            "lastExit": ExitWatch.shared.lastExitSummary ?? "",
        ]
    }

    // MARK: Write

    func push(reason: String) {
        #if canImport(FirebaseCore) && canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        guard FirebaseApp.app() != nil, !writing else { return }
        writing = true
        Task { @MainActor in
            defer { writing = false }
            do {
                let uid = try await signIn()
                var data = snapshot()
                data["lastActive"] = FieldValue.serverTimestamp()
                data["lastReason"] = reason
                try await Firestore.firestore().collection("players").document(uid).setData(data, merge: true)
                winsSinceWrite = 0
            } catch {
                // Offline or rules mismatch: Firestore queues offline writes itself; just try again later.
                print("[CloudProgress] write failed: \(error.localizedDescription)")
            }
        }
        #endif
    }

    #if canImport(FirebaseAuth)
    private func signIn() async throws -> String {
        if let u = Auth.auth().currentUser { uid = u.uid; return u.uid }
        let result = try await Auth.auth().signInAnonymously()
        uid = result.user.uid
        return result.user.uid
    }
    #endif
}
