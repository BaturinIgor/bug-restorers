//
//  ProfileView.swift
//  UI
//
//  profile: procedural avatar, editable name, statistics, Game Center, settings.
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
            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 10) {
                        ProceduralAvatar(params: RaceBots.playerAvatar(playerId: st.playerId, name: st.settings.playerName), size: 96)
                            .overlay(alignment: .bottomTrailing) {
                                if album.isAlbumComplete {
                                    Image(systemName: "crown.fill")
                                        .font(.system(size: 26, weight: .bold))
                                        .foregroundColor(Theme.coin)
                                        .shadow(color: .black.opacity(0.4), radius: 2)
                                }
                            }
                        TextField("", text: $name, prompt: Text(L("profile.name_placeholder")).foregroundColor(Theme.inkSoft.opacity(0.8)))
                            .font(Theme.font(20, .heavy))
                            .foregroundColor(Theme.ink)
                            .multilineTextAlignment(.center)
                            .textInputAutocapitalization(.words)
                            .disableAutocorrection(true)
                            .submitLabel(.done)
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.cream))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.gold, lineWidth: 1.5))
                            .onSubmit { AppBootstrap.shared.setPlayerName(name) }
                    }
                    .creamPanel()

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        stat("flag.checkered", L("profile.levels"), "\(max(0, st.maxLevel - 1))")
                        stat("star.fill", L("profile.stars"), "\(st.totalStars)")
                        stat("photo.artframe", L("profile.paintings"), "\(st.completedPaintings.count)")
                        stat("rectangle.stack.fill", L("profile.cards"), "\(album.uniqueOwnedCount)/\(album.totalCards)")
                        stat("trophy.fill", L("profile.races"), "\(st.racesWon)")
                        stat("flame.fill", L("profile.streak"), "\(st.daily.loginStreak)")
                    }

                    PrimaryButton(L("profile.achievements"), systemImage: "rosette", kind: .blue, fullWidth: true, fontSize: 16) {
                        AppRouter.shared.replace(.profile, with: .achievements)
                    }

                    if gameCenter.isAuthenticated {
                        PrimaryButton(L("profile.leaderboards"), systemImage: "list.number", kind: .blue, fullWidth: true, fontSize: 16) {
                            AppRouter.shared.replace(.profile, with: .leaderboards)
                        }
                    } else {
                        PrimaryButton(L("profile.gc_sign_in"), systemImage: "gamecontroller.fill", kind: .blue, fullWidth: true) {
                            gameCenter.authenticate()
                        }
                    }

                    PrimaryButton(L("settings.title"), systemImage: "gearshape.fill", kind: .secondary, fullWidth: true) {
                        AppRouter.shared.replace(.profile, with: .settings)
                    }
                }
                .padding(16)
            }
        }
        .museumBackground()
        .onAppear {
            Analytics.screen("profile")
            name = store.state.settings.playerName
        }
        .onDisappear {
            if name != store.state.settings.playerName { AppBootstrap.shared.setPlayerName(name) }
        }
    }

    private func stat(_ symbol: String, _ title: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(Theme.accentDark)
            Text(value)
                .font(Theme.font(22, .heavy))
                .foregroundColor(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(title)
                .font(Theme.font(12, .bold))
                .foregroundColor(Theme.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.creamGradient))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.gold, lineWidth: 1.5))
    }
}
