//
//  ProfileView.swift
//  UI
//
//  profile: portrait of the player's equipped bug, editable name (default "Restorer #ID"), statistics, Game Center, settings.
//

import SwiftUI

struct ProfileView: View {
    let onClose: () -> Void
    @ObservedObject private var store = SaveStore.shared
    @ObservedObject private var album = Album.shared
    @ObservedObject private var gameCenter = GameCenterService.shared
    @State private var name: String = ""

    var body: some View {
        let st = store.state
        VStack(spacing: 10) {
            ScreenHeader(title: L("profile.title"), onBack: onClose)
            EvFitOrScroll {
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        bugPortrait(size: 92)
                            .overlay(alignment: .bottomTrailing) {
                                if album.isAlbumComplete {
                                    SymbolArt("crown.fill", art: "it_icon_crown", size: 24, color: Theme.coin)
                                        .shadow(color: .black.opacity(0.4), radius: 2)
                                }
                            }
                        VStack(alignment: .leading, spacing: 6) {
                            // Empty name: the default "Restorer #A1B2" reads as the name (not "Your name").
                            TextField("", text: $name, prompt: Text(defaultName(st.playerId)).foregroundColor(Theme.ink.opacity(0.75)))
                                .font(Theme.display(19))
                                .foregroundColor(Theme.ink)
                                .multilineTextAlignment(.center)
                                .textInputAutocapitalization(.words)
                                .disableAutocorrection(true)
                                .submitLabel(.done)
                                .minimumScaleFactor(0.6)
                                .padding(.vertical, 8)
                                .padding(.horizontal, 6)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Theme.cream))
                                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.gold, lineWidth: 1.5))
                                .onSubmit { AppBootstrap.shared.setPlayerName(name) }
                        }
                    }
                    .creamPanel()

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        stat("flag.checkered", L("profile.levels"), "\(max(0, st.maxLevel - 1))")
                        stat("star.fill", L("profile.stars"), "\(st.totalStars)")
                        stat("photo.artframe", L("profile.paintings"), "\(st.completedPaintings.count)")
                        stat("rectangle.stack.fill", L("profile.cards"), "\(album.uniqueOwnedCount)/\(album.totalCards)")
                        stat("trophy.fill", L("profile.races"), "\(st.racesWon)")
                        stat("flame.fill", L("profile.streak"), "\(st.daily.loginStreak)")
                    }

                    PrimaryButton(L("profile.achievements"), systemImage: "rosette", art: "medal_trophy", kind: .blue, fullWidth: true, fontSize: 18) {
                        AppRouter.shared.replace(.profile, with: .achievements)
                    }

                    if gameCenter.isAuthenticated {
                        PrimaryButton(L("profile.leaderboards"), systemImage: "list.number", art: "tab_rating", kind: .blue, fullWidth: true, fontSize: 18) {
                            AppRouter.shared.replace(.profile, with: .leaderboards)
                        }
                    } else {
                        PrimaryButton(L("profile.gc_sign_in"), systemImage: "gamecontroller.fill", art: "it_icon_trophy", kind: .blue, fullWidth: true, fontSize: 18) {
                            gameCenter.authenticate()
                        }
                    }

                    PrimaryButton(L("settings.title"), systemImage: "gearshape.fill", art: "ic_settings", kind: .secondary, fullWidth: true, fontSize: 18) {
                        AppRouter.shared.replace(.profile, with: .settings)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
        }
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .museumBackground("bg_office")
        .onAppear {
            Analytics.screen("profile")
            name = store.state.settings.playerName
        }
        .onDisappear {
            if name != store.state.settings.playerName { AppBootstrap.shared.setPlayerName(name) }
        }
    }

    /// The player's bug: the first species wearing an equipped card/skin look, else the ant mascot.
    private var portraitSpecies: Species {
        Species.playable.first { album.equippedArt(for: $0.rawValue) != nil } ?? .ant
    }

    /// Portrait of the player's equipped bug (sprite with idle blink; vector fallback) in a gold-ringed medallion.
    private func bugPortrait(size: CGFloat) -> some View {
        let sp = portraitSpecies
        return ZStack {
            Circle()
                .fill(RadialGradient(colors: [Theme.cream, Theme.creamDark], center: .center, startRadius: 2, endRadius: size * 0.6))
            SpriteBugView(species: sp, art: album.equippedArt(for: sp.rawValue),
                          skin: album.equippedSkin(for: sp.rawValue), golden: sp.isGolden)
                .padding(size * 0.1)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Theme.goldFrameGradient, lineWidth: 4))
        .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
    }

    /// Localized "Restorer" + a short stable id from the player id (e.g. "Restorer #A1B2").
    private func defaultName(_ playerId: String) -> String {
        let short = String(playerId.filter { $0.isLetter || $0.isNumber }.suffix(4)).uppercased()
        return LF("profile.default_name", short)
    }

    static let statArt: [String: String] = [
        "flag.checkered": "medal_checkered", "star.fill": "medal_stars", "photo.artframe": "medal_frame",
        "rectangle.stack.fill": "medal_cards", "trophy.fill": "medal_trophy", "flame.fill": "medal_calendar",
    ]

    private func stat(_ symbol: String, _ title: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            SymbolArt(symbol, art: ProfileView.statArt[symbol], size: 28, color: Theme.accentDark)
                .frame(height: 40)
            Text(value)
                .font(Theme.display(20))
                .foregroundColor(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(title)
                .font(Theme.font(11, .bold))
                .foregroundColor(Theme.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 4)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.creamGradient))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.gold, lineWidth: 1.5))
    }
}
