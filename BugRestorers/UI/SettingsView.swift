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
    @State private var showCredits = false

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
                            SettingsIcon(symbol: "globe")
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
                        actionRow("envelope.fill", L("settings.support")) {
                            AppRouter.shared.replace(.settings, with: .support(nil))
                        }
                        actionRow("music.note.list", L("settings.credits")) { showCredits = true }
                            .sheet(isPresented: $showCredits) { CreditsSheet(onClose: { showCredits = false }) }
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
        .museumBackground("bg_office")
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
                SettingsIcon(symbol: symbol)
                Text(title)
                    .font(Theme.font(16, .bold))
                    .foregroundColor(Theme.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(KitToggleStyle())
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
                SettingsIcon(symbol: symbol)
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
                SettingsIcon(symbol: symbol)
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
                SettingsIcon(symbol: "flag.checkered")
                Text(L("settings.accept_challenges"))
                    .font(Theme.font(16, .bold))
                    .foregroundColor(Theme.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(KitToggleStyle())
    }
}

/// Kit icon for a settings row (music, speaker, vibration, globe...), SF symbol for the rest.
struct SettingsIcon: View {
    let symbol: String
    private var kit: String? {
        switch symbol {
        case "speaker.wave.2.fill": return "ic_sound"
        case "music.note": return "ic_music"
        case "iphone.radiowaves.left.and.right": return "ic_vibration"
        case "globe": return "ic_language"
        case "gearshape.fill": return "ic_settings"
        case "crown.fill": return "it_icon_crown"
        case "gamecontroller.fill", "trophy.fill": return "it_icon_trophy"
        case "lock.shield.fill", "lock.fill": return "it_icon_lock"
        case "key.fill": return "it_icon_key"
        case "calendar": return "it_icon_calendar"
        case "gift.fill": return "it_icon_gift"
        case "heart.fill": return "it_heart"
        case "diamond.fill": return "it_gem"
        case "rectangle.stack.fill": return "it_pack_blue"
        case "music.note.list": return "ic_music"
        default: return nil
        }
    }
    var body: some View {
        if let kit, UIKitArt.has(kit) {
            KitImage(name: kit).frame(width: 32, height: 32)
        } else {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(Theme.accentDark)
                .frame(width: 32, height: 32)
        }
    }
}

/// Licences / attribution for bundled music and sounds (CC BY requires visible credit).
struct CreditsSheet: View {
    let onClose: () -> Void
    private var text: String {
        let url = Bundle.main.url(forResource: "CREDITS", withExtension: "txt", subdirectory: "Audio")
            ?? Bundle.main.url(forResource: "CREDITS", withExtension: "txt")
        let credits = url.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        // The SIL OFL 1.1 text must ship with Nunito; show it under the credits.
        let ofl = (Bundle.main.url(forResource: "Nunito-OFL", withExtension: "txt", subdirectory: "Fonts")
            ?? Bundle.main.url(forResource: "Nunito-OFL", withExtension: "txt"))
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        guard let ofl, !ofl.isEmpty else { return credits }
        var out = credits + "\n\nNUNITO FONT LICENSE (Fonts/Nunito-OFL.txt)\n" + ofl
        if let y = (Bundle.main.url(forResource: "YesevaOne-OFL", withExtension: "txt", subdirectory: "Fonts")
            ?? Bundle.main.url(forResource: "YesevaOne-OFL", withExtension: "txt"))
            .flatMap({ try? String(contentsOf: $0, encoding: .utf8) }) {
            out += "\n\nYESEVA ONE FONT LICENSE (Fonts/YesevaOne-OFL.txt)\n" + y
        }
        return out
    }
    var body: some View {
        VStack(spacing: 8) {
            ScreenHeader(title: L("settings.credits"), onBack: onClose)
            ScrollView {
                Text(text)
                    .font(.system(size: 11, weight: .regular, design: .monospaced))
                    .foregroundColor(Theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(16)
            }
        }
        .background(MuseumBackground().ignoresSafeArea())
    }
}
