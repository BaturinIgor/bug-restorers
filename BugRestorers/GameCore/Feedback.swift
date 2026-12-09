//
//  Feedback.swift
//  GameCore
//
//  docs/09 §16. Support and ratings.
//  - SupportMail: "Write to us" with a topic; the e-mail body carries player id, app version/build, iOS, device,
//    level and language so support never has to ask. Opens the mail app (mailto), falls back to copying the address.
//  - ReviewPrompter: the system rating sheet (SKStoreReviewController) only at happy moments: a hall restored,
//    a boss beaten, a 5-win first-try streak. Never after a fail or within `purchase_grace_h` of a purchase,
//    not before `min_level` / `min_sessions`, at most once per `cooldown_days` and once per app version.
//    No "do you like the game?" gate in front of it (App Store guideline 5.6.1).
//

import Foundation
import Combine
import StoreKit
import UIKit

// MARK: - Support

enum SupportTopic: String, CaseIterable, Identifiable {
    case purchase, bug, level, ads, idea, other
    var id: String { rawValue }
    var titleKey: String { "support.topic.\(rawValue)" }
    var symbol: String {
        switch self {
        case .purchase: return "creditcard.fill"
        case .bug: return "ladybug.fill"
        case .level: return "square.grid.3x3.fill"
        case .ads: return "play.rectangle.fill"
        case .idea: return "lightbulb.fill"
        case .other: return "ellipsis.bubble.fill"
        }
    }
}

@MainActor
enum SupportMail {
    static var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }

    static var deviceModel: String {
        var sys = utsname()
        uname(&sys)
        let raw = withUnsafeBytes(of: &sys.machine) { buf in
            String(decoding: buf.prefix { $0 != 0 }, as: UTF8.self)
        }
        return raw.isEmpty ? UIDevice.current.model : raw
    }

    /// Technical block appended to every support e-mail.
    static func diagnostics(extra: String? = nil) -> String {
        let s = SaveStore.shared.state
        var lines = [
            "Player ID: \(s.playerId)",
            "App: \(appVersion)",
            "iOS: \(UIDevice.current.systemVersion)",
            "Device: \(deviceModel)",
            "Level: \(s.maxLevel)",
            "Language: \(Locale.preferredLanguages.first ?? "?")",
            "VIP: \(s.vip.isActive(at: Date()) ? "yes" : "no"), purchases: \(s.purchases.purchaseCount)"
        ]
        if let extra { lines.append(extra) }
        return lines.joined(separator: "\n")
    }

    static func url(topic: SupportTopic, extra: String? = nil) -> URL? {
        let subject = "Bug Restorers · \(L(topic.titleKey)) · \(SaveStore.shared.state.playerId.prefix(8))"
        let body = "\(L("support.body_hint"))\n\n\n\n---\n\(diagnostics(extra: extra))"
        var c = URLComponents()
        c.queryItems = [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: body)]
        // "+" in the address must be %2B, otherwise some mail apps turn it into a space.
        let to = AppLinks.supportEmail.replacingOccurrences(of: "+", with: "%2B")
        return URL(string: "mailto:\(to)?\(c.percentEncodedQuery ?? "")")
    }

    /// Opens the mail app; `completion(false)` when nothing handled it (the caller offers "copy address").
    static func open(topic: SupportTopic, extra: String? = nil, completion: @escaping (Bool) -> Void = { _ in }) {
        Analytics.send(name: "support_open", params: ["topic": topic.rawValue])
        guard let u = url(topic: topic, extra: extra) else { completion(false); return }
        UIApplication.shared.open(u, options: [:]) { ok in completion(ok) }
    }

    static func copyAddress() {
        UIPasteboard.general.string = AppLinks.supportEmail
    }
}

// MARK: - Rating

struct ReviewPromptConfig: Codable, Equatable {
    var enabled: Bool = true
    var minLevel: Int = 20
    var minSessions: Int = 3
    var cooldownDays: Int = 120
    var purchaseGraceH: Double = 24
    enum CodingKeys: String, CodingKey {
        case enabled, minLevel = "min_level", minSessions = "min_sessions", cooldownDays = "cooldown_days",
             purchaseGraceH = "purchase_grace_h"
    }
}

@MainActor
final class ReviewPrompter {
    static let shared = ReviewPrompter()
    private var cancellables = Set<AnyCancellable>()
    var nowOverride: Date? = nil
    private var now: Date { nowOverride ?? Date() }
    /// Test hook: called instead of the system sheet.
    var presenter: (() -> Void)? = nil

    private init() {
        CoreBus.signals
            .sink { [weak self] signal in
                guard let self, case .levelWon(let level, _, _) = signal else { return }
                if Economy.shared.isBossLevel(level) {
                    self.happyMoment("boss")
                } else if SaveStore.shared.state.firstTryStreak == 5 {
                    self.happyMoment("streak5")
                }
            }
            .store(in: &cancellables)
    }

    var config: ReviewPromptConfig { RemoteConfigService.shared.json(.reviewPrompt, as: ReviewPromptConfig.self) ?? ReviewPromptConfig() }

    func canAsk() -> Bool {
        let cfg = config
        let s = SaveStore.shared.state
        guard cfg.enabled, s.maxLevel >= cfg.minLevel, s.sessionCount >= cfg.minSessions, s.failStreak == 0 else { return false }
        if let p = s.purchases.lastPurchaseDate, now.timeIntervalSince(p) < cfg.purchaseGraceH * 3600 { return false }
        if let last = s.fun.reviewAskedAt, now.timeIntervalSince(last) < Double(cfg.cooldownDays) * 86_400 { return false }
        if s.fun.reviewAskedVersion == SupportMail.appVersion { return false }
        return true
    }

    /// "hall", "boss", "streak5". Waits for the celebration to land, then asks once.
    func happyMoment(_ reason: String) {
        guard canAsk() else { return }
        SaveStore.shared.update { s in
            s.fun.reviewAskedAt = now
            s.fun.reviewAskedVersion = SupportMail.appVersion
        }
        Analytics.send(name: "review_prompt", params: ["reason": reason])
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
            if let p = self?.presenter { p(); return }
            let scene = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .first { $0.activationState == .foregroundActive }
            if let scene { SKStoreReviewController.requestReview(in: scene) }
        }
    }
}
