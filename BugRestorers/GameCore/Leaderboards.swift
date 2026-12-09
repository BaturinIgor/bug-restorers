//
//  Leaderboards.swift
//  GameCore
//
//  Our own leaderboard screen on Game Center data (docs/09 §17): Apple's UI can't be restyled, so we load
//  entries with GKLeaderboard.loadEntries and draw them in the museum style (UI/LeaderboardView.swift).
//  Scopes: world top 50, friends, "around me" (+-5). Photos load lazily for visible rows (small, cached).
//  Weekly: the recurring `lb.weekly_stars` board; the top RC `top_pct` % of LAST week's occurrence get the
//  RC reward once (granted on the client when the screen or the app opens).
//

import Foundation
import GameKit
import UIKit

struct LBEntry: Identifiable, Equatable {
    var id: String { playerId }
    let playerId: String
    let rank: Int
    let name: String
    let score: Int
    let isMe: Bool
}

enum LBScope: String, CaseIterable, Identifiable {
    case world, friends, aroundMe
    var id: String { rawValue }
    var titleKey: String { "lb.scope.\(rawValue)" }
}

struct WeeklyLBReward: Codable, Equatable {
    var topPct: Double = 10
    var minPlayers: Int = 20
    var reward: RewardBundle = .gems(30)
    enum CodingKeys: String, CodingKey { case topPct = "top_pct", minPlayers = "min_players", reward }
}

@MainActor
final class Leaderboards: ObservableObject {
    static let shared = Leaderboards()

    @Published private(set) var entries: [LBEntry] = []
    @Published private(set) var me: LBEntry? = nil
    @Published private(set) var total: Int = 0
    @Published private(set) var loading = false
    @Published private(set) var error = false
    @Published private(set) var photos: [String: UIImage] = [:]
    /// Last week's reward just granted (the screen shows it once).
    @Published var grantedWeekly: RewardBundle? = nil

    private var boards: [String: GKLeaderboard] = [:]
    private var photoRequested: Set<String> = []

    var weeklyConfig: WeeklyLBReward {
        RemoteConfigService.shared.json(.lbWeeklyReward, as: WeeklyLBReward.self) ?? WeeklyLBReward()
    }

    private func board(_ b: Leaderboard) async throws -> GKLeaderboard? {
        if let cached = boards[b.gcId] { return cached }
        let list = try await GKLeaderboard.loadLeaderboards(IDs: [b.gcId])
        if let first = list.first { boards[b.gcId] = first }
        return list.first
    }

    func load(_ b: Leaderboard, scope: LBScope) async {
        guard GameCenterService.shared.isAuthenticated else { entries = []; me = nil; return }
        loading = true
        error = false
        defer { loading = false }
        do {
            guard let lb = try await board(b) else { entries = []; return }
            let playerScope: GKLeaderboard.PlayerScope = scope == .friends ? .friendsOnly : .global
            var range = NSRange(location: 1, length: 50)
            if scope == .aroundMe {
                let (local, _, _) = try await lb.loadEntries(for: .global, timeScope: .allTime, range: NSRange(location: 1, length: 1))
                let r = local?.rank ?? 1
                range = NSRange(location: max(1, r - 5), length: 11)
            }
            let (local, list, count) = try await lb.loadEntries(for: playerScope, timeScope: .allTime, range: range)
            let myId = GKLocalPlayer.local.gamePlayerID
            entries = list.map { LBEntry(playerId: $0.player.gamePlayerID, rank: $0.rank, name: $0.player.displayName,
                                         score: $0.score, isMe: $0.player.gamePlayerID == myId) }
            me = local.map { LBEntry(playerId: myId, rank: $0.rank, name: $0.player.displayName, score: $0.score, isMe: true) }
            total = count
            Analytics.send(name: "lb_view", params: ["board": b.rawValue, "scope": scope.rawValue, "rank": me?.rank ?? 0])
            for e in list.prefix(25) { loadPhoto(e.player) }
        } catch {
            self.error = true
            print("[Leaderboards] load error: \(error.localizedDescription)")
        }
    }

    private func loadPhoto(_ p: GKPlayer) {
        let id = p.gamePlayerID
        guard !photoRequested.contains(id) else { return }
        photoRequested.insert(id)
        p.loadPhoto(for: .small) { [weak self] img, _ in
            guard let img else { return }
            Task { @MainActor in self?.photos[id] = img }
        }
    }

    /// Grants last week's top-% reward once. Safe to call often (app launch, screen open).
    func checkWeeklyReward() async {
        guard GameCenterService.shared.isAuthenticated else { return }
        do {
            guard let lb = try await board(.weeklyStars), lb.type == .recurring,
                  let prev = try await lb.loadPreviousOccurrence(), let start = prev.startDate else { return }
            let key = DayKey.weekKey(for: start)
            let store = SaveStore.shared
            guard !store.state.fun.lbRewardedWeeks.contains(key) else { return }
            let (local, _, count) = try await prev.loadEntries(for: .global, timeScope: .allTime, range: NSRange(location: 1, length: 1))
            let cfg = weeklyConfig
            guard let local, count >= cfg.minPlayers,
                  Double(local.rank) <= max(1, Double(count) * cfg.topPct / 100) else { return }
            // re-check after the awaits: the launch check and the screen's check can overlap
            guard !store.state.fun.lbRewardedWeeks.contains(key) else { return }
            store.update { $0.fun.lbRewardedWeeks.append(key) }
            Economy.shared.grant(cfg.reward, source: .event)
            grantedWeekly = cfg.reward
            Analytics.send(name: "lb_weekly_reward", params: ["rank": local.rank, "total": count])
        } catch {
            print("[Leaderboards] weekly reward check: \(error.localizedDescription)")
        }
    }
}
