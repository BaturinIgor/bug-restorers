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
                                .minimumScaleFactor(0.75)
                                .padding(.vertical, 8)
                                .padding(.horizontal, 6)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Theme.cream))
                                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.gold, lineWidth: 1.5))
                                .onSubmit { AppBootstrap.shared.setPlayerName(name) }
                        }
                    }
                    .creamPanel()

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        // Painted medals tinted bronze / silver / gold by how far the player is; zero = dark silhouette.
                        stat("flag.checkered", L("profile.levels"), CoinLabel.grouped(max(0, st.maxLevel - 1)),
                             tierValue: max(0, st.maxLevel - 1), silver: 50, gold: 150)
                        stat("star.fill", L("profile.stars"), CoinLabel.grouped(st.totalStars),
                             tierValue: st.totalStars, silver: 150, gold: 450)
                        stat("photo.artframe", L("profile.paintings"), CoinLabel.grouped(st.completedPaintings.count),
                             tierValue: st.completedPaintings.count, silver: 10, gold: 30)
                        stat("rectangle.stack.fill", L("profile.cards"), "\(album.uniqueOwnedCount)/\(album.totalCards)",
                             tierValue: album.uniqueOwnedCount, silver: 50, gold: max(51, album.totalCards))
                        stat("trophy.fill", L("profile.races"), CoinLabel.grouped(st.racesWon),
                             tierValue: st.racesWon, silver: 5, gold: 20)
                        stat("flame.fill", L("profile.streak"), CoinLabel.grouped(st.daily.loginStreak),
                             tierValue: st.daily.loginStreak, silver: 7, gold: 30)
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

                    // Round 14: a cream pill (the grey one read as a disabled button on the cream page).
                    CreamButton(L("settings.title"), art: "ic_settings", fullWidth: true, fontSize: 18) {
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

    private func stat(_ symbol: String, _ title: String, _ value: String,
                      tierValue: Int, silver: Int, gold: Int) -> some View {
        VStack(spacing: 4) {
            Group {
                if let art = ProfileView.statArt[symbol], UIKitArt.has(art) {
                    TieredMedalArt(art: art, tier: MedalTier.forValue(tierValue, silver: silver, gold: gold),
                                   locked: tierValue <= 0, size: 44)
                } else {
                    SymbolArt(symbol, art: ProfileView.statArt[symbol], size: 28, color: Theme.accentDark)
                }
            }
            .frame(height: 46)
            Text(value)
                .font(Theme.display(20))
                .foregroundColor(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(title)
                .font(Theme.font(12, .bold))
                .foregroundColor(Theme.inkSoft)
                .multilineTextAlignment(.center)
                .readableLines(title, minScale: 1)   // 12 pt, never smaller; two lines when the title has two words
                .frame(height: 32)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 8)
        .padding(.top, 8)
        // Review 12 (SE): two-line titles ("Победы / в гонках") touched the painted rim at 8 pt.
        .padding(.bottom, 12)
        // Painted reward tile (not a flat cream card).
        .background(TodayTileBackground(art: "ui_reward_tile", fallback: Theme.cream))
        .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
    }
}
