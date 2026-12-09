//
//  NotificationsService.swift
//  GameCore
//
//  Local notifications only (no server): lives full, daily reward, race
//  starting, event ending in 2 h, 24 h before the album season ends.
//  RC notifications_ask (docs/10 change 13): at most max_per_day (2) per day, only inside window [9, 21].
//  The pre-prompt placement is OnboardingDirector.shouldAskNotifications(placement:).
//

import Foundation
import UserNotifications
import Combine

@MainActor
final class NotificationsService: ObservableObject {
    static let shared = NotificationsService()

    @Published private(set) var authorized: Bool = false

    private let store: SaveStore
    private let idPrefix = "gamecore."
    /// RC notifications_ask.max_per_day (2).
    private var maxPerDay: Int { max(1, askConfig.int("max_per_day", 2)) }
    /// RC notifications_ask.window: local hours [start, end) when a notification may fire (09:00-21:00).
    private var window: (start: Int, end: Int) {
        let w = askConfig.ints("window")
        guard w.count == 2, (0...23).contains(w[0]), (1...24).contains(w[1]), w[0] < w[1] else { return (9, 21) }
        return (w[0], w[1])
    }
    private var askConfig: RCObject { RemoteConfigService.shared.object(.notificationsAsk) }

    init(store: SaveStore? = nil) {
        self.store = store ?? SaveStore.shared
    }

    /// Reads the current system authorization.
    func refreshStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authorized = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
    }

    /// Legacy check (v1 rule "after level 5" replaced by RC notifications_ask): true from fallback_level (20)
    /// if never asked. The beat placements use OnboardingDirector.shouldAskNotifications(placement:).
    var shouldAskPermission: Bool {
        store.state.maxLevel >= askConfig.int("fallback_level", 20) && !store.state.notificationsAsked
    }

    /// Shows the system prompt. Logs notification_permission. Returns granted.
    @discardableResult
    func requestPermission() async -> Bool {
        store.update { $0.notificationsAsked = true }
        let granted: Bool
        do {
            granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            granted = false
        }
        authorized = granted
        Analytics.log(.notificationPermission(granted: granted))
        store.update { $0.settings.notificationsOn = granted }
        Analytics.setUserProperty(.notifications, granted ? "on" : "off")
        if granted { await reschedule() }
        return granted
    }

    /// Recomputes all pending notifications. Call when going to background and after relevant changes.
    func reschedule() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let ours = pending.map { $0.identifier }.filter { $0.hasPrefix(idPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: ours)
        await refreshStatus()
        guard authorized, store.state.settings.notificationsOn else { return }

        let now = Date()
        var candidates = buildCandidates(now: now)
        candidates.sort { $0.priority == $1.priority ? $0.date < $1.date : $0.priority < $1.priority }
        var perDay: [String: Int] = [:]
        var accepted: [Candidate] = []
        candidates = candidates.map { (c: Candidate) -> Candidate in
            var moved = c
            moved.date = daytime(c.date)
            return moved
        }
        for c in candidates where c.date > now.addingTimeInterval(60) {
            let day = DayKey.key(for: c.date)
            if perDay[day, default: 0] >= maxPerDay { continue }
            perDay[day, default: 0] += 1
            accepted.append(c)
        }
        for c in accepted {
            let content = UNMutableNotificationContent()
            content.title = c.title
            content.body = c.body
            content.sound = .default
            let interval = max(61, c.date.timeIntervalSince(now))
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
            let request = UNNotificationRequest(identifier: idPrefix + c.id, content: content, trigger: trigger)
            try? await center.add(request)
        }
    }

    /// Removes all scheduled notifications (Settings toggle off).
    func cancelAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }

    // MARK: Private

    private struct Candidate {
        var id: String
        var date: Date
        var title: String
        var body: String
        /// Lower = more important.
        var priority: Int
    }

    private func buildCandidates(now: Date) -> [Candidate] {
        var out: [Candidate] = []
        let economy = Economy.shared

        if let full = economy.livesFullDate, economy.lives < economy.maxLives {
            out.append(Candidate(id: "lives_full", date: daytime(full),
                                 title: CoreLocale.text("push.lives.title", fallback: "Lives are full"),
                                 body: CoreLocale.text("push.lives.body", fallback: "Your bugs are hungry. The paintings are waiting!"),
                                 priority: 0))
        }

        let events = LiveEvents.shared
        for e in events.upcomingEvents(withinDays: 2) where e.kind == .race {
            out.append(Candidate(id: "race_\(e.id)", date: e.start,
                                 title: CoreLocale.text("push.race.title", fallback: "A race is starting"),
                                 body: CoreLocale.text("push.race.body", fallback: "Beat your rivals and win a gold pack."),
                                 priority: 1))
        }
        for e in events.activeEvents where e.kind != .double && events.isJoined(e) {
            let at = e.end.addingTimeInterval(-2 * 3_600)
            out.append(Candidate(id: "ending_\(e.id)", date: at,
                                 title: CoreLocale.text("push.ending.title", fallback: "Event ends soon"),
                                 body: CoreLocale.text("push.ending.body", fallback: "Only 2 hours left to grab your rewards."),
                                 priority: 2))
        }

        let showcase = Showcase.shared
        if let at = showcase.dreamNotificationDate(now: now), let d = showcase.dream {
            let name: String
            switch d.kind {
            case .skin: name = SkinCatalog.skin(d.id)?.name ?? d.id
            default: name = SkinCatalog.cosmetic(d.id).map { CoreLocale.text($0.nameKey, fallback: $0.id) } ?? d.id
            }
            out.append(Candidate(id: "dream_reached", date: daytime(at),
                                 title: CoreLocale.text("push.dream.title", fallback: "Your dream came true"),
                                 body: String(format: CoreLocale.text("push.dream.body", fallback: "%@ is waiting for you."), name),
                                 priority: 1))
        }

        if case .waiting(let readyAt) = Parcel.shared.state {
            out.append(Candidate(id: "parcel_ready", date: readyAt,
                                 title: CoreLocale.text("push.parcel.title", fallback: "Your parcel has arrived"),
                                 body: CoreLocale.text("push.parcel.body", fallback: "A gift was delivered to the museum. Open it!"),
                                 priority: 0))
        }

        if let end = Album.shared.seasonEnd {
            out.append(Candidate(id: "season_end", date: end.addingTimeInterval(-24 * 3_600),
                                 title: CoreLocale.text("push.season.title", fallback: "Album season ends tomorrow"),
                                 body: CoreLocale.text("push.season.body", fallback: "Last chance to complete your sets."),
                                 priority: 3))
        }

        // Daily reward: tomorrow at 10:00 local.
        let tomorrow = DayKey.nextMidnight(after: now)
        let tenAM = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: tomorrow) ?? tomorrow.addingTimeInterval(36_000)
        out.append(Candidate(id: "daily_reward", date: tenAM,
                             title: CoreLocale.text("push.daily.title", fallback: "Daily reward"),
                             body: CoreLocale.text("push.daily.body", fallback: "Today's gift is waiting for you."),
                             priority: 4))
        return out
    }

    /// Moves dates outside the RC window (default 21:00-09:00) to the next window start.
    private func daytime(_ date: Date) -> Date {
        let cal = Calendar.current
        let (start, end) = window
        let hour = cal.component(.hour, from: date)
        if hour >= end {
            let next = cal.date(byAdding: .day, value: 1, to: date) ?? date
            return cal.date(bySettingHour: start, minute: 0, second: 0, of: next) ?? date
        }
        if hour < start {
            return cal.date(bySettingHour: start, minute: 0, second: 0, of: date) ?? date
        }
        return date
    }
}
