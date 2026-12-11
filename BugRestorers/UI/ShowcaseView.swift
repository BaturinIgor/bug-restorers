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
//  - SkinRevealView: the presentation after a purchase (<= 5 s, drumroll, curtain, spotlight, skip from 1.5 s).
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
                        Label(L("showcase.owned"), systemImage: "checkmark.seal.fill")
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
            Label(L(on ? "showcase.dream_on" : "showcase.dream_set"), systemImage: on ? "heart.fill" : "heart")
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
            SkinBugView(skin: SkinCatalog.skin(item.id), species: Species(rawValue: SkinCatalog.skin(item.id)?.species ?? "ant") ?? .ant, spriteFallback: true)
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
                Image(systemName: "crown.fill")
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
            SkinBugView(skin: skin, species: species, spriteFallback: true)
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
                            Image(systemName: "speaker.wave.2.fill").font(.system(size: 11, weight: .bold))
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
                Label(L("showcase.owned"), systemImage: "checkmark.seal.fill")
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

    private var rows: [(String, String)] {
        var out: [(String, String)] = [("paintbrush.fill", "skin.slot.look")]
        if skin.slots.run != nil { out.append(("figure.run", "skin.slot.run")) }
        if skin.slots.bite != nil { out.append(("mouth.fill", "skin.slot.bite")) }
        if skin.slots.trail != nil { out.append(("scribble.variable", "skin.slot.trail")) }
        if skin.slots.sfx != nil { out.append(("music.note", "skin.slot.sfx")) }
        if skin.slots.feast != nil { out.append(("sparkles", "skin.slot.feast")) }
        if skin.slots.idle != nil { out.append(("zzz", "skin.slot.idle")) }
        return out
    }

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
            ForEach(rows, id: \.1) { row in
                Label(L(row.1), systemImage: row.0)
                    .font(Theme.font(13, .bold))
                    .foregroundColor(Theme.ink)
            }
        }
    }
}

// MARK: - Reveal

/// The presentation after a purchase / gift (doc 10 4.8.5): <= 5 s, drumroll, curtain, spotlight, the item
/// spins in, its name; tap to skip from 1.5 s. Reduce Motion: a fade.
struct SkinRevealView: View {
    let itemId: String
    let onClose: () -> Void
    @State private var phase = 0
    @State private var start = Date()
    @State private var canSkip = false
    @State private var burst = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var item: ShowcaseItem? { Showcase.shared.item(itemId) }
    private var skin: SkinDef? { SkinCatalog.skin(itemId) }

    var body: some View {
        ZStack {
            Theme.backgroundDeep.ignoresSafeArea()
            Spotlight()
                .opacity(phase >= 1 ? 1 : 0)
            VStack(spacing: 18) {
                Spacer()
                ZStack {
                    if let skin {
                        SkinBugView(skin: skin, species: Species(rawValue: skin.species) ?? .ant, spriteFallback: true)
                            .frame(width: 200, height: 200)
                    } else if let item {
                        ShowcaseItemIcon(item: item)
                            .frame(width: 180, height: 180)
                    }
                }
                .rotation3DEffect(.degrees(phase >= 2 || reduceMotion ? 0 : 540), axis: (x: 0, y: 1, z: 0))
                .scaleEffect(phase >= 2 ? 1 : 0.3)
                .opacity(phase >= 2 ? 1 : 0)
                .overlay(SparkBurst(trigger: burst, count: 40, color: Theme.goldLight, speed: 260, confetti: true))
                VStack(spacing: 6) {
                    Text(skin?.name ?? item.map { SkinText.name($0) } ?? "")
                        .font(Theme.heading(28))
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundColor(Theme.goldLight)
                        .multilineTextAlignment(.center)
                    if let item {
                        Text(SkinText.rarity(item.rarity))
                            .font(Theme.font(16, .heavy))
                            .foregroundColor(SkinText.rarityColor(item.rarity))
                    }
                }
                .opacity(phase >= 3 ? 1 : 0)
                Spacer()
                buttons
                    .opacity(phase >= 3 ? 1 : 0)
                    .padding(.horizontal, 30)
                    .padding(.bottom, 30)
            }
            curtains
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard canSkip, phase < 3 else { return }
            finishReveal(skipped: true)
        }
        .onAppear(perform: run)
    }

    private var curtains: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                Rectangle().fill(LinearGradient(colors: [Theme.redDark, Theme.red], startPoint: .leading, endPoint: .trailing))
                    .offset(x: phase >= 1 ? -geo.size.width / 2 : 0)
                Rectangle().fill(LinearGradient(colors: [Theme.red, Theme.redDark], startPoint: .leading, endPoint: .trailing))
                    .offset(x: phase >= 1 ? geo.size.width / 2 : 0)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    @ViewBuilder private var buttons: some View {
        VStack(spacing: 10) {
            if let skin, Economy.shared.ownsSkin(skin.id), Album.shared.equippedSkin(for: skin.species)?.id != skin.id {
                PrimaryButton(L("outfits.equip"), systemImage: "tshirt.fill", kind: .green, fullWidth: true) {
                    Album.shared.equipSkin(skin.id)
                    onClose()
                }
            }
            Button(L("common.close"), action: onClose)
                .font(Theme.font(16, .bold))
                .foregroundColor(Theme.textOnDarkSoft)
        }
    }

    private func run() {
        start = Date()
        if reduceMotion {
            phase = 3
            SoundEngine.shared.play(.fanfare)
            return
        }
        SoundEngine.shared.play(.drumroll)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { canSkip = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            withAnimation(.easeInOut(duration: 0.8)) { phase = max(phase, 1) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            guard phase < 2 else { return }
            withAnimation(.spring(response: 0.9, dampingFraction: 0.7)) { phase = 2 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) {
            guard phase < 3 else { return }
            finishReveal(skipped: false)
        }
    }

    private func finishReveal(skipped: Bool) {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { phase = 3 }
        burst += 1
        SoundEngine.shared.play(.fanfare)
        Haptics.shared.play(.win)
        let ms = Int(Date().timeIntervalSince(start) * 1000)
        Analytics.log(.revealSeen(item: itemId, rarity: item?.rarity.rawValue ?? "", skipped: skipped, durationMs: ms))
    }
}
