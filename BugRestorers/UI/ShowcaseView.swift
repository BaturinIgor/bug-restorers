//
//  ShowcaseView.swift
//  UI
//
//  Outfits (Collections -> Outfits, doc 09 1.5, doc 10 4.8):
//  - "My outfits": owned skins by species, equip (Album.equipSkin), "Listen" plays the skin's crunch;
//  - "Showcase of legends": the hero card (legend of the week) with a live mini field, try-on, the Dream;
//    then skins, the royal set rest, frames and pedestals. Prices: blestki from level 10, gems from 25
//    (`Showcase.showBlestkiPrice / showGemsPrice`); before that the item shows "collect it" without a price;
//  - ShowcaseItemView: one item, every slot described, buy / try on / dream;
//  - SkinRevealView: the presentation after a purchase (~3 s, curtains, flash, pop, ribbon, badge; tap skips).
//

import SwiftUI

// MARK: - Helpers

enum SkinText {
    static func rarity(_ r: SkinRarity) -> String { L("rarity.\(r.rawValue)") }

    static func rarityColor(_ r: SkinRarity) -> Color {
        switch r {
        case .common: return Theme.inkSoft
        case .rare: return Theme.blue
        case .epic: return Theme.purple
        case .legendary: return Theme.accent
        case .mythic: return Theme.red
        }
    }

    @MainActor static func name(_ item: ShowcaseItem) -> String {
        switch item.kind {
        case .skin: return SkinCatalog.skin(item.id)?.name ?? item.id
        case .setRest:
            let set = SkinCatalog.sets.first { $0.id == item.setId }
            return LF("showcase.set_rest", set.map { CoreLocale.text($0.nameKey, fallback: $0.id) } ?? "")
        default: return SkinCatalog.cosmetic(item.id).map { CoreLocale.text($0.nameKey, fallback: $0.id) } ?? item.id
        }
    }
}

/// Price buttons of a showcase item by the visibility rules; nil price = not sold for that currency.
struct ShowcasePriceButtons: View {
    let item: ShowcaseItem
    /// Big painted buttons with an "or" medallion between them (legend of the week stage).
    var large = false
    let onBought: () -> Void
    @ObservedObject private var showcase = Showcase.shared
    @ObservedObject private var economy = Economy.shared

    var body: some View {
        let both = showcase.showBlestkiPrice && item.priceBlestki != nil && showcase.showGemsPrice && item.priceGems != nil
        HStack(spacing: large && both ? 4 : 8) {
            if showcase.showBlestkiPrice, let p = item.priceBlestki {
                Button {
                    buy(.blestki)
                } label: {
                    HStack(spacing: large ? 6 : 4) {
                        BlestkiIcon(size: large ? 20 : 15, tint: .white)
                        Text("\(p)").monospacedDigit()
                    }
                }
                .buttonStyle(BulgeButtonStyle(kind: economy.blestki >= p ? .green : .secondary, fullWidth: true, fontSize: large ? 20 : 16))
            }
            if large && both {
                ShowcaseOrMedallion()
            }
            if showcase.showGemsPrice, let g = item.priceGems {
                Button {
                    buy(.gems)
                } label: {
                    HStack(spacing: large ? 6 : 4) {
                        GemIcon(size: large ? 22 : 18)
                        Text("\(g)").monospacedDigit()
                    }
                }
                .buttonStyle(BulgeButtonStyle(kind: .blue, fullWidth: true, fontSize: large ? 20 : 16))
            }
            if !showcase.showBlestkiPrice && !showcase.showGemsPrice {
                Text(L("showcase.collect_later"))
                    .font(Theme.font(13, .bold))
                    .foregroundColor(Theme.inkSoft)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private func buy(_ c: PayCurrency) {
        if showcase.buy(item, currency: c) {
            SoundEngine.shared.play(.coin)
            Haptics.shared.success()
            onBought()
        } else if c == .gems {
            GemsFeedback.notEnoughGems(openShop: true)
        } else {
            Haptics.shared.warning()
            AppRouter.shared.showToast(L("showcase.not_enough_blestki"))
        }
    }
}

// MARK: - Outfits segment

struct OutfitsView: View {
    @ObservedObject private var showcase = Showcase.shared
    @ObservedObject private var economy = Economy.shared
    @State private var tab: OutfitsTab = .hero

    enum OutfitsTab: Hashable {
        case hero, mine, legends, sets, frames
        var title: String {
            switch self {
            case .hero: return L("showcase.hero")
            case .mine: return L("outfits.mine")
            case .legends: return L("showcase.legends")
            case .sets: return L("showcase.sets")
            case .frames: return L("showcase.frames")
            }
        }
    }

    private var hasHero: Bool {
        showcase.hero != nil || (showcase.dream.map { !$0.isOwned } ?? false)
    }

    private var tabs: [OutfitsTab] {
        var t: [OutfitsTab] = []
        if hasHero { t.append(.hero) }
        t.append(.mine)
        t.append(.legends)
        if !showcase.items(kind: .setRest).isEmpty { t.append(.sets) }
        if !(showcase.items(kind: .frame) + showcase.items(kind: .pedestal)).isEmpty { t.append(.frames) }
        return t
    }

    // Sections as tabs (legend of the week, mine, legends, sets, frames) with paged grids instead of one
    // long scrolling page.
    var body: some View {
        let list = tabs
        let current = list.contains(tab) ? tab : (list.first ?? .mine)
        VStack(spacing: 10) {
            HStack(spacing: 4) {
                ForEach(list, id: \.self) { t in
                    tabButton(t, on: t == current)
                }
            }
            .padding(4)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black.opacity(0.35)))
            GeometryReader { geo in
                switch current {
                case .hero:
                    // Build 76: a full-height painted stage instead of a small cream card over an empty area.
                    ShowcaseLegendTab(size: geo.size)
                case .mine:
                    MyOutfitsPaged(size: geo.size)
                case .legends:
                    ShowcasePagedGrid(items: showcase.items(kind: .skin), size: geo.size)
                case .sets:
                    ShowcasePagedGrid(items: showcase.items(kind: .setRest), size: geo.size)
                case .frames:
                    ShowcasePagedGrid(items: showcase.items(kind: .frame) + showcase.items(kind: .pedestal), size: geo.size)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 8)
        .onAppear { showcase.logView(placement: "collections") }
    }

    private func tabButton(_ t: OutfitsTab, on: Bool) -> some View {
        Button {
            Haptics.shared.selection()
            withAnimation(.easeInOut(duration: 0.2)) { tab = t }
        } label: {
            Text(t.title)
                .font(Theme.font(12, .heavy))
                .foregroundColor(on ? Theme.ink : Theme.textOnDarkSoft)
                .multilineTextAlignment(.center)
                .labelLines(t.title, minScale: 0.5)   // "Kıyafetlerim" shrinks, never splits mid-word
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, minHeight: 34)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(on ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.clear)))
        }
        .buttonStyle(.plain)
    }
}

/// Showcase items as pages of 3-column tiles with page dots (no endless scroll).
struct ShowcasePagedGrid: View {
    let items: [ShowcaseItem]
    let size: CGSize
    @State private var page = 0

    var body: some View {
        let spacing: CGFloat = 10
        let controlsH: CGFloat = 44
        let cols = size.width > 600 ? 5 : 3
        let areaH = max(140, size.height - controlsH)
        let rows = max(1, Int((areaH + spacing) / (132 + spacing)))
        let pages = items.collectionPages(of: cols * rows)
        let current = min(page, max(0, pages.count - 1))
        VStack(spacing: 6) {
            TabView(selection: Binding(get: { current }, set: { page = $0 })) {
                ForEach(Array(pages.enumerated()), id: \.offset) { idx, pageItems in
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: cols), spacing: spacing) {
                        ForEach(pageItems) { item in
                            ShowcaseTile(item: item)
                        }
                    }
                    .frame(width: size.width, height: areaH, alignment: .top)
                    .tag(idx)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: areaH)
            CollectionPageControl(page: Binding(get: { current }, set: { page = $0 }), count: pages.count)
                .frame(height: controlsH - 6)
        }
    }
}

/// "Legend of the week": live mini field, name, price, try-on, dream.
struct ShowcaseHeroCard: View {
    let item: ShowcaseItem
    @ObservedObject private var showcase = Showcase.shared

    private var skin: SkinDef? { SkinCatalog.skin(item.id) }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(L("showcase.hero"))
                    .font(Theme.font(13, .heavy))
                    .foregroundColor(Theme.accentDark)
                Spacer()
                Text(SkinText.rarity(item.rarity))
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(SkinText.rarityColor(item.rarity)))
            }
            HStack(spacing: 12) {
                if let skin {
                    // big skin on a set scene (the tile-field preview read as a board, Igor Dec 9)
                    ZStack {
                        if let bg = UIKitArt.image("card_bg_night") {
                            Image(uiImage: bg).resizable().aspectRatio(contentMode: .fill)
                        } else {
                            Theme.backgroundDeep
                        }
                        SkinBugView(skin: skin, species: Species(rawValue: skin.species) ?? .ant, spriteFallback: true)
                            .padding(12)
                    }
                    .frame(width: 130, height: 130)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(SkinText.rarityColor(item.rarity), lineWidth: 3))
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(SkinText.name(item))
                        .font(Theme.font(19, .heavy))
                        .foregroundColor(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if item.isOwned {
                        Label { Text(L("showcase.owned")) } icon: { PaintedGlyph(systemName: "checkmark.seal.fill") }
                            .font(Theme.font(13, .heavy))
                            .foregroundColor(Theme.greenDark)
                    } else {
                        HStack(spacing: 6) {
                            if showcase.canTryOn(item.id) {
                                Button(L("showcase.try_on")) { AppRouter.shared.startTryOn(skinId: item.id) }
                                    .buttonStyle(BulgeButtonStyle(kind: .gold, fontSize: 14))
                            }
                            DreamToggle(item: item)
                        }
                    }
                    Button(L("showcase.details")) { AppRouter.shared.push(.showcaseItem(item.id)) }
                        .font(Theme.font(13, .bold))
                        .foregroundColor(Theme.blueDark)
                }
            }
            if !item.isOwned {
                ShowcasePriceButtons(item: item) { AppRouter.shared.push(.skinReveal(item.id)) }
            }
        }
        .creamPanel(padding: 12)
        .overlay(RoundedRectangle(cornerRadius: Theme.panelCornerRadius).strokeBorder(Theme.goldFrameGradient, lineWidth: 3))
    }
}

struct DreamToggle: View {
    let item: ShowcaseItem
    @ObservedObject private var showcase = Showcase.shared

    var body: some View {
        let on = showcase.dream?.id == item.id
        return Button {
            Haptics.shared.selection()
            showcase.setDream(on ? nil : item.id)
        } label: {
            Label { Text(L(on ? "showcase.dream_on" : "showcase.dream_set")) } icon: { PaintedGlyph(systemName: "heart.fill").saturation(on ? 1 : 0).opacity(on ? 1 : 0.6) }
                .font(Theme.font(13, .heavy))
                .foregroundColor(on ? Theme.heart : Theme.inkSoft)
        }
        .buttonStyle(.plain)
    }
}

/// The Dream: blestki progress and ETA from the 7-day inflow.
struct DreamCard: View {
    let item: ShowcaseItem
    @ObservedObject private var showcase = Showcase.shared
    @ObservedObject private var economy = Economy.shared

    var body: some View {
        let price = item.priceBlestki ?? 0
        return HStack(spacing: 12) {
            // still: the hero above is the screen's one living bug (review round 13)
            SkinBugView(skin: SkinCatalog.skin(item.id), species: Species(rawValue: SkinCatalog.skin(item.id)?.species ?? "ant") ?? .ant,
                        idle: false, spriteFallback: true)
                .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 4) {
                Text(LF("showcase.dream_title", SkinText.name(item)))
                    .font(Theme.font(14, .heavy))
                    .foregroundColor(Theme.ink)
                if showcase.showBlestkiPrice && price > 0 {
                    HStack(spacing: 4) {
                        BlestkiIcon(size: 13)
                        KitProgressBar(value: Double(economy.blestki) / Double(price), fill: .purple, height: 16,
                                       label: "\(min(economy.blestki, price))/\(price)")
                    }
                    if let days = showcase.etaDays(item) {
                        Text(LF("showcase.eta_days", days))
                            .font(Theme.font(12, .bold))
                            .foregroundColor(Theme.inkSoft)
                    } else {
                        Text(L("showcase.dream_ready"))
                            .font(Theme.font(12, .heavy))
                            .foregroundColor(Theme.greenDark)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .creamPanel(padding: 12)
        .onTapGesture { AppRouter.shared.push(.showcaseItem(item.id)) }
    }
}

struct ShowcaseGrid: View {
    let title: String
    let items: [ShowcaseItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(Theme.font(18, .heavy))
                .foregroundColor(Theme.textOnDark)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(items) { item in
                    ShowcaseTile(item: item)
                }
            }
        }
    }
}

struct ShowcaseTile: View {
    let item: ShowcaseItem

    var body: some View {
        Button {
            SoundEngine.shared.play(.click)
            AppRouter.shared.push(.showcaseItem(item.id))
        } label: {
            VStack(spacing: 4) {
                ShowcaseItemIcon(item: item)
                    .frame(width: 64, height: 64)
                Text(SkinText.name(item))
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(Theme.ink)
                    .labelLines(SkinText.name(item), minScale: 0.5)
                    .multilineTextAlignment(.center)
                Text(SkinText.rarity(item.rarity))
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(SkinText.rarityColor(item.rarity))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 120)
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.creamGradient))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(SkinText.rarityColor(item.rarity), lineWidth: 2))
            .overlay(alignment: .topTrailing) {
                if item.isOwned {
                    TodayCheckBadge(size: 22)
                        .padding(4)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

/// Skin bug / frame / pedestal / set icon.
struct ShowcaseItemIcon: View {
    let item: ShowcaseItem

    var body: some View {
        switch item.kind {
        case .skin:
            let skin = SkinCatalog.skin(item.id)
            SkinBugView(skin: skin, species: Species(rawValue: skin?.species ?? "ant") ?? .ant, idle: false,
                        spriteFallback: true)
        case .frame:
            if let art = ShowcaseArt.frame(item.id) {
                KitImage(name: art.name)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 6).fill(Theme.creamDark)
                    LegendaryFrameOverlay(frameId: item.id)
                }
            }
        case .pedestal:
            PedestalShape(pedestalId: item.id)
        default:
            if UIKitArt.has("medal_crown") {
                KitImage(name: "medal_crown")
            } else {
                PaintedGlyph(systemName: "crown.fill")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundColor(Theme.gold)
            }
        }
    }
}

/// Owned skins by species, equip and "Listen".
struct MyOutfitsSection: View {
    @ObservedObject private var economy = Economy.shared
    @ObservedObject private var album = Album.shared

    var body: some View {
        let owned = economy.ownedSkinDefs
        VStack(alignment: .leading, spacing: 8) {
            Text(L("outfits.mine"))
                .font(Theme.font(18, .heavy))
                .foregroundColor(Theme.textOnDark)
            if owned.isEmpty {
                Text(L("outfits.none"))
                    .font(Theme.font(13, .semibold))
                    .foregroundColor(Theme.textOnDarkSoft)
            } else {
                // a wrapped grid of tiles (it used to be a thin sideways-scrolling strip)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 10) {
                    ForEach(owned) { skin in
                        OwnedSkinTile(skin: skin)
                    }
                }
            }
        }
    }
}

struct OwnedSkinTile: View {
    let skin: SkinDef
    @ObservedObject private var album = Album.shared
    @State private var playing = false

    private var species: Species { Species(rawValue: skin.species) ?? .ant }
    private var equipped: Bool { album.equippedSkin(for: skin.species)?.id == skin.id }

    var body: some View {
        VStack(spacing: 6) {
            SkinBugView(skin: skin, species: species, idle: false, spriteFallback: true)   // a grid: still bugs
                .frame(width: 70, height: 70)
            Text(skin.name)
                .font(Theme.font(12, .heavy))
                .foregroundColor(Theme.ink)
                .multilineTextAlignment(.center)
                .labelLines(skin.name, minScale: 0.5)   // "Peperkoeklieveheersbeestje" shrinks on one line
                .frame(width: 92)
            if equipped {
                Text(L("outfits.equipped"))
                    .font(Theme.font(12, .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundColor(Theme.greenDark)
            } else {
                Button {
                    if album.equipSkin(skin.id) {
                        SoundEngine.shared.play(.stamp)
                        Haptics.shared.success()
                    }
                } label: {
                    Text(L("outfits.equip"))
                        .labelLines(L("outfits.equip"), minScale: 0.7)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, -12)   // the style's 20 pt side padding is too wide for a tile
                }
                .buttonStyle(BulgeButtonStyle(kind: .green, fontSize: 12))
            }
            if skin.slots.sfx != nil {
                Button {
                    listen()
                } label: {
                    HStack(spacing: 3) {
                        if UIKitArt.has("ic_sound") {
                            KitImage(name: "ic_sound").frame(width: 16, height: 16)
                        } else {
                            PaintedGlyph(systemName: "speaker.wave.2.fill").font(.system(size: 11, weight: .bold))
                        }
                        Text(L("outfits.listen"))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .font(Theme.font(12, .bold))
                    .foregroundColor(Theme.blueDark)
                }
                .buttonStyle(.plain)
                .disabled(playing)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.creamGradient))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(equipped ? Theme.green : SkinText.rarityColor(skin.rarity), lineWidth: 2))
    }

    /// 5 bites of the skin's sound, 90 ms apart.
    private func listen() {
        playing = true
        for i in 0..<5 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.09 * Double(i)) {
                SoundEngine.shared.playSkinCrunch(sfx: skin.slots.sfx, step: i)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { playing = false }
    }
}

// MARK: - Item detail

struct ShowcaseItemView: View {
    let itemId: String
    let onClose: () -> Void
    @ObservedObject private var showcase = Showcase.shared

    var body: some View {
        VStack(spacing: 10) {
            ScreenHeader(title: showcase.item(itemId).map { SkinText.name($0) } ?? "", onBack: onClose)
                .padding(.horizontal, 16)
            if let item = showcase.item(itemId) {
                CollectionsFit {
                    ShowcaseItemBody(item: item, onClose: onClose)
                        .padding(16)
                }
            } else {
                Spacer()
                Text(L("showcase.unavailable"))
                    .font(Theme.bodyFont)
                    .foregroundColor(Theme.textOnDarkSoft)
                Spacer()
            }
        }
        // Fills the screen: a card that fits without scrolling left the view shorter than the screen, and the
        // background then ended with black bands above and below it (round 14 phone screenshots).
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .museumBackground("bg_collections")
        .onAppear { showcase.logView(placement: "item") }
    }
}

struct ShowcaseItemBody: View {
    let item: ShowcaseItem
    let onClose: () -> Void
    @ObservedObject private var showcase = Showcase.shared

    private var skin: SkinDef? { item.kind == .skin ? SkinCatalog.skin(item.id) : nil }

    var body: some View {
        VStack(spacing: 14) {
            preview
            Text(SkinText.rarity(item.rarity))
                .font(Theme.font(14, .heavy))
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(Capsule().fill(SkinText.rarityColor(item.rarity)))
            if let skin {
                SkinSlotsList(skin: skin)
            }
            if item.isOwned {
                Label { Text(L("showcase.owned")) } icon: { PaintedGlyph(systemName: "checkmark.seal.fill") }
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.greenDark)
            } else {
                ShowcasePriceButtons(item: item) {
                    AppRouter.shared.replace(.showcaseItem(item.id), with: .skinReveal(item.id))
                }
                HStack(spacing: 12) {
                    if item.kind == .skin && showcase.canTryOn(item.id) {
                        PrimaryButton(L("showcase.try_on"), systemImage: "tshirt.fill", kind: .gold, fullWidth: true, fontSize: 16) {
                            AppRouter.shared.startTryOn(skinId: item.id)
                        }
                    }
                    DreamToggle(item: item)
                }
                if showcase.isArchived(item, now: Date()) {
                    Text(L("showcase.archived"))
                        .font(Theme.captionFont)
                        .foregroundColor(Theme.inkSoft)
                }
            }
            Text(L("showcase.honesty"))
                .font(Theme.font(12, .semibold))
                .foregroundColor(Theme.inkSoft)
                .multilineTextAlignment(.center)
        }
        .creamPanel()
    }

    @ViewBuilder private var preview: some View {
        if let skin {
            SkinPreviewField(skin: skin)
                .frame(width: 220, height: 220)
                .background(RoundedRectangle(cornerRadius: 16).fill(Theme.backgroundDeep))
        } else {
            ShowcaseItemIcon(item: item)
                .frame(width: 140, height: 140)
        }
    }
}

/// What the skin changes, slot by slot (only the slots it has).
struct SkinSlotsList: View {
    let skin: SkinDef

    var body: some View {
        // The same painted medals as on the reveal screen (round 15: this list showed four SF Symbols on a
        // screen that sells a 900-gem outfit).
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
            ForEach(ShowcasePerk.all(for: skin)) { p in
                HStack(spacing: 5) {
                    if UIKitArt.has(p.art) {
                        KitImage(name: p.art).frame(width: 20, height: 20)
                    } else {
                        KitStar(kind: .gold, size: 16)
                    }
                    Text(L(p.key))
                        .font(Theme.font(13, .bold))
                        .foregroundColor(Theme.ink)
                        .labelLines(L(p.key), 2, minScale: 0.92)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

// MARK: - Reveal

/// The presentation after a purchase / gift (doc 10 4.8.5; redone Dec 11, owner: "dark screen, flat cone, no drama").
/// ~3 s, a tap anywhere jumps to the final state:
/// curtains closed with a pulsing light seam (drumroll) -> they open on a dimmed museum hall, a rarity sunburst
/// starts turning -> white flash, the bug pops onto its cushion with an overshoot + squash, a rarity ring and 12 gold
/// glints burst out -> the name ribbon slides in -> the rarity badge stamps in -> what the skin gives (live preview,
/// slot chips, set) + "Take into squad" / "Later". Then the bug bobs and now and then strikes its happy pose.
/// Repeating animations (seam, sunburst, bob, happy pose) stop off screen, in the background and while
/// `decorPaused`; Reduce Motion: a plain fade to the final state.
struct SkinRevealView: View {
    let itemId: String
    let onClose: () -> Void

    /// 0 curtains closed, 1 curtains open, 2 bug in, 3 name ribbon, 4 badge, 5 info + buttons (final).
    @State private var stage = 0
    @State private var start = Date()
    @State private var gen = 0
    @State private var finished = false
    @State private var flash: Double = 0
    @State private var bugScale: CGFloat = 0.2
    @State private var squash = false
    @State private var burstOut = false
    @State private var badgeIn = false
    @State private var seamPulse = false
    @State private var spin = false
    @State private var bob = false
    @State private var happy = false
    @State private var happyLoop = false
    @State private var onScreen = false
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.scenePhase) private var scenePhase

    private var item: ShowcaseItem? { Showcase.shared.item(itemId) }
    private var skin: SkinDef? { SkinCatalog.skin(itemId) }
    private var species: Species { Species(rawValue: skin?.species ?? "ant") ?? .ant }
    private var rarity: SkinRarity { item?.rarity ?? skin?.rarity ?? .epic }
    private var tint: Color { SkinText.rarityColor(rarity) }
    private var title: String { skin?.name ?? item.map { SkinText.name($0) } ?? "" }
    private var idleOn: Bool { onScreen && !reduceMotion && !decorPaused && scenePhase == .active }

    /// Painted sprite id with a "happy" pose (only skins with their own art: a tinted species sprite would not match).
    private var happySpriteId: String? {
        guard let skin, let id = BugSprites.id(species: species, skin: skin), BugSprites.has(id, pose: "happy") else { return nil }
        return id
    }

    private var canEquip: Bool {
        guard let skin else { return false }
        return Economy.shared.ownsSkin(skin.id) && Album.shared.equippedSkin(for: skin.species)?.id != skin.id
    }

    var body: some View {
        ZStack {
            SkinRevealBackdrop(tint: tint, lit: stage >= 1)
            if !reduceMotion {
                SkinRevealCurtains(open: stage >= 1)
            }
            GeometryReader { geo in
                content(size: geo.size)
            }
            .opacity(reduceMotion ? (shown ? 1 : 0) : 1)
            if stage == 0 && !reduceMotion {
                seam
                    .transition(.opacity)
            }
            Color.white
                .opacity(flash)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard !finished else { return }
            complete(skipped: true)
        }
        .onAppear {
            onScreen = true
            if stage == 0 && !finished { run() } else { updateLoops(); scheduleHappy() }
        }
        .onDisappear {
            onScreen = false
            updateLoops()
        }
        .onChange(of: idleOn) { _ in
            updateLoops()
            scheduleHappy()
        }
        // Round 14 (QA S3): the sequence runs on `asyncAfter` steps. Left for the background half-way, they all
        // fired at once on return (drumroll, whoosh, sparkle and stamp together, a row of haptics) and the screen
        // could sit on a half-open stage. Going to the background now jumps straight to the final state, quietly:
        // the item was granted before this screen opened, only the show is cut short.
        .onChange(of: scenePhase) { phase in
            if phase == .background, !finished { complete(skipped: true, quiet: true) }
        }
    }

    // MARK: Layout

    @ViewBuilder private func content(size: CGSize) -> some View {
        let W = size.width
        let H = size.height
        let s = min(1.35, max(0.82, min(W / 390, H / 780)))
        let colW = min(W - 32, 540 * s)
        let compact = H < 700
        let perkRows = skin.map { (ShowcasePerk.all(for: $0).count + 1) / 2 } ?? 0
        let hasSet = setName != nil
        let ribbonW = min(colW, H * 0.12 * 768 / 234)
        let ribbonH = ribbonW * 234 / 768
        // rough heights of everything under the bug (over-estimated), the bug takes what is left
        let chipsH: CGFloat = CGFloat(perkRows) * 26 * s
        let previewH: CGFloat = compact ? 0 : 80 * s
        let setH: CGFloat = hasSet ? 26 * s : 0
        let infoH: CGFloat = skin == nil ? 0 : 40 * s + max(chipsH, previewH) + setH + 30
        let buttonsH: CGFloat = 116 * s
        let fixed: CGFloat = ribbonH + 44 * s + infoH + buttonsH + 40 * s + 30
        let fit: CGFloat = (H - fixed) / 1.2
        let bug: CGFloat = max(110, min(fit, W * 0.62, 320))
        VStack(spacing: 8 * s) {
            Spacer(minLength: 4)
            hero(bug: bug)
            SkinRevealNameRibbon(title: title, width: ribbonW)
                .scaleEffect(stage >= 3 ? 1 : 0.5)
                .offset(y: stage >= 3 ? 0 : 50)
                .opacity(stage >= 3 ? 1 : 0)
            SkinRevealRarityBadge(rarity: rarity, scale: s)
                .scaleEffect(badgeIn ? 1 : 2.6)
                .rotationEffect(.degrees(badgeIn ? 0 : -12))
                .opacity(stage >= 4 ? 1 : 0)
            info(width: colW, s: s, compact: compact)
                .opacity(stage >= 5 ? 1 : 0)
                .offset(y: stage >= 5 ? 0 : 24)
            Spacer(minLength: 8)
            buttons(width: colW, s: s)
                .opacity(stage >= 5 ? 1 : 0)
                .offset(y: stage >= 5 ? 0 : 30)
                .allowsHitTesting(stage >= 5)
                .padding(.bottom, 16)
        }
        .frame(width: W, height: H)
    }

    /// Sunburst, glow, burst ring, cushion, the bug, gold glints.
    private func hero(bug: CGFloat) -> some View {
        let cushionW = bug * 1.05
        let cushionH = cushionW * 272 / 348
        return ZStack {
            if UIKitArt.has("ui_sunburst") {
                SoftGlow()
                    .colorMultiply(tint)
                    .frame(width: bug * 2.2, height: bug * 2.2)
                    .blendMode(.screen)
                    .opacity(stage >= 1 ? 0.6 : 0)
                    .scaleEffect(stage >= 2 ? 1 : 0.6)
            }
            Circle()
                .fill(RadialGradient(colors: [tint.opacity(0.75), Theme.goldLight.opacity(0.25), .clear],
                                     center: .center, startRadius: 0, endRadius: bug * 0.75))
                .frame(width: bug * 1.5, height: bug * 1.5)
                .scaleEffect(bob ? 1.08 : 0.94)
                .animation(bob ? Animation.easeInOut(duration: 1.6).repeatForever(autoreverses: true) : Animation.easeOut(duration: 0.2), value: bob)
                .opacity(stage >= 2 ? 1 : 0)
            if stage >= 2 {
                Circle()
                    .strokeBorder(LinearGradient(colors: [Theme.goldLight, tint], startPoint: .top, endPoint: .bottom),
                                  lineWidth: 8)
                    .frame(width: bug * 1.1, height: bug * 1.1)
                    .scaleEffect(burstOut ? 2 : 0.4)
                    .opacity(burstOut ? 0 : 1)
                    .allowsHitTesting(false)
            }
            if UIKitArt.has("sc_cushion") {
                KitImage(name: "sc_cushion")
                    .frame(width: cushionW, height: cushionH)
                    .offset(y: bug * 0.34 + cushionH * 0.2)
                    .opacity(stage >= 1 ? 1 : 0)
            }
            bugView(bug: bug)
                .offset(y: -bug * 0.04)
            if stage >= 2 {
                SkinRevealGlints(out: burstOut, radius: bug * 0.95)
            }
        }
        .frame(width: bug * 1.6, height: bug * 1.2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
    }

    private func bugView(bug: CGFloat) -> some View {
        ZStack {
            if let skin {
                SkinBugView(skin: skin, species: species, spriteFallback: true)
                    .opacity(happy ? 0 : 1)
                if let id = happySpriteId, let img = BugSprites.image(id, pose: "happy") {
                    img.resizable().scaledToFit()
                        .padding(bug * 0.06)
                        .opacity(happy ? 1 : 0)
                }
            } else if let item {
                ShowcaseItemIcon(item: item)
                    .padding(bug * 0.08)
            }
        }
        .frame(width: bug, height: bug)
        .shadow(color: tint.opacity(0.8), radius: 16)
        .scaleEffect(x: squash ? 1.14 : 1, y: squash ? 0.86 : 1, anchor: .bottom)
        .scaleEffect(bugScale)
        .offset(y: happy ? -bug * 0.06 : 0)
        .offset(y: bob ? -7 : 0)
        .animation(bob ? Animation.easeInOut(duration: 1.6).repeatForever(autoreverses: true) : Animation.easeOut(duration: 0.2), value: bob)
        .opacity(stage >= 2 ? 1 : 0)
    }

    private var setName: String? {
        guard let id = skin?.setId, let set = SkinCatalog.sets.first(where: { $0.id == id }) else { return nil }
        return CoreLocale.text(set.nameKey, fallback: set.id)
    }

    /// What the skin really gives: its live run/bite/trail preview, one chip per slot it changes, its set.
    @ViewBuilder private func info(width: CGFloat, s: CGFloat, compact: Bool) -> some View {
        if let skin {
            let perks = ShowcasePerk.all(for: skin)
            let chipFont = max(13, 13.5 * s)
            VStack(alignment: .leading, spacing: 6 * s) {
                Text(L("reveal.gives"))
                    .font(Theme.heading(max(15, 17 * s)))
                    .foregroundColor(Theme.goldLight)
                    .shadow(color: .black.opacity(0.5), radius: 0, y: 1)
                    .labelLines(L("reveal.gives"), 1, minScale: 0.85)
                HStack(alignment: .center, spacing: 10 * s) {
                    if !compact {
                        Group {
                            if stage >= 5 {
                                SkinPreviewField(skin: skin)
                            } else {
                                Color.clear
                            }
                        }
                        .frame(width: 64 * s, height: 64 * s)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.backgroundDeep))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    // Two columns of a width computed from the panel: the flexible grid got only about half of
                    // the free width next to the preview, and one-word perks ("Анимация", "Animation") were cut
                    // inside the word (round 15 phone shots, ru and de).
                    let gridW = width - 40 - (compact ? 0 : 74 * s)
                    let col = max(60, (gridW - 6) / 2)
                    let rows = stride(from: 0, to: perks.count, by: 2).map { Array(perks[$0..<min($0 + 2, perks.count)]) }
                    VStack(alignment: .leading, spacing: 5 * s) {
                        ForEach(rows, id: \.first?.id) { row in
                            HStack(alignment: .center, spacing: 6) {
                                ForEach(row) { p in
                                    HStack(spacing: 4) {
                                        if UIKitArt.has(p.art) {
                                            KitImage(name: p.art).frame(width: 18 * s, height: 18 * s)
                                        } else {
                                            KitStar(kind: .gold, size: 15 * s)
                                        }
                                        Text(L(p.key))
                                            .font(Theme.font(chipFont, .heavy))
                                            .foregroundColor(.white)
                                            .shadow(color: .black.opacity(0.4), radius: 0, y: 1)
                                            .labelLines(L(p.key), 2, minScale: 0.92)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    .frame(width: col, alignment: .leading)
                                }
                            }
                        }
                    }
                }
                if let setName {
                    HStack(spacing: 6) {
                        if UIKitArt.has("medal_stars") {
                            KitImage(name: "medal_stars").frame(width: 20 * s, height: 20 * s)
                        }
                        Text(LF("reveal.set", setName))
                            .font(Theme.font(chipFont, .heavy))
                            .foregroundColor(Theme.goldLight)
                            .labelLines(LF("reveal.set", setName), 2, minScale: 0.92)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .colorPanel("panel_purple", padding: 8)
            .frame(width: width)
        }
    }

    private func buttons(width: CGFloat, s: CGFloat) -> some View {
        VStack(spacing: 6 * s) {
            if canEquip, let skin {
                PrimaryButton(L("outfits.equip"), systemImage: "tshirt.fill", kind: .green, fullWidth: true, fontSize: 22 * s) {
                    Album.shared.equipSkin(skin.id)
                    onClose()
                }
                Button {
                    SoundEngine.shared.play(.click)
                    onClose()
                } label: {
                    Text(L("common.later"))
                        .font(Theme.font(max(15, 17 * s), .heavy))
                        .foregroundColor(Theme.textOnDarkSoft)
                        .labelLines(L("common.later"), 1, minScale: 0.85)
                        .frame(maxWidth: .infinity, minHeight: 40 * s)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                PrimaryButton(L("common.great"), kind: .gold, fullWidth: true, fontSize: 22 * s, action: onClose)
            }
        }
        .frame(width: min(width, 420 * s))
    }

    /// Light seam between the closed curtains, pulsing during the drumroll.
    private var seam: some View {
        ZStack {
            RadialGradient(colors: [tint.opacity(0.85), Theme.goldLight.opacity(0.25), .clear],
                           center: .center, startRadius: 0, endRadius: 170)
                .frame(width: 340, height: 340)
                .scaleEffect(seamPulse ? 1.2 : 0.8)
                .opacity(seamPulse ? 1 : 0.55)
            Capsule()
                .fill(LinearGradient(colors: [.clear, Theme.goldLight, .white, Theme.goldLight, .clear],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: seamPulse ? 12 : 4)
                .padding(.vertical, 40)
        }
        .animation(Animation.easeInOut(duration: 0.28).repeatForever(autoreverses: true), value: seamPulse)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Sequence

    private func run() {
        start = Date()
        if SnapshotMode.isActive {
            // Screenshot tests: the final frame at once (the sequence runs on timers a capture does not wait for).
            stage = 5
            bugScale = 1
            badgeIn = true
            burstOut = true
            finished = true
            gen += 1
            return
        }
        if reduceMotion {
            stage = 5
            bugScale = 1
            badgeIn = true
            burstOut = true
            withAnimation(.easeIn(duration: 0.35)) { shown = true }
            complete(skipped: false)
            return
        }
        let g = gen
        SoundEngine.shared.play(.drumroll)
        Haptics.shared.light()
        DispatchQueue.main.async { if stage == 0 { seamPulse = true } }
        step(0.85, g) {
            SoundEngine.shared.play(.whoosh)
            Haptics.shared.medium()
            withAnimation(.easeInOut(duration: 0.55)) { stage = 1 }
            updateLoops()
        }
        step(1.25, g) { pop() }
        step(1.95, g) {
            SoundEngine.shared.play(.whoosh, volume: 0.6)
            withAnimation(.spring(response: 0.45, dampingFraction: 0.68)) { stage = 3 }
        }
        step(2.45, g) {
            SoundEngine.shared.play(.stamp)
            Haptics.shared.play(.stamp)
            withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) {
                stage = 4
                badgeIn = true
            }
        }
        step(2.95, g) { complete(skipped: false) }
    }

    /// Runs `action` after `delay` unless the reveal was skipped / finished meanwhile.
    private func step(_ delay: Double, _ g: Int, _ action: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard g == gen, !finished else { return }
            action()
        }
    }

    /// Flash, the bug pops in (overshoot, then a squash on landing), ring + glints burst out.
    private func pop() {
        stage = 2
        SoundEngine.shared.play(.sparkle)
        Haptics.shared.heavy()
        withAnimation(.easeOut(duration: 0.07)) { flash = 0.85 }
        withAnimation(.spring(response: 0.38, dampingFraction: 0.5)) { bugScale = 1 }
        // next run loop, so the ring and the glints start gathered in the middle
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.8)) { burstOut = true }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            withAnimation(.easeOut(duration: 0.45)) { flash = 0 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) {
            guard !finished else { return }
            withAnimation(.easeOut(duration: 0.09)) { squash = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.4)) { squash = false }
            }
        }
    }

    /// Final state (end of the sequence, or a tap that skips to it). `quiet`: the app is leaving for the
    /// background, so the final state is set at once with no fanfare and no haptics.
    private func complete(skipped: Bool, quiet: Bool = false) {
        guard !finished else { return }
        finished = true
        gen += 1
        if quiet {
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) {
                stage = 5
                bugScale = 1
                squash = false
                badgeIn = true
                burstOut = true
                flash = 0
                seamPulse = false
            }
        } else if skipped {
            withAnimation(.easeOut(duration: 0.25)) {
                stage = 5
                bugScale = 1
                squash = false
                badgeIn = true
                burstOut = true
                flash = 0
            }
        } else if !reduceMotion {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { stage = 5 }
        }
        if !quiet {
            SoundEngine.shared.play(.fanfare)
            Haptics.shared.success()
        }
        updateLoops()
        scheduleHappy()
        let ms = Int(Date().timeIntervalSince(start) * 1000)
        Analytics.log(.revealSeen(item: itemId, rarity: rarity.rawValue, skipped: skipped, durationMs: ms))
    }

    /// Sunburst turn + idle bob run only while visible, active and not throttled.
    private func updateLoops() {
        let wantSpin = idleOn && stage >= 1
        if spin != wantSpin { spin = wantSpin }
        let wantBob = idleOn && finished
        if bob != wantBob { bob = wantBob }
    }

    /// Every ~5 s the bug hops into its painted happy pose for a moment (one pending call at a time).
    private func scheduleHappy() {
        guard !happyLoop, finished, idleOn, happySpriteId != nil else { return }
        happyLoop = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { happyTick() }
    }

    private func happyTick() {
        guard idleOn, finished else {
            happyLoop = false
            if happy { happy = false }
            return
        }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { happy = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { happy = false }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { happyTick() }
    }
}
