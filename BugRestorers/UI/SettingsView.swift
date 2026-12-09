//
//  SettingsView.swift
//  UI
//
//  settings: sound, music, vibration, notifications, colour-blind mode, language (system / en /
//  ru), restore purchases, manage subscription, privacy options (UMP), privacy policy, terms of use
//  (Apple standard EULA), support e-mail,
//  player ID for support, Game Center, delete data (with confirmation).
//

import SwiftUI
import UIKit

struct SettingsView: View {
    let onClose: () -> Void
    @ObservedObject private var store = SaveStore.shared
    @ObservedObject private var consent = ConsentService.shared
    @State private var confirmDelete = false
    @State private var restoring = false

    private var s: PlayerSettings { store.state.settings }

    var body: some View {
        VStack(spacing: 8) {
            ScreenHeader(title: L("settings.title"), onBack: onClose)
            ScrollView {
                VStack(spacing: 14) {
                    section {
                        toggleRow("speaker.wave.2.fill", L("settings.sound"), s.soundOn, "sound")
                        toggleRow("music.note", L("settings.music"), s.musicOn, "music")
                        toggleRow("iphone.radiowaves.left.and.right", L("settings.vibration"), s.vibrationOn, "vibration")
                        toggleRow("bell.fill", L("settings.notifications"), s.notificationsOn, "notifications")
                        toggleRow("eye.fill", L("settings.color_blind"), s.colorBlindMode, "color_blind")
                        Text(L("settings.color_blind_note"))
                            .font(Theme.captionFont)
                            .foregroundColor(Theme.inkSoft)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if FeatureGate.shared.isRevealed(.photo) {
                            ChallengesToggle()
                        }
                    }

                    section {
                        HStack {
                            Image(systemName: "globe")
                                .foregroundColor(Theme.accentDark)
                                .frame(width: 28)
                            Text(L("settings.language"))
                                .font(Theme.font(16, .bold))
                                .foregroundColor(Theme.ink)
                            Spacer()
                        }
                        ScrollView {
                            LazyVStack(spacing: 6) {
                                ForEach(AppLanguage.allCases) { lang in
                                    languageButton(lang.rawValue, lang == .system ? L("settings.lang_system") : lang.nativeName)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .frame(height: 240)
                        Text(L("settings.language_note"))
                            .font(Theme.captionFont)
                            .foregroundColor(Theme.inkSoft)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    section {
                        actionRow("arrow.clockwise", restoring ? L("common.wait") : L("shop.restore")) {
                            guard !restoring else { return }
                            restoring = true
                            Task { @MainActor in
                                let n = await StoreService.shared.restore()
                                restoring = false
                                AppRouter.shared.showToast(n > 0 ? LF("shop.restored", n) : L("shop.restored_none"))
                            }
                        }
                        // Subscriptions (VIP): the system sheet, AppStore.showManageSubscriptions(in:) (iOS 15+).
                        actionRow("crown.fill", L("settings.manage_subscription")) {
                            Task { @MainActor in await StoreService.shared.showManageSubscriptions() }
                        }
                        actionRow("gamecontroller.fill", L("settings.game_center")) {
                            if GameCenterService.shared.isAuthenticated {
                                GameCenterService.shared.showAchievements()
                            } else {
                                GameCenterService.shared.authenticate()
                            }
                        }
                        if consent.privacyOptionsRequired {
                            actionRow("hand.raised.fill", L("settings.privacy_options")) {
                                consent.presentPrivacyOptions()
                            }
                        }
                        linkRow("lock.shield.fill", L("settings.privacy"), AppLinks.privacyPolicy)
                        linkRow("doc.text.fill", L("settings.terms"), AppLinks.terms)
                        if let mail = URL(string: "mailto:\(AppLinks.supportEmail.replacingOccurrences(of: "+", with: "%2B"))?subject=Bug%20Restorers%20\(store.state.playerId)") {
                            linkRow("envelope.fill", L("settings.support"), mail)
                        }
                    }

                    section {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L("settings.player_id"))
                                    .font(Theme.font(13, .bold))
                                    .foregroundColor(Theme.inkSoft)
                                Text(store.state.playerId)
                                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                                    .foregroundColor(Theme.ink)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                                    .textSelection(.enabled)
                            }
                            Spacer()
                            Button {
                                UIPasteboard.general.string = store.state.playerId
                                AppRouter.shared.showToast(L("settings.copied"))
                            } label: {
                                Image(systemName: "doc.on.doc.fill")
                                    .foregroundColor(Theme.accentDark)
                            }
                            .buttonStyle(.plain)
                        }
                        Text(appVersion)
                            .font(Theme.captionFont)
                            .foregroundColor(Theme.inkSoft)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    PrimaryButton(L("settings.delete"), systemImage: "trash.fill", kind: .red, fullWidth: true) {
                        confirmDelete = true
                    }
                }
                .padding(16)
            }
        }
        .museumBackground()
        .onAppear { Analytics.screen("settings") }
        .alert(L("settings.delete_title"), isPresented: $confirmDelete) {
            Button(L("settings.delete_confirm"), role: .destructive) {
                AppBootstrap.shared.deleteAllData()
                AppRouter.shared.popAll()
                AppRouter.shared.route = .consent
            }
            Button(L("common.cancel"), role: .cancel) {}
        } message: {
            Text(L("settings.delete_message"))
        }
    }

    private var appVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return LF("settings.version", v, b)
    }

    private func section<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 12) { content() }
            .creamPanel(padding: 14)
    }

    private func toggleRow(_ symbol: String, _ title: String, _ value: Bool, _ name: String) -> some View {
        Toggle(isOn: Binding(get: { value }, set: { AppBootstrap.shared.setSetting(name, $0) })) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .foregroundColor(Theme.accentDark)
                    .frame(width: 28)
                Text(title)
                    .font(Theme.font(16, .bold))
                    .foregroundColor(Theme.ink)
            }
        }
        .tint(Theme.green)
    }

    private func languageButton(_ code: String, _ title: String) -> some View {
        let on = s.language == code
        return Button {
            AppBootstrap.shared.setLanguage(code)
            Haptics.shared.selection()
        } label: {
            HStack(spacing: 8) {
                Text(title)
                    .font(Theme.font(15, .heavy))
                    .foregroundColor(on ? Theme.ink : Theme.inkSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                if on {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .heavy))
                        .foregroundColor(Theme.ink)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Capsule().fill(on ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.creamDark)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func actionRow(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .foregroundColor(Theme.accentDark)
                    .frame(width: 28)
                Text(title)
                    .font(Theme.font(16, .bold))
                    .foregroundColor(Theme.ink)
                Spacer()
                Image(systemName: "chevron.forward")
                    .foregroundColor(Theme.inkSoft)
            }
        }
        .buttonStyle(.plain)
    }

    private func linkRow(_ symbol: String, _ title: String, _ url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .foregroundColor(Theme.accentDark)
                    .frame(width: 28)
                Text(title)
                    .font(Theme.font(16, .bold))
                    .foregroundColor(Theme.ink)
                Spacer()
                Image(systemName: "arrow.up.right.square")
                    .foregroundColor(Theme.inkSoft)
            }
        }
    }
}

/// "Accept photo challenges" (doc 09 1.3): incoming links are ignored when off.
struct ChallengesToggle: View {
    @ObservedObject private var studio = PhotoStudio.shared

    var body: some View {
        Toggle(isOn: Binding(get: { studio.acceptChallenges }, set: { studio.acceptChallenges = $0 })) {
            HStack(spacing: 8) {
                Image(systemName: "flag.checkered")
                    .foregroundColor(Theme.accentDark)
                    .frame(width: 28)
                Text(L("settings.accept_challenges"))
                    .font(Theme.font(16, .bold))
                    .foregroundColor(Theme.ink)
            }
        }
        .tint(Theme.green)
    }
}
