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
    @State private var page = 0

    var body: some View {
        VStack(spacing: 0) {
            if let onClose {
                ScreenHeader(title: CollectionsSegment.album.title, onBack: onClose)
                    .zIndex(1)
            }
            VStack(spacing: 10) {
                header
                actions
                // The sets as big painted covers on one page per tab (2x2 on iPhone SE, 2x3 on tall phones,
                // more columns on iPad), the groups as tabs (no arrows / dots pager, no endless scroll).
                GeometryReader { geo in
                    pager(size: geo.size)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 8)
        }
        // On its own the album gets the painted collections room (it was pure black); inside the Collections tab
        // the tab's own backdrop shows through.
        .background {
            if onClose != nil {
                MuseumBackground(scene: UIKitArt.has("bg_collections") ? "bg_collections" : nil)
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            SymbolArt("book.fill", art: "medal_album", size: 30, color: Theme.goldLight)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(LF("album.season", album.seasonName))
                        .font(Theme.heading(21))
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundColor(Theme.textOnDark)
                        .shadow(color: .black.opacity(0.7), radius: 2, y: 1)
                    Spacer(minLength: 4)
                    if album.isAlbumComplete {
                        SymbolArt("crown.fill", art: "it_icon_crown", size: 18, color: Theme.goldLight)
                            .accessibilityLabel(Text(L("album.complete")))
                    }
                    if let end = album.seasonEnd, end > Date() {
                        TimerLabel(until: end, font: Theme.font(13, .bold), color: Theme.goldLight)
                            .fixedSize()
                    }
                }
                KitProgressBar(value: album.progress, fill: .green, height: 22,
                               label: "\(album.uniqueOwnedCount)/\(album.totalCards)")
                    .frame(height: 22)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(seasonScene)
    }

    /// Season scene (spring garden etc.) behind the header, darkened for the light text; dark glass otherwise.
    @ViewBuilder private var seasonScene: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        if let name = album.seasonBackgroundName, let bg = UIKitArt.image(name) {
            GeometryReader { geo in
                Image(uiImage: bg).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .contentShape(Rectangle()) // overflow of the .fill art must not catch taps (Igor, build 76)
                    .overlay(Color.black.opacity(0.4))
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(Theme.gold.opacity(0.8), lineWidth: 1.5))
            .accessibilityHidden(true)
        } else {
            shape.fill(Color.black.opacity(0.38))
                .overlay(shape.strokeBorder(Theme.gold.opacity(0.7), lineWidth: 1.5))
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
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
            .buttonStyle(BulgeButtonStyle(kind: .primary, fullWidth: true, fontSize: 16))
            .disabled(economy.totalPendingPacks == 0)
            .mutedWhen(economy.totalPendingPacks == 0)
            .juicePulse(economy.totalPendingPacks > 0, amount: 0.03, period: 1.6)

            Button {
                router.push(.starChest)
            } label: {
                // Review round 12: a named button (painted chest + "Chest") with the sparkles balance as a small
                // painted pill, instead of two tiny icons and a bare "0" that read as emoji.
                HStack(spacing: 6) {
                    SymbolArt("shippingbox.fill", art: "ui_chest_wood", size: 18, color: Theme.ink)
                    Text(L("chest.small"))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    HStack(spacing: 2) {
                        SymbolArt("sparkles", art: BlestkiIcon.artName, size: 12, color: Theme.ink)
                        Text("\(economy.blestki)")
                            .font(Theme.display(13))
                            .monospacedDigit()
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .padding(.horizontal, 6)
                    .frame(height: 22)
                    .background(Capsule().fill(Color.black.opacity(0.12)))
                }
            }
            .buttonStyle(BulgeButtonStyle(kind: .gold, fullWidth: true, fontSize: 16))
            .accessibilityLabel(Text(LF("blestki.a11y", economy.blestki)))
        }
    }

    // MARK: Pager

    private var showsWinter: Bool {
        let cards = album.winterExclusives
        return !cards.isEmpty && (EventCalendar.isWinterDay(Date()) || cards.contains { album.isOwned($0.id) })
    }

    private func pager(size: CGSize) -> some View {
        let spacing: CGFloat = 12
        let cols = size.width > 700 ? 4 : (size.width > 520 ? 3 : 2)
        let maxRows = max(1, min(3, Int((size.height + spacing) / (135 + spacing))))
        let setsAll = album.sets
        // Fewest tabs that hold every set; the rows of a tab are as many as its sets need (no half-empty grid
        // on a 2-tab album of 12: 2x3 + 2x3).
        let perTabMax = cols * maxRows
        let groupCount = max(1, Int(ceil(Double(setsAll.count) / Double(perTabMax))))
        let perTab = max(1, Int(ceil(Double(setsAll.count) / Double(groupCount))))
        let groups = setsAll.collectionPages(of: perTab)
        let winter = showsWinter
        let count = groups.count + (winter ? 1 : 0)
        let showTabs = count > 1
        let tabsH: CGFloat = showTabs ? 50 : 0
        let areaH = max(120, size.height - tabsH - (showTabs ? 8 : 0))
        let rows = max(1, Int(ceil(Double(groups.first?.count ?? 1) / Double(cols))))
        let tileW = (size.width - CGFloat(cols - 1) * spacing) / CGFloat(cols)
        let tileH = min((areaH - CGFloat(rows - 1) * spacing) / CGFloat(rows), tileW * 1.45)
        let current = min(page, max(0, count - 1))
        return VStack(spacing: 8) {
            if showTabs {
                AlbumGroupTabs(groups: groups, winter: winter, current: current) { i in
                    SoundEngine.shared.play(.click)
                    Haptics.shared.selection()
                    withAnimation(.easeInOut(duration: 0.25)) { page = i }
                }
                .frame(height: tabsH)
            }
            TabView(selection: Binding(get: { current }, set: { page = $0 })) {
                if winter {
                    winterTale(size: CGSize(width: size.width, height: areaH))
                        .tag(0)
                }
                ForEach(Array(groups.enumerated()), id: \.offset) { idx, sets in
                    VStack(spacing: spacing) {
                        ForEach(Array(sets.collectionPages(of: cols).enumerated()), id: \.offset) { _, row in
                            HStack(spacing: spacing) {
                                ForEach(row) { set in
                                    setTile(set, size: CGSize(width: tileW, height: tileH))
                                }
                                if row.count < cols {
                                    ForEach(0..<(cols - row.count), id: \.self) { _ in
                                        Color.clear.frame(width: tileW, height: tileH)
                                    }
                                }
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(width: size.width, height: areaH, alignment: .top)
                    .tag(idx + (winter ? 1 : 0))
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: areaH)
        }
    }

    /// Winter Tale exclusives (art 270-284): won in winter-themed events, shown during the holidays or once owned.
    private func winterTale(size: CGSize) -> some View {
        let cards = album.winterExclusives
        let ownedCount = cards.filter { album.isOwned($0.id) }.count
        // Review round 13: the content sits inside the carved frame (its border + 10 pt), so the title, the ring and
        // the edge cards are never clipped by it on any width (SE 320 pt to iPad). Four cards that would be too small
        // in one row go into a 2x2 grid.
        let frameArt = UIKitArt.has("it_frame_silver")
        let frameW = min(size.width, size.height) * 0.55
        let inset = (frameArt ? CardFrameArt.border(width: frameW) : 2) + 10
        let innerW = max(1, size.width - inset * 2)
        let headerH: CGFloat = 56
        let innerH = max(1, size.height - inset * 2 - headerH - 10)
        let gap: CGFloat = 8
        let n = max(1, cards.count)
        let rowW = (innerW - CGFloat(n - 1) * gap) / CGFloat(n)
        let rowCardW = min(130, rowW, innerH / 1.36)
        let twoRows = n >= 4 && rowCardW < 72
        let perRow = twoRows ? Int(ceil(Double(n) / 2)) : n
        let gridW = (innerW - CGFloat(perRow - 1) * gap) / CGFloat(perRow)
        let cardW = max(1, twoRows ? min(130, gridW, (innerH - gap) / 2 / 1.36) : rowCardW)
        let rows = cards.collectionPages(of: perRow)
        return VStack(spacing: 10) {
            HStack {
                Text(CoreLocale.text("event.winter_tale.title", fallback: "Winter Tale"))
                    .font(Theme.heading(22))
                    .foregroundColor(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
                Spacer()
                CollectionRing(value: Double(ownedCount) / Double(max(1, cards.count)), color: Color(hex: "#7FC8FF"),
                               size: 44, label: "\(ownedCount)/\(cards.count)")
            }
            .padding(.horizontal, 4)   // clear of the frame's carved corners too
            .frame(height: headerH)
            Spacer(minLength: 0)
            VStack(spacing: gap) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: gap) {
                        ForEach(row) { card in
                            let owned = album.isOwned(card.id)
                            Button {
                                guard owned else { AppRouter.shared.showToast(L("album.winter_tale.hint")); return }
                                SoundEngine.shared.play(.cardFlip)
                                AppRouter.shared.push(.cardDetail(card.id))
                            } label: {
                                CardView(card: card, owned: owned, isNew: album.isUnseen(card.id), width: cardW)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .frame(maxWidth: innerW)
            Spacer(minLength: 0)
        }
        .padding(inset)
        .frame(width: size.width, height: size.height)
        .background {
            // second winter scene (art 281) behind the page; snowy gradient when the art is missing
            if let bg = UIKitArt.image("card_bg_winter_rink") {
                Image(uiImage: bg).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
                    .frame(width: size.width, height: size.height)
                    .clipped()
                    .contentShape(Rectangle()) // overflow of the .fill art must not catch taps (Igor, build 76)
                    .overlay(Color.black.opacity(0.25))
            } else {
                LinearGradient(colors: [Color(hex: "#2E5D9A"), Color(hex: "#BFE6FF")], startPoint: .top, endPoint: .bottom)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            if UIKitArt.has("it_frame_silver") {
                PaintedFrame(name: "it_frame_silver", width: min(size.width, size.height) * 0.55)
            } else {
                RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.goldLight, lineWidth: 2)
            }
        }
    }

    // MARK: Set cover

    /// Set scene (art 226-237) with its best hand-painted portrait (238-269); colour + symbol fallback.
    /// `unowned`: no card of the set yet: the scene in sepia and its bug as a dark silhouette (a teaser),
    /// full colour from the first card on.
    @ViewBuilder private func setScene(_ set: CardSetDef, size: CGSize, unowned: Bool = false) -> some View {
        if let bg = UIKitArt.image("card_bg_\(set.id)") {
            let star = album.cards(inSet: set.id).sorted { $0.rarity > $1.rarity }
                .first { UIKitArt.has("card_\($0.id)") }
            ZStack {
                Image(uiImage: bg).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
                    .frame(width: size.width, height: size.height)
                    .clipped()
                    .contentShape(Rectangle()) // overflow of the .fill art must not catch taps (Igor, build 76)
                    .grayscale(unowned ? 1 : 0)
                    .colorMultiply(unowned ? Color(hex: "#E9C99A") : .white)
                    .brightness(unowned ? -0.06 : 0)
                if let star, let ui = UIKitArt.image("card_\(star.id)") {
                    // Review round 12: a locked set shows its own painted bug softened and blurred under a painted
                    // lock (was a brown template silhouette that read as a blob).
                    Image(uiImage: ui).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                        .saturation(unowned ? 0.25 : 1)
                        .blur(radius: unowned ? 2 : 0)
                        .opacity(unowned ? 0.6 : 1)
                        .overlay {
                            if unowned, let lock = ["ui_badge_lock", "ic_lock"].first(where: { UIKitArt.has($0) }) {
                                KitImage(name: lock)
                                    .frame(width: min(40, size.width * 0.28), height: min(40, size.width * 0.28))
                                    .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
                            }
                        }
                    .padding(.horizontal, size.width * 0.12)
                    .padding(.top, size.height * 0.1)
                    .padding(.bottom, size.height * 0.3)
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 3)
                }
            }
        } else {
            ZStack {
                LinearGradient(colors: [Color(hex: set.color).opacity(0.7), Color(hex: set.color)],
                               startPoint: .top, endPoint: .bottom)
                PaintedGlyph(systemName: set.symbol)
                    .font(.system(size: min(size.width, size.height) * 0.3, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.bottom, size.height * 0.2)
            }
        }
    }

    private func setTile(_ set: CardSetDef, size: CGSize) -> some View {
        let owned = album.ownedCount(inSet: set.id)
        let total = max(1, album.cards(inSet: set.id).count)
        let complete = album.isSetComplete(set.id)
        let unseen = album.cards(inSet: set.id).filter { album.isUnseen($0.id) }.count
        let frameName = complete ? "it_frame_gold" : "it_frame_bronze"
        let frameW = min(size.width, size.height) * 0.7
        let border = UIKitArt.has(frameName) ? CardFrameArt.border(width: frameW) : 3
        let ring = min(52, max(38, size.height * 0.3))
        return Button {
            SoundEngine.shared.play(.click)
            router.push(.albumSet(set.id))
        } label: {
            ZStack(alignment: .bottom) {
                setScene(set, size: size, unowned: owned == 0)
                    .frame(width: size.width, height: size.height)
                // name plate across the bottom: the full set name, two lines and shrinking rather than clipped
                Text(set.name)
                    .font(Theme.heading(min(18, size.width * 0.11)))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .readableLines(set.name)
                    .shadow(color: .black.opacity(0.85), radius: 0, x: 0, y: 1.5)
                    .padding(.horizontal, border + 4)
                    .padding(.top, 14)
                    .padding(.bottom, border + 2)
                    .frame(width: size.width)
                    .background(LinearGradient(colors: [Color.black.opacity(0), Color.black.opacity(0.75)],
                                               startPoint: .top, endPoint: .bottom))
            }
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                if UIKitArt.has(frameName) {
                    PaintedFrame(name: frameName, width: frameW)
                } else {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(complete ? Theme.gold : Color(hex: set.color), lineWidth: 3)
                }
            }
            .overlay(alignment: .topTrailing) {
                CollectionRing(value: Double(owned) / Double(total), color: Color(hex: set.color), size: ring,
                               label: "\(owned)/\(total)")
                    .padding(border * 0.6)
            }
            .overlay(alignment: .topLeading) {
                Group {
                    if complete {
                        TodayCheckBadge(size: ring * 0.62)
                    } else {
                        SetChestArt(open: false, size: ring * 0.75, rays: false)
                    }
                }
                .padding(border * 0.7)
            }
            .overlay(alignment: .topTrailing) {
                // Inside the tile (on the ring's corner), never past its edge: the paged TabView clips anything
                // outside the page, which cut the count in half (owner build 76).
                Badge(count: unseen).padding(.top, max(4, border * 0.35)).padding(.trailing, max(4, border * 0.35))
            }
            .shadow(color: complete ? Theme.gold.opacity(0.6) : .black.opacity(0.35), radius: complete ? 7 : 4, x: 0, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "\(set.name), \(owned)/\(total)"))
    }
}

struct AlbumSetView: View {
    let setId: String
    let onClose: () -> Void
    @ObservedObject private var album = Album.shared
    @ObservedObject private var economy = Economy.shared
    @State private var jokerCard: CardDef?

    private var showsJokers: Bool {
        economy.jokerCount(.silver) + economy.jokerCount(.gold) > 0 && !album.isSetComplete(setId)
    }

    var body: some View {
        let set = album.sets.first(where: { $0.id == setId })
        let cards = album.cards(inSet: setId)
        VStack(spacing: 8) {
            // Igor (build 76): "back does nothing" on the set page. The hero's .fill scene art overflowed its
            // band (clipped draws, but still hit-tests) and, coming later in the VStack, sat above the back button.
            // The header now stays on top and the art no longer catches taps.
            ScreenHeader(title: set?.name ?? "", onBack: onClose)
                .zIndex(1)
            GeometryReader { geo in
                // The whole set as one illustrated album page: the hero band (progress ring, big reward chest),
                // jokers, then the 3x3 card slots sized to fit what is left, so nothing scrolls.
                let heroH: CGFloat = 128
                let jokerH: CGFloat = showsJokers ? 70 : 0
                let gap: CGFloat = 10
                let rows = CGFloat(max(1, (cards.count + 2) / 3))
                let gridH = geo.size.height - heroH - jokerH - gap * 2 - 12
                let byW = (min(geo.size.width, 560) - 32 - gap * 2) / 3
                let byH = (gridH - gap * (rows - 1)) / rows / 1.36
                let cw = max(72, min(150, byW, byH))
                CollectionsFit {
                    VStack(spacing: gap) {
                        if let set {
                            hero(set, cards: cards)
                                .frame(height: heroH)
                        }
                        if showsJokers {
                            JokerPanel(setId: setId)
                        }
                        grid(cards, cardWidth: cw, gap: gap)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .museumBackground("bg_collections")
        .overlay {
            // Game popup (no system confirmation dialog): silver / gold joker for the missing card.
            if let card = jokerCard {
                GameChoicePopup(
                    title: L("joker.title"),
                    message: LF("joker.message", max(0, 3 - economy.jokersUsedThisSeason)),
                    choices: jokerChoices(card),
                    onCancel: { jokerCard = nil }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: jokerCard?.id)
        .onAppear {
            Analytics.screen("album_set")
            album.logAlbumOpen(setId: setId)
        }
    }

    /// Set scene with the progress ring, the reward and the big set chest (open once the set is done).
    private func hero(_ set: CardSetDef, cards: [CardDef]) -> some View {
        let owned = album.ownedCount(inSet: setId)
        let complete = album.isSetComplete(setId)
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return HStack(spacing: 10) {
            CollectionRing(value: Double(owned) / Double(max(1, cards.count)), color: Color(hex: set.color), size: 70,
                           label: "\(owned)/\(cards.count)")
                .accessibilityLabel(Text(LF("album.set_progress", owned, cards.count)))
            VStack(alignment: .leading, spacing: 5) {
                Text(complete ? L("album.set_done") : L("album.set_reward"))
                    .font(Theme.heading(18))
                    .foregroundColor(complete ? Theme.goldLight : .white)
                    .lineLimit(3)
                    .minimumScaleFactor(0.75)
                    .shadow(color: .black.opacity(0.8), radius: 0, x: 0, y: 1.5)
                RewardRow(reward: set.reward, iconSize: 18)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Theme.cream.opacity(0.92)))
                    .overlay(Capsule().strokeBorder(Theme.gold, lineWidth: 1.5))
                    .opacity(complete ? 0.7 : 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            SetChestArt(open: complete, size: 86)
                .juicePulse(!complete && owned >= cards.count - 1, amount: 0.05, period: 1.4)
                .overlay(alignment: .bottomTrailing) {
                    if complete { TodayCheckBadge(size: 28) }
                }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background {
            GeometryReader { geo in
                ZStack {
                    if let bg = UIKitArt.image("card_bg_\(set.id)") {
                        Image(uiImage: bg).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                            .contentShape(Rectangle()) // overflow of the .fill art must not catch taps (Igor, build 76)
                    } else {
                        Color(hex: set.color)
                    }
                    LinearGradient(colors: [Color.black.opacity(0.55), Color.black.opacity(0.15)],
                                   startPoint: .leading, endPoint: .trailing)
                }
            }
            .clipShape(shape)
            .allowsHitTesting(false)
        }
        .overlay {
            if UIKitArt.has("it_frame_gold") {
                PaintedFrame(name: "it_frame_gold", width: 96)
            } else {
                shape.strokeBorder(Theme.gold, lineWidth: 2.5)
            }
        }
        .shadow(color: .black.opacity(0.35), radius: 6, x: 0, y: 3)
    }

    private func grid(_ cards: [CardDef], cardWidth: CGFloat, gap: CGFloat) -> some View {
        VStack(spacing: gap) {
            ForEach(Array(cards.collectionPages(of: 3).enumerated()), id: \.offset) { _, row in
                HStack(spacing: gap) {
                    ForEach(row) { card in
                        cardSlot(card, width: cardWidth)
                    }
                }
            }
        }
    }

    private func cardSlot(_ card: CardDef, width: CGFloat) -> some View {
        let owned = album.isOwned(card.id)
        let jokerable = !owned && (economy.canUseJoker(.silver, cardId: card.id) || economy.canUseJoker(.gold, cardId: card.id))
        return Button {
            guard owned else {
                if jokerable {
                    jokerCard = card
                } else {
                    Haptics.shared.warning()
                }
                return
            }
            SoundEngine.shared.play(.cardFlip)
            AppRouter.shared.push(.cardDetail(card.id))
        } label: {
            CardView(card: card, owned: owned, isNew: album.isUnseen(card.id), width: width)
                .overlay(alignment: .bottomTrailing) {
                    if jokerable {
                        JokerMark()
                            .padding(2) // inside the card, never clipped by the page
                    }
                }
        }
        .buttonStyle(.plain)
    }

    private func jokerChoices(_ card: CardDef) -> [GameChoice] {
        var list: [GameChoice] = []
        if economy.canUseJoker(.silver, cardId: card.id) {
            list.append(GameChoice(id: "silver", title: LF("joker.use_silver", economy.jokerCount(.silver)), kind: .blue) {
                useJoker(.silver, card)
            })
        }
        if economy.canUseJoker(.gold, cardId: card.id) {
            list.append(GameChoice(id: "gold", title: LF("joker.use_gold", economy.jokerCount(.gold)), kind: .primary) {
                useJoker(.gold, card)
            })
        }
        return list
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
                    .font(Theme.font(12, .heavy))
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
        PaintedGlyph(systemName: "theatermasks.fill")
            .font(.system(size: 16, weight: .heavy))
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
                    SymbolArt("sparkles", art: BlestkiIcon.artName, size: 18, color: Theme.purple)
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
                        BlestkiIcon(size: 12)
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
                    BlestkiIcon(size: 14, tint: .white)
                    Text("\(kind.cost)")
                }
            }
            // Round 14: the same green pill toned down when the chest is not affordable (was a grey pill).
            .buttonStyle(BulgeButtonStyle(kind: .green, fontSize: 15))
            .mutedWhen(!can)
            .disabled(!can)
            .fixedSize()
        }
    }
}
