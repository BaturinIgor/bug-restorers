//
//  SettingsView.swift
//  UI
//
//  settings (one screen, no scroll): switch tiles for sound, music, vibration, notifications, colour-blind mode, language (system / en /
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
    @State private var showLanguages = false

    private var s: PlayerSettings { store.state.settings }

    var body: some View {
        ZStack {
            VStack(spacing: 8) {
                ScreenHeader(title: L("settings.title"), onBack: onClose)
                // One clean panel of big switch tiles + the language row, a grid of actions, the legal links as
                // a single line: fits an iPhone SE without scrolling (scroll only as a fallback for huge text).
                EvFitOrScroll {
                    VStack(spacing: 12) {
                        section {
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                                toggleTile("speaker.wave.2.fill", L("settings.sound"), s.soundOn, "sound")
                                toggleTile("music.note", L("settings.music"), s.musicOn, "music")
                                toggleTile("iphone.radiowaves.left.and.right", L("settings.vibration"), s.vibrationOn, "vibration")
                                toggleTile("bell.fill", L("settings.notifications"), s.notificationsOn, "notifications")
                                toggleTile("eye.fill", L("settings.color_blind"), s.colorBlindMode, "color_blind")
                                if FeatureGate.shared.isRevealed(.photo) {
                                    ChallengesToggle()
                                }
                            }
                            Text(L("settings.color_blind_note"))
                                .font(Theme.font(12, .semibold))
                                .foregroundColor(Theme.inkSoft)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                                // Review round 12: text blocks keep 16 pt from the painted frame (was 3-4 pt).
                                .padding(.horizontal, Self.textInset)
                            // Round 14: "Fewer effects" (saved in PlayerSettings): every decorative loop pauses
                            // (`decorPaused` for the whole app) and rewards are credited without flights / hops.
                            SettingsSwitchRow(art: "it_sparkle", title: L("settings.less_effects"),
                                              note: L("settings.less_effects_note"),
                                              isOn: Binding(get: { s.lessEffects },
                                                            set: { AppBootstrap.shared.setSetting("less_effects", $0) }))
                            languageRow
                        }

                        section {
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                                actionTile("arrow.clockwise", restoring ? L("common.wait") : L("shop.restore")) {
                                    guard !restoring else { return }
                                    restoring = true
                                    Task { @MainActor in
                                        let n = await StoreService.shared.restore()
                                        restoring = false
                                        AppRouter.shared.showToast(n > 0 ? LF("shop.restored", n) : L("shop.restored_none"))
                                    }
                                }
                                // Subscriptions (VIP): the system sheet, AppStore.showManageSubscriptions(in:) (iOS 15+).
                                actionTile("crown.fill", L("settings.manage_subscription")) {
                                    Task { @MainActor in await StoreService.shared.showManageSubscriptions() }
                                }
                                actionTile("gamecontroller.fill", L("settings.game_center")) {
                                    if GameCenterService.shared.isAuthenticated {
                                        GameCenterService.shared.showAchievements()
                                    } else {
                                        GameCenterService.shared.authenticate()
                                    }
                                }
                                actionTile("envelope.fill", L("settings.support")) {
                                    AppRouter.shared.replace(.settings, with: .support(nil))
                                }
                                if consent.privacyOptionsRequired {
                                    actionTile("hand.raised.fill", L("settings.privacy_options")) {
                                        consent.presentPrivacyOptions()
                                    }
                                }
                            }
                            // Legal links and credits: privacy | terms side by side (each may take two lines, never
                            // cut with "…" as the old single line was in ru/de/uk), credits on its own row.
                            VStack(spacing: 6) {
                                HStack(alignment: .top, spacing: 8) {
                                    Link(destination: AppLinks.privacyPolicy) { legalText(L("settings.privacy")) }
                                        .frame(maxWidth: .infinity)
                                    Link(destination: AppLinks.terms) { legalText(L("settings.terms")) }
                                        .frame(maxWidth: .infinity)
                                }
                                HStack(alignment: .top, spacing: 8) {
                                    Button { showCredits = true } label: { legalText(L("settings.credits")) }
                                        .buttonStyle(.plain)
                                        .frame(maxWidth: .infinity)
                                    // Delete my data: a quiet text link in the legal block (was a huge red button
                                    // that dominated the screen); the confirmation alert stays.
                                    Button {
                                        SoundEngine.shared.play(.click)
                                        confirmDelete = true
                                    } label: {
                                        HStack(spacing: 4) {
                                            if UIKitArt.has("ui_icon_delete") {
                                                KitImage(name: "ui_icon_delete")
                                                    .frame(width: 20, height: 20)
                                                    .accessibilityHidden(true)
                                            }
                                            legalText(L("settings.delete"), color: Theme.redDark)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .frame(maxWidth: .infinity)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, Self.textInset)
                            .sheet(isPresented: $showCredits) { CreditsSheet(onClose: { showCredits = false }) }
                            idRow
                                .padding(.horizontal, Self.textInset)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
            }
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            if showLanguages {
                languagePopup.zIndex(1)
            }
            if confirmDelete {
                // Game confirm popup (no system alert).
                GameChoicePopup(
                    title: L("settings.delete_title"),
                    message: L("settings.delete_message"),
                    choices: [GameChoice(id: "delete", title: L("settings.delete_confirm"), kind: .red) {
                        confirmDelete = false
                        AppBootstrap.shared.deleteAllData()
                        AppRouter.shared.popAll()
                        AppRouter.shared.route = .consent
                    }],
                    onCancel: { confirmDelete = false }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
                .zIndex(2)
            }
        }
        .museumBackground("bg_office")
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: showLanguages)
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: confirmDelete)
        .onAppear { Analytics.screen("settings") }
    }

    private var appVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return LF("settings.version", v, b)
    }

    private var currentLanguageTitle: String {
        let lang = AppLanguage(rawValue: s.language) ?? .system
        return lang == .system ? L("settings.lang_system") : lang.nativeName
    }

    private func legalText(_ title: String, color: Color = Theme.accentDark) -> some View {
        Text(title)
            .font(Theme.font(13, .bold))
            .foregroundColor(color)
            .underline()
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Extra inset of the text blocks (note, legal links, player ID) inside a section: with the panel padding
    /// and the painted rim they stand 16 pt clear of the frame.
    static let textInset: CGFloat = 12

    private func section<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 10) { content() }
            .padding(.horizontal, 4)
            .creamPanel(padding: 10)
    }

    /// Language: one row with the current language; the full list opens in a popup.
    private var languageRow: some View {
        Button {
            SoundEngine.shared.play(.click)
            showLanguages = true
        } label: {
            HStack(spacing: 8) {
                SettingsIcon(symbol: "globe", size: 34)
                // Full size, never shrunk (it was scaled under 11 pt next to the greedy spacer).
                Text(L("settings.language"))
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .fixedSize()
                    .layoutPriority(2)
                Spacer(minLength: 6)
                Text(currentLanguageTitle)
                    .font(Theme.display(15))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .layoutPriority(1)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Theme.goldGradient))
                KitArrow(direction: .forward, size: 16)
                    .foregroundColor(Theme.inkSoft)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.55)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var languagePopup: some View {
        Popup(title: L("settings.language"), onClose: { showLanguages = false }) {
            VStack(spacing: 10) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    ForEach(AppLanguage.allCases) { lang in
                        languageButton(lang.rawValue, lang == .system ? L("settings.lang_system") : lang.nativeName)
                    }
                }
                Text(L("settings.language_note"))
                    .font(Theme.captionFont)
                    .foregroundColor(Theme.inkSoft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.bottom, 6)
        }
    }

    private var idRow: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(L("settings.player_id"))
                    .font(Theme.font(12, .bold))
                    .foregroundColor(Theme.inkSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(store.state.playerId)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .textSelection(.enabled)
                Text(appVersion)
                    .font(Theme.font(12, .semibold))
                    .foregroundColor(Theme.inkSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 4)
            Button {
                UIPasteboard.general.string = store.state.playerId
                AppRouter.shared.showToast(L("settings.copied"))
            } label: {
                SettingsCopyGlyph()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L("settings.player_id")))
        }
    }

    private func toggleTile(_ symbol: String, _ title: String, _ value: Bool, _ name: String) -> some View {
        SettingsToggleTile(symbol: symbol, title: title,
                           isOn: Binding(get: { value }, set: { AppBootstrap.shared.setSetting(name, $0) }))
    }

    private func languageButton(_ code: String, _ title: String) -> some View {
        let on = s.language == code
        return Button {
            AppBootstrap.shared.setLanguage(code)
            Haptics.shared.selection()
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .font(Theme.font(14, .heavy))
                    .foregroundColor(on ? Theme.ink : Theme.inkSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 2)
                if on {
                    SymbolArt("checkmark", art: "ic_check", size: 12, color: Theme.ink)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(Capsule().fill(on ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.creamDark)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Compact action button: painted icon + title (two lines allowed) on a light pill.
    private func actionTile(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button {
            SoundEngine.shared.play(.click)
            action()
        } label: {
            HStack(spacing: 6) {
                SettingsIcon(symbol: symbol, size: 32)
                Text(title)
                    .font(Theme.font(13, .heavy))
                    .foregroundColor(Theme.ink)
                    .labelLines(title, minScale: 0.7)   // "Wiederherstellen" shrinks, never "Wiederherstel/len"
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.6)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.gold.opacity(0.6), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Big switch tile of the settings grid: painted icon, title and an ON/OFF state (green glow + check when on,
/// greyed when off). Tapping anywhere toggles it.
struct SettingsToggleTile: View {
    let symbol: String
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            SoundEngine.shared.play(.click)
            Haptics.shared.tap()
            withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) { isOn.toggle() }
        } label: {
            VStack(spacing: 4) {
                SettingsIcon(symbol: symbol, size: 36)
                    .saturation(isOn ? 1 : 0)
                    .opacity(isOn ? 1 : 0.6)
                    .overlay(alignment: .bottomTrailing) {
                        SettingsStateBadge(isOn: isOn)
                            .offset(x: 6, y: 4)
                    }
                Text(title)
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(isOn ? Theme.ink : Theme.inkSoft)
                    .multilineTextAlignment(.center)
                    .labelLines(title)   // "Kleurenblindmodus" shrinks on one line instead of breaking mid-word
                    .frame(height: 32)
            }
            .padding(.vertical, 6)
            // Review 12 (SE): "Принимать / фото-вызовы" ran into the tile's rounded border at 4 pt.
            .padding(.horizontal, 7)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isOn ? AnyShapeStyle(LinearGradient(colors: [Color.white.opacity(0.85), Theme.green.opacity(0.25)],
                                                              startPoint: .top, endPoint: .bottom))
                               : AnyShapeStyle(Color.black.opacity(0.08)))
            )
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(isOn ? Theme.green : Theme.goldDark.opacity(0.3), lineWidth: isOn ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(isOn ? "on" : "off"))
        .accessibilityAddTraits(.isButton)
    }
}

/// Full-width switch row of the settings panel: painted icon, title with a one-line note under it, and the
/// ON / OFF badge (same look as the language row; green tint when on). Tapping anywhere toggles it.
struct SettingsSwitchRow: View {
    let art: String
    let title: String
    let note: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            SoundEngine.shared.play(.click)
            Haptics.shared.tap()
            isOn.toggle()
        } label: {
            HStack(spacing: 8) {
                if UIKitArt.has(art) {
                    KitImage(name: art)
                        .frame(width: 34, height: 34)
                        .saturation(isOn ? 1 : 0)
                        .opacity(isOn ? 1 : 0.6)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(Theme.font(16, .heavy))
                        .foregroundColor(Theme.ink)
                        .labelLines(title, 1, minScale: 0.8)
                    Text(note)
                        .font(Theme.font(12, .semibold))
                        .foregroundColor(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                SettingsStateBadge(isOn: isOn)
                    .frame(width: 26, height: 26)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isOn ? AnyShapeStyle(LinearGradient(colors: [Color.white.opacity(0.85), Theme.green.opacity(0.25)],
                                                              startPoint: .top, endPoint: .bottom))
                               : AnyShapeStyle(Color.white.opacity(0.55)))
            )
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isOn ? Theme.green : Color.clear, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityHint(Text(note))
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }
}

/// "Accept photo challenges" (doc 09 1.3): incoming links are ignored when off.
struct ChallengesToggle: View {
    @ObservedObject private var studio = PhotoStudio.shared

    var body: some View {
        SettingsToggleTile(symbol: "flag.checkered", title: L("settings.accept_challenges"),
                           isOn: Binding(get: { studio.acceptChallenges }, set: { studio.acceptChallenges = $0 }))
    }
}

/// Kit icon for a settings row (music, speaker, vibration, globe...), SF symbol for the rest.
struct SettingsIcon: View {
    let symbol: String
    var size: CGFloat = 32
    private var kit: String? {
        switch symbol {
        case "speaker.wave.2.fill": return "ic_sound"
        case "music.note": return "ic_music"
        case "iphone.radiowaves.left.and.right": return "ic_vibration"
        case "globe": return "ic_language"
        case "gearshape.fill": return "ic_settings"
        case "crown.fill": return "it_icon_crown"
        case "gamecontroller.fill", "trophy.fill": return "ic_trophy"
        case "arrow.clockwise": return "icon_exchange"
        case "envelope.fill": return UIKitArt.has("ui_icon_mail") ? "ui_icon_mail" : "ic_beetle"
        case "doc.on.doc.fill": return "ui_icon_copy"
        case "trash.fill", "trash": return "ui_icon_delete"
        case "lock.shield.fill", "lock.fill": return "it_icon_lock"
        case "key.fill": return "it_icon_key"
        case "calendar": return "it_icon_calendar"
        case "gift.fill": return "it_icon_gift"
        case "heart.fill": return "it_heart"
        case "diamond.fill": return "it_gem"
        case "rectangle.stack.fill": return "it_pack_blue"
        case "music.note.list": return "ic_music"
        case "flag.checkered": return "medal_checkered"
        case "eye.fill": return "it_boost_magnifier"
        case "bell.fill": return "ui_badge_clock"
        case "hand.raised.fill": return "it_icon_lock"
        default: return nil
        }
    }
    var body: some View {
        if let kit, UIKitArt.has(kit) {
            KitImage(name: kit).frame(width: size, height: size)
        } else {
            PaintedGlyph(systemName: symbol)
                .font(.system(size: size * 0.56, weight: .bold))
                .foregroundColor(Theme.accentDark)
                .frame(width: size, height: size)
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
                    .font(.system(size: 12, weight: .regular, design: .monospaced))
                    .foregroundColor(Theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(16)
            }
        }
        .background(MuseumBackground().ignoresSafeArea())
    }
}
