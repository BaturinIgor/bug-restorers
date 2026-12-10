//
//  AlbumView.swift
//  UI
//
//  album: season name + timer, progress, pending packs, star chest, grid of 12 sets.
//  album_set: the 9 cards of a set with the set reward. star_chest: 300 / 800 stars.
//  v2: the album's stars are "blestki" (sparkles icon); jokers close a missing card of a set with 7+ of 9
//  (silver: rarity <= 3, gold: any), max 3 per season; the star chest warns when it delays the Dream.
//

import SwiftUI

struct AlbumView: View {
    @ObservedObject private var album = Album.shared
    @ObservedObject private var economy = Economy.shared
    private var router: AppRouter { AppRouter.shared }
    /// Shown on its own (not inside the Collections tab, which has its own header and the tab bar):
    /// a ScreenHeader with a back button, like the other full screens.
    var onClose: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 0) {
            if let onClose {
                ScreenHeader(title: CollectionsSegment.album.title, onBack: onClose)
            }
            scroll
        }
    }

    private var scroll: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                actions
                winterTale
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(album.sets) { set in
                        setTile(set)
                    }
                }
            }
            .padding(16)
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            HStack {
                Text(LF("album.season", album.seasonName))
                    .font(Theme.heading(24))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(Theme.textOnDark)
                Spacer()
                if let end = album.seasonEnd, end > Date() {
                    TimerLabel(until: end, font: Theme.font(14, .bold), color: Theme.goldLight)
                }
            }
            ProgressBar(value: album.progress, height: 20, tint: Theme.green,
                        label: "\(album.uniqueOwnedCount)/\(album.totalCards)")
            if album.isAlbumComplete {
                Label(L("album.complete"), systemImage: "crown.fill")
                    .font(Theme.font(15, .heavy))
                    .foregroundColor(Theme.goldLight)
            }
        }
        .padding(album.seasonBackgroundName.flatMap { UIKitArt.image($0) } != nil ? 10 : 0)
        .background(seasonScene)
    }

    /// Spring season: the blooming garden card scene behind the header (darkened for the light text).
    @ViewBuilder private var seasonScene: some View {
        if let name = album.seasonBackgroundName, let bg = UIKitArt.image(name) {
            GeometryReader { geo in
                Image(uiImage: bg).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .overlay(Color.black.opacity(0.4))
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .accessibilityHidden(true)
        }
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Button {
                router.push(.packOpen)
            } label: {
                HStack(spacing: 6) {
                    SymbolArt("rectangle.stack.fill", art: "it_pack_blue", size: 17, color: .white)
                    Text(LF("album.open_packs", economy.totalPendingPacks))
                }
            }
            .buttonStyle(BulgeButtonStyle(kind: .primary, fullWidth: true, fontSize: 16))
            .disabled(economy.totalPendingPacks == 0)
            .opacity(economy.totalPendingPacks == 0 ? 0.6 : 1)

            Button {
                router.push(.starChest)
            } label: {
                HStack(spacing: 6) {
                    SymbolArt("sparkles", art: "it_sparkle", size: 17, color: Theme.ink)
                    Text("\(economy.blestki)")
                }
            }
            .buttonStyle(BulgeButtonStyle(kind: .gold, fullWidth: true, fontSize: 16))
            .accessibilityLabel(Text(LF("blestki.a11y", economy.blestki)))
        }
    }

    /// Winter Tale exclusives (art 270-284): won in winter-themed events, shown during the holidays or once owned.
    @ViewBuilder private var winterTale: some View {
        let cards = album.winterExclusives
        let ownedCount = cards.filter { album.isOwned($0.id) }.count
        if !cards.isEmpty, EventCalendar.isWinterDay(Date()) || ownedCount > 0 {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(CoreLocale.text("event.winter_tale.title", fallback: "Winter Tale"))
                        .font(Theme.font(17, .heavy))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
                    Spacer()
                    Text("\(ownedCount)/\(cards.count)")
                        .font(Theme.font(14, .heavy))
                        .foregroundColor(Theme.goldLight)
                        .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
                }
                HStack(spacing: 8) {
                    ForEach(cards) { card in
                        let owned = album.isOwned(card.id)
                        Button {
                            guard owned else { AppRouter.shared.showToast(L("album.winter_tale.hint")); return }
                            SoundEngine.shared.play(.cardFlip)
                            AppRouter.shared.push(.cardDetail(card.id))
                        } label: {
                            CardView(card: card, owned: owned, isNew: album.isUnseen(card.id), width: 70)
                        }
                        .buttonStyle(.plain)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(10)
            .background {
                // second winter scene (art 281) behind the strip; snowy gradient when the art is missing
                if let bg = UIKitArt.image("card_bg_winter_rink") {
                    GeometryReader { geo in
                        Image(uiImage: bg).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                            .overlay(Color.black.opacity(0.3))
                    }
                } else {
                    LinearGradient(colors: [Color(hex: "#2E5D9A"), Color(hex: "#BFE6FF")], startPoint: .top, endPoint: .bottom)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.goldLight, lineWidth: 2))
        }
    }

    /// Set scene (art 226-237) with its best hand-painted portrait (238-269); circle + symbol fallback.
    @ViewBuilder private func setEmblem(_ set: CardSetDef) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        if let bg = UIKitArt.image("card_bg_\(set.id)") {
            let star = album.cards(inSet: set.id).sorted { $0.rarity > $1.rarity }
                .first { UIKitArt.has("card_\($0.id)") }
            ZStack {
                Image(uiImage: bg).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
                if let star, let ui = UIKitArt.image("card_\(star.id)") {
                    Image(uiImage: ui).resizable().interpolation(.high).aspectRatio(contentMode: .fit).padding(4)
                }
            }
            .frame(width: 72, height: 72)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color(hex: set.color), lineWidth: 2.5))
            .shadow(color: .black.opacity(0.25), radius: 2, y: 2)
        } else {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Color(hex: set.color).opacity(0.7), Color(hex: set.color)],
                                         startPoint: .top, endPoint: .bottom))
                Image(systemName: set.symbol)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(.white)
            }
            .frame(width: 58, height: 58)
        }
    }

    private func setTile(_ set: CardSetDef) -> some View {
        let owned = album.ownedCount(inSet: set.id)
        let total = max(1, album.cards(inSet: set.id).count)
        let complete = album.isSetComplete(set.id)
        let unseen = album.cards(inSet: set.id).filter { album.isUnseen($0.id) }.count
        return Button {
            SoundEngine.shared.play(.click)
            router.push(.albumSet(set.id))
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    setEmblem(set)
                    if complete {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(Theme.coin)
                            .offset(x: 30, y: -28)
                    }
                }
                Text(set.name)
                    .font(Theme.font(13, .heavy))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                ProgressBar(value: Double(owned) / Double(total), height: 12, tint: Color(hex: set.color))
                Text("\(owned)/\(total)")
                    .font(Theme.font(11, .bold))
                    .foregroundColor(Theme.inkSoft)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.creamGradient))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(complete ? Theme.gold : Theme.goldDark.opacity(0.5), lineWidth: complete ? 3 : 1.5))
            .overlay(alignment: .topTrailing) { Badge(count: unseen).offset(x: 4, y: -4) }
        }
        .buttonStyle(.plain)
    }
}

struct AlbumSetView: View {
    let setId: String
    let onClose: () -> Void
    @ObservedObject private var album = Album.shared
    @ObservedObject private var economy = Economy.shared
    @State private var jokerCard: CardDef?

    var body: some View {
        let set = album.sets.first(where: { $0.id == setId })
        let cards = album.cards(inSet: setId)
        VStack(spacing: 12) {
            ScreenHeader(title: set?.name ?? "", onBack: onClose)
            ScrollView {
                VStack(spacing: 14) {
                    if economy.jokerCount(.silver) + economy.jokerCount(.gold) > 0 && !album.isSetComplete(setId) {
                        JokerPanel(setId: setId)
                    }
                    if let set {
                        VStack(spacing: 6) {
                            Text(LF("album.set_progress", album.ownedCount(inSet: setId), cards.count))
                                .font(Theme.font(16, .heavy))
                                .foregroundColor(Theme.ink)
                            VStack(spacing: 4) {
                                Text(L("album.set_reward"))
                                    .font(Theme.font(13, .bold))
                                    .foregroundColor(Theme.inkSoft)
                                RewardRow(reward: set.reward, iconSize: 20)
                            }
                            if album.isSetComplete(setId) {
                                Label(L("album.set_done"), systemImage: "checkmark.seal.fill")
                                    .font(Theme.font(14, .heavy))
                                    .foregroundColor(Theme.greenDark)
                            }
                        }
                        .creamPanel()
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 14) {
                        ForEach(cards) { card in
                            let owned = album.isOwned(card.id)
                            Button {
                                guard owned else {
                                    if economy.canUseJoker(.silver, cardId: card.id) || economy.canUseJoker(.gold, cardId: card.id) {
                                        jokerCard = card
                                    } else {
                                        Haptics.shared.warning()
                                    }
                                    return
                                }
                                SoundEngine.shared.play(.cardFlip)
                                AppRouter.shared.push(.cardDetail(card.id))
                            } label: {
                                CardView(card: card, owned: owned, isNew: album.isUnseen(card.id), width: 100)
                                    .overlay(alignment: .bottomTrailing) {
                                        if !owned && (economy.canUseJoker(.silver, cardId: card.id) || economy.canUseJoker(.gold, cardId: card.id)) {
                                            JokerMark()
                                                .offset(x: 4, y: 4)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(16)
            }
        }
        .museumBackground("bg_collections")
        .confirmationDialog(L("joker.title"), isPresented: Binding(get: { jokerCard != nil }, set: { if !$0 { jokerCard = nil } }),
                            titleVisibility: .visible, presenting: jokerCard) { card in
            if economy.canUseJoker(.silver, cardId: card.id) {
                Button(LF("joker.use_silver", economy.jokerCount(.silver))) { useJoker(.silver, card) }
            }
            if economy.canUseJoker(.gold, cardId: card.id) {
                Button(LF("joker.use_gold", economy.jokerCount(.gold))) { useJoker(.gold, card) }
            }
            Button(L("common.cancel"), role: .cancel) {}
        } message: { _ in
            Text(LF("joker.message", max(0, 3 - economy.jokersUsedThisSeason)))
        }
        .onAppear {
            Analytics.screen("album_set")
            album.logAlbumOpen(setId: setId)
        }
    }

    private func useJoker(_ kind: JokerKind, _ card: CardDef) {
        jokerCard = nil
        guard economy.useJoker(kind, cardId: card.id) != nil else {
            Haptics.shared.warning()
            return
        }
        SoundEngine.shared.play(.stamp)
        Haptics.shared.success()
        AppRouter.shared.push(.cardDetail(card.id))
    }
}

/// Jokers in stock and the season limit (doc 09 1.4).
struct JokerPanel: View {
    let setId: String
    @ObservedObject private var album = Album.shared
    @ObservedObject private var economy = Economy.shared

    var body: some View {
        HStack(spacing: 10) {
            JokerMark()
            VStack(alignment: .leading, spacing: 2) {
                Text(LF("joker.stock", economy.jokerCount(.silver), economy.jokerCount(.gold)))
                    .font(Theme.font(14, .heavy))
                    .foregroundColor(Theme.ink)
                Text(album.ownedCount(inSet: setId) >= 7 ? L("joker.tap_missing") : L("joker.need_seven"))
                    .font(Theme.font(12, .semibold))
                    .foregroundColor(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if economy.jokerExpiryReminderDue {
                Text(L("joker.expiring"))
                    .font(Theme.font(11, .heavy))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Theme.red))
            }
        }
        .creamPanel()
    }
}

struct JokerMark: View {
    var body: some View {
        Image(systemName: "theatermasks.fill")
            .font(.system(size: 16, weight: .heavy))
            .foregroundColor(Theme.ink)
            .padding(6)
            .background(Circle().fill(Theme.goldGradient))
            .overlay(Circle().strokeBorder(Theme.goldDark, lineWidth: 1.5))
    }
}

struct StarChestView: View {
    let onClose: () -> Void
    @ObservedObject private var album = Album.shared
    @ObservedObject private var economy = Economy.shared

    var body: some View {
        Popup(title: L("chest.title"), onClose: onClose) {
            VStack(spacing: 14) {
                HStack(spacing: 6) {
                    SymbolArt("sparkles", art: "it_sparkle", size: 18, color: Theme.purple)
                    Text(LF("chest.blestki", economy.blestki))
                        .font(Theme.font(18, .heavy))
                        .foregroundColor(Theme.ink)
                }
                Text(L("chest.hint"))
                    .font(Theme.captionFont)
                    .foregroundColor(Theme.inkSoft)
                    .multilineTextAlignment(.center)
                ForEach(StarChestKind.allCases, id: \.self) { kind in
                    chestRow(kind)
                }
                // v2: blestki also buy the Dream in the showcase; say so before they are spent here.
                if let dream = Showcase.shared.dream, let price = dream.priceBlestki, economy.blestki < price + StarChestKind.small.cost {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles").foregroundColor(Theme.purple)
                        Text(LF("chest.dream_warning", price))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(Theme.font(12, .bold))
                    .foregroundColor(Theme.inkSoft)
                }
                if let next = album.starChestAvailableAt, next > Date() {
                    TimerLabel(until: next, prefix: L("chest.next"), color: Theme.ink)
                    // Skip the 24 h timer for gems (price per hour left, RC gems_star_chest_skip_per_hour).
                    if let cost = album.starChestSkipCostGems() {
                        GemPriceButton(price: cost, kind: .blue, fontSize: 15, fullWidth: true, title: L("chest.skip")) {
                            album.skipStarChestTimerWithGems()
                        }
                    }
                }
            }
        }
        .onAppear { Analytics.screen("star_chest") }
    }

    private func chestRow(_ kind: StarChestKind) -> some View {
        let can = album.canOpenStarChest(kind)
        return HStack(spacing: 10) {
            SymbolArt(kind == .big ? "shippingbox.circle.fill" : "shippingbox.fill",
                      art: kind == .big ? "ui_chest_gold" : "ui_chest_wood",
                      size: kind == .big ? 34 : 28, color: kind == .big ? Theme.gold : Theme.accentDark)
                .frame(width: 48)
            VStack(alignment: .leading, spacing: 4) {
                Text(kind == .big ? L("chest.big") : L("chest.small"))
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.ink)
                RewardRow(reward: kind.reward, iconSize: 15)
                ProgressBar(value: Double(economy.collectionStars) / Double(kind.cost), height: 12, tint: Theme.coin)
            }
            // Take what is left between the chest and the button; never push the popup wider than the screen.
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(-1)
            Button {
                guard let reward = album.openStarChest(kind) else { return }
                SoundEngine.shared.play(.packOpen)
                Haptics.shared.success()
                AppRouter.shared.showToast(L("chest.opened"))
                if reward.packs.values.reduce(0, +) > 0 {
                    AppRouter.shared.replace(.starChest, with: .packOpen)
                }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "sparkles")
                    Text("\(kind.cost)")
                }
            }
            .buttonStyle(BulgeButtonStyle(kind: can ? .green : .secondary, fontSize: 15))
            .disabled(!can)
            .fixedSize()
        }
    }
}
