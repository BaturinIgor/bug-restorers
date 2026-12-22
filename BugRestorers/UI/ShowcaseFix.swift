//
//  ShowcaseFix.swift
//  UI
//
//  Collections -> Outfits -> "Legend of the week" as a premium showcase (Igor, build 76: "cheap", the try-on
//  button read "Приме…", a big empty area under the card). The tab now fills its height without scrolling:
//  - a stage: painted night scene, rarity-tinted sunburst, spotlight cone, the bug on the velvet cushion
//    (sc_cushion), rarity ribbon, "new legend in" countdown, name on the title ribbon;
//  - what makes it special: the live run / bite / trail preview + the skin's slots as painted chips,
//    try-on, dream (heart) and details;
//  - the two prices as big painted buttons with an "or" medallion between them.
//

import SwiftUI

/// One "what makes it special" chip.
struct ShowcasePerk: Identifiable {
    let art: String
    let key: String
    var id: String { key }
}

/// "or" between two price buttons.
struct ShowcaseOrMedallion: View {
    var body: some View {
        Text(L("common.or"))
            .font(Theme.heading(13))
            .foregroundColor(Theme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background(Capsule().fill(Theme.goldGradient))
            .overlay(Capsule().strokeBorder(Theme.goldDark, lineWidth: 1.5))
            .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
            .padding(.bottom, 4)   // centred on the pill faces (their 3D lip is at the bottom)
            .accessibilityHidden(true)
    }
}

/// The whole "Legend of the week" tab for the available size.
struct ShowcaseLegendTab: View {
    let size: CGSize
    @ObservedObject private var showcase = Showcase.shared

    var body: some View {
        let dream = showcase.dream.flatMap { !$0.isOwned && $0.id != showcase.hero?.id ? $0 : nil }
        VStack(spacing: 10) {
            if let hero = showcase.hero {
                ShowcaseLegendStageCard(item: hero, height: size.height - (dream != nil && size.height > 470 ? 96 : 0))
                if let dream, size.height > 470 {
                    DreamCard(item: dream)
                        .frame(height: 86)
                }
            } else if let dream {
                Spacer(minLength: 0)
                DreamCard(item: dream)
                Spacer(minLength: 0)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
    }
}

/// Stage + specials + prices; `height` is the space it may take.
struct ShowcaseLegendStageCard: View {
    let item: ShowcaseItem
    let height: CGFloat
    @ObservedObject private var showcase = Showcase.shared

    private var skin: SkinDef? { SkinCatalog.skin(item.id) }

    var body: some View {
        let showPreview = height > 400
        VStack(spacing: 8) {
            ShowcaseLegendStage(item: item, skin: skin)
                .frame(maxHeight: .infinity)
                .padding(.bottom, 18)   // the name ribbon hangs over the stage's bottom edge
            specials(showPreview: showPreview, maxPerks: height > 400 ? 4 : 2)
            if item.isOwned {
                ownedPill
            } else {
                ShowcasePriceButtons(item: item, large: true) { AppRouter.shared.push(.skinReveal(item.id)) }
            }
        }
        .frame(height: max(260, height))
    }

    // MARK: What makes it special

    private func specials(showPreview: Bool, maxPerks: Int) -> some View {
        HStack(alignment: .center, spacing: 10) {
            if showPreview, let skin {
                SkinPreviewField(skin: skin)
                    .frame(width: 84, height: 84)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.backgroundDeep))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Theme.goldFrameGradient, lineWidth: 2.5))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 8) {
                if let skin {
                    perkChips(skin, limit: maxPerks)
                }
                actions
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .colorPanel("panel_purple", padding: 8)
    }

    private func perks(_ skin: SkinDef) -> [ShowcasePerk] {
        var out: [ShowcasePerk] = [ShowcasePerk(art: "medal_frame", key: "skin.slot.look")]
        if skin.slots.run != nil { out.append(ShowcasePerk(art: "medal_flag", key: "skin.slot.run")) }
        if skin.slots.bite != nil { out.append(ShowcasePerk(art: "medal_brush", key: "skin.slot.bite")) }
        if skin.slots.trail != nil { out.append(ShowcasePerk(art: "it_sparkle", key: "skin.slot.trail")) }
        if skin.slots.feast != nil { out.append(ShowcasePerk(art: "medal_stars", key: "skin.slot.feast")) }
        if skin.slots.sfx != nil { out.append(ShowcasePerk(art: "ic_music", key: "skin.slot.sfx")) }
        if skin.slots.idle != nil { out.append(ShowcasePerk(art: "medal_heart", key: "skin.slot.idle")) }
        return Array(out.prefix(4))
    }

    private func perkChips(_ skin: SkinDef, limit: Int) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)],
                  alignment: .leading, spacing: 5) {
            ForEach(Array(perks(skin).prefix(limit))) { p in
                HStack(spacing: 4) {
                    if UIKitArt.has(p.art) {
                        KitImage(name: p.art).frame(width: 18, height: 18)
                    } else {
                        KitStar(kind: .gold, size: 14)
                    }
                    Text(L(p.key))
                        .font(Theme.font(12, .heavy))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.4), radius: 0, y: 1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 8) {
            if !item.isOwned, showcase.canTryOn(item.id) {
                Button {
                    AppRouter.shared.startTryOn(skinId: item.id)
                } label: {
                    Text(L("showcase.try_on"))
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(BulgeButtonStyle(kind: .gold, fontSize: 15))
                .layoutPriority(1)
            }
            if !item.isOwned {
                dreamHeart
            }
            Spacer(minLength: 0)
            Button {
                SoundEngine.shared.play(.click)
                AppRouter.shared.push(.showcaseItem(item.id))
            } label: {
                // The word on one line where it fits; next to "try on" and the heart it does not in most
                // languages (it was cut inside the word: "Подробн-ее"), and then the round info button stands in.
                ViewThatFits(in: .horizontal) {
                    Text(L("showcase.details"))
                        .font(Theme.font(13, .heavy))
                        .foregroundColor(Theme.goldLight)
                        .underline()
                        .lineLimit(1)
                        .fixedSize()
                    KitImage(name: "ic_info")
                        .frame(width: 30, height: 30)
                        .frame(width: 42, height: 42)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L("showcase.details")))
        }
    }

    /// Dream toggle as a round painted heart (the labelled toggle did not fit next to try-on).
    private var dreamHeart: some View {
        let on = showcase.dream?.id == item.id
        return Button {
            Haptics.shared.selection()
            showcase.setDream(on ? nil : item.id)
        } label: {
            ZStack {
                Circle().fill(on ? Theme.heart.opacity(0.25) : Color.black.opacity(0.25))
                Circle().strokeBorder(on ? Theme.heart : Theme.goldLight.opacity(0.7), lineWidth: 2)
                if UIKitArt.has("it_heart") {
                    KitImage(name: "it_heart")
                        .frame(width: 24, height: 24)
                        .saturation(on ? 1 : 0)
                        .opacity(on ? 1 : 0.8)
                } else {
                    PaintedGlyph(systemName: on ? "heart.fill" : "heart")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(on ? Theme.heart : .white)
                }
            }
            .frame(width: 42, height: 42)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L(on ? "showcase.dream_on" : "showcase.dream_set")))
    }

    private var ownedPill: some View {
        HStack(spacing: 8) {
            if UIKitArt.has("ui_badge_check") {
                KitImage(name: "ui_badge_check").frame(width: 26, height: 26)
            }
            Text(L("showcase.owned"))
                .font(Theme.display(20))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, minHeight: 50)
        .background(Group {
            if UIKitArt.has("ui_btn_green") { PillArt(name: "ui_btn_green") } else { Capsule().fill(Theme.green) }
        })
    }
}

/// The painted stage: scene, sunburst, spotlight, cushion, bug, rarity ribbon, countdown, name ribbon.
struct ShowcaseLegendStage: View {
    let item: ShowcaseItem
    let skin: SkinDef?
    @ObservedObject private var showcase = Showcase.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var species: Species { Species(rawValue: skin?.species ?? "ant") ?? .ant }
    private var tint: Color { SkinText.rarityColor(item.rarity) }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let bug = min(h * 0.55, w * 0.6)
            let cushionW = min(w * 0.5, bug * 1.1)
            ZStack {
                scene
                    .frame(width: w, height: h)
                    .clipped()
                // rarity glow behind the bug (round, so it no longer turns: the 40 s spin of the old sunburst was
                // invisible on SoftGlow and only kept a loop running)
                if UIKitArt.has("ui_sunburst") {
                    SoftGlow()
                        .colorMultiply(tint.opacity(0.9))
                        .frame(width: bug * 1.7, height: bug * 1.7)
                        .opacity(0.45)
                        .position(x: w / 2, y: h * 0.5)
                        .blendMode(.screen)
                }
                spotlight(w: w, h: h)
                if UIKitArt.has("decor_rope"), w > 300 {
                    KitImage(name: "decor_rope")
                        .frame(width: h * 0.34, height: h * 0.26)
                        .position(x: h * 0.17 + 6, y: h - h * 0.13 - 4)
                    KitImage(name: "decor_rope")
                        .frame(width: h * 0.34, height: h * 0.26)
                        .scaleEffect(x: -1, y: 1)
                        .position(x: w - h * 0.17 - 6, y: h - h * 0.13 - 4)
                }
                if UIKitArt.has("sc_cushion") {
                    KitImage(name: "sc_cushion")
                        .frame(width: cushionW, height: cushionW * 272 / 348)
                        .position(x: w / 2, y: h - cushionW * 272 / 348 / 2 - 4)
                }
                // the bug stands on the cushion top (~30% down the cushion art)
                SkinBugView(skin: skin, species: species, spriteFallback: true)
                    .frame(width: bug, height: bug)
                    .shadow(color: tint.opacity(0.7), radius: 14)
                    .position(x: w / 2, y: h - cushionW * 272 / 348 * 0.78 - bug * 0.36)
            }
            .frame(width: w, height: h)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Theme.goldFrameGradient, lineWidth: 4))
            .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous)
                .strokeBorder(tint.opacity(0.8), lineWidth: 1.5).padding(4))
            .overlay(alignment: .topLeading) { rarityRibbon.padding(10) }
            .overlay(alignment: .topTrailing) { countdown.padding(10) }
            .overlay(alignment: .bottom) {
                KitRibbon(title: SkinText.name(item), fontSize: 21)
                    .offset(y: 22)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            SoundEngine.shared.play(.click)
            AppRouter.shared.push(.showcaseItem(item.id))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder private var scene: some View {
        if let bg = UIKitArt.image("card_bg_night") {
            Image(uiImage: bg).resizable().aspectRatio(contentMode: .fill)
                .overlay(LinearGradient(colors: [Color.black.opacity(0.45), .clear, Color.black.opacity(0.35)],
                                        startPoint: .top, endPoint: .bottom))
        } else {
            LinearGradient(colors: [Theme.backgroundDeep, Theme.backgroundLift], startPoint: .top, endPoint: .bottom)
        }
    }

    /// Soft cone of light from the top onto the cushion.
    private func spotlight(w: CGFloat, h: CGFloat) -> some View {
        Path { p in
            p.move(to: CGPoint(x: w * 0.42, y: 0))
            p.addLine(to: CGPoint(x: w * 0.58, y: 0))
            p.addLine(to: CGPoint(x: w * 0.82, y: h))
            p.addLine(to: CGPoint(x: w * 0.18, y: h))
            p.closeSubpath()
        }
        .fill(LinearGradient(colors: [Color.white.opacity(0.32), Theme.goldLight.opacity(0.12), .clear],
                             startPoint: .top, endPoint: .bottom))
        .blendMode(.screen)
        .allowsHitTesting(false)
    }

    private var rarityRibbon: some View {
        HStack(spacing: 5) {
            KitStar(kind: .gold, size: 18)
            Text(SkinText.rarity(item.rarity))
                .font(Theme.heading(15))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.5), radius: 0, y: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.leading, 8)
        .padding(.trailing, 12)
        .padding(.vertical, 5)
        .background(Capsule().fill(LinearGradient(colors: [tint.opacity(0.95), tint.opacity(0.7)],
                                                   startPoint: .top, endPoint: .bottom)))
        .overlay(Capsule().strokeBorder(Theme.goldLight, lineWidth: 1.5))
        .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
    }

    @ViewBuilder private var countdown: some View {
        if let end = showcase.heroEndsAt {
            TimelineView(.periodic(from: Date(), by: 30)) { tl in
                HStack(spacing: 5) {
                    if UIKitArt.has("ui_badge_clock") {
                        KitImage(name: "ui_badge_clock").frame(width: 22, height: 22)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(L("showcase.hero_ends"))
                            .font(Theme.font(12, .heavy))
                            .foregroundColor(Theme.textOnDarkSoft)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(TimeFormat.short(Int(end.timeIntervalSince(tl.date))))
                            .font(Theme.display(15))
                            .foregroundColor(Theme.goldLight)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.black.opacity(0.55)))
                .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.8), lineWidth: 1.2))
                .frame(maxWidth: 150, alignment: .trailing)
            }
        }
    }
}

/// "My outfits" as pages of tiles with page dots (no scroll when many skins are owned).
struct MyOutfitsPaged: View {
    let size: CGSize
    @ObservedObject private var economy = Economy.shared
    @ObservedObject private var album = Album.shared
    @State private var page = 0

    var body: some View {
        let owned = economy.ownedSkinDefs
        if owned.isEmpty {
            VStack(spacing: 12) {
                SkinBugView(skin: nil, species: .ant, spriteFallback: true)
                    .frame(width: 110, height: 110)
                Text(L("outfits.none"))
                    .font(Theme.font(15, .heavy))
                    .foregroundColor(Theme.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .kitPanel(.small)
            .frame(width: size.width, height: size.height)
        } else {
            let spacing: CGFloat = 10
            let controlsH: CGFloat = 40
            let cols = size.width > 600 ? 5 : 3
            let areaH = max(180, size.height - controlsH)
            let rows = max(1, Int((areaH + spacing) / (206 + spacing)))
            let pages = owned.collectionPages(of: cols * rows)
            let current = min(page, max(0, pages.count - 1))
            VStack(spacing: 4) {
                TabView(selection: Binding(get: { current }, set: { page = $0 })) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { idx, pageSkins in
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: cols),
                                  spacing: spacing) {
                            ForEach(pageSkins) { skin in
                                OwnedSkinTile(skin: skin)
                            }
                        }
                        .frame(width: size.width, height: areaH, alignment: .top)
                        .tag(idx)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(height: areaH)
                if pages.count > 1 {
                    CollectionPageControl(page: Binding(get: { current }, set: { page = $0 }), count: pages.count)
                        .frame(height: controlsH - 4)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .top)
        }
    }
}

// MARK: - Skin reveal pieces (Igor, Dec 11: the reveal was a dark screen with a flat cone, "no drama")

extension ShowcasePerk {
    /// Every slot the skin really changes, as painted chips (look first).
    static func all(for skin: SkinDef) -> [ShowcasePerk] {
        var out: [ShowcasePerk] = [ShowcasePerk(art: "medal_frame", key: "skin.slot.look")]
        if skin.slots.run != nil { out.append(ShowcasePerk(art: "medal_flag", key: "skin.slot.run")) }
        if skin.slots.bite != nil { out.append(ShowcasePerk(art: "medal_brush", key: "skin.slot.bite")) }
        if skin.slots.trail != nil { out.append(ShowcasePerk(art: "it_sparkle", key: "skin.slot.trail")) }
        if skin.slots.feast != nil { out.append(ShowcasePerk(art: "medal_stars", key: "skin.slot.feast")) }
        if skin.slots.sfx != nil { out.append(ShowcasePerk(art: "ic_music", key: "skin.slot.sfx")) }
        if skin.slots.idle != nil { out.append(ShowcasePerk(art: "medal_heart", key: "skin.slot.idle")) }
        return out
    }
}

/// Painted museum hall, dimmed, with a rarity-tinted glow in the middle (full screen, behind everything).
struct SkinRevealBackdrop: View {
    let tint: Color
    var lit: Bool

    var body: some View {
        ZStack {
            Theme.backgroundDeep
            if UIKitArt.has("hall_masterpieces_restored") {
                Color.clear
                    .overlay(KitImage(name: "hall_masterpieces_restored").scaledToFill())
                    .clipped()
                    .opacity(lit ? 0.55 : 0.25)
            } else if UIKitArt.has("bg_collections") {
                Color.clear
                    .overlay(KitImage(name: "bg_collections").scaledToFill())
                    .clipped()
                    .opacity(lit ? 0.5 : 0.22)
            }
            RadialGradient(colors: [tint.opacity(lit ? 0.45 : 0.15), Color.black.opacity(0.35), Color.black.opacity(0.85)],
                           center: UnitPoint(x: 0.5, y: 0.36), startRadius: 0, endRadius: 520)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Theatre curtains: closed (overlapping in the middle) or open (a narrow frame at the screen edges).
/// Painted halves `win_curtains_left/right` when present, else red gradients.
struct SkinRevealCurtains: View {
    var open: Bool

    var body: some View {
        GeometryReader { geo in
            let W = geo.size.width
            let H = geo.size.height
            let aspect = UIKitArt.pixelSize("win_curtains_left").map { $0.width / max(1, $0.height) } ?? 0.5
            let w = max(W / 2 + 2, H * aspect)
            let keep = W * 0.1
            ZStack {
                half("win_curtains_left", leading: true)
                    .frame(width: w, height: H, alignment: .leading)
                    .clipped()
                    .offset(x: open ? -(w - keep) : 0)
                    .frame(width: W, alignment: .leading)
                half("win_curtains_right", leading: false)
                    .frame(width: w, height: H, alignment: .trailing)
                    .clipped()
                    .offset(x: open ? w - keep : 0)
                    .frame(width: W, alignment: .trailing)
            }
            .frame(width: W, height: H)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder private func half(_ name: String, leading: Bool) -> some View {
        if let ui = UIKitArt.image(name) {
            Image(uiImage: ui).resizable().interpolation(.medium).scaledToFill()
        } else {
            Rectangle().fill(LinearGradient(colors: leading ? [Theme.redDark, Theme.red] : [Theme.red, Theme.redDark],
                                            startPoint: .leading, endPoint: .trailing))
        }
    }
}

/// One-shot burst of ~12 painted gold glints flying out of the bug (plain views, no particle loop).
struct SkinRevealGlints: View {
    /// false = gathered in the middle, true = flown out and faded.
    var out: Bool
    var radius: CGFloat
    private static let count = 12

    var body: some View {
        ZStack {
            ForEach(0..<SkinRevealGlints.count, id: \.self) { i in
                let a = Double(i) / Double(SkinRevealGlints.count) * 2 * .pi + (i % 2 == 0 ? 0.12 : -0.1)
                let r = radius * (i % 3 == 0 ? 1.0 : i % 3 == 1 ? 0.78 : 0.9)
                let size: CGFloat = i % 2 == 0 ? 30 : 20
                glint
                    .frame(width: size, height: size)
                    .rotationEffect(.degrees(out ? Double(i % 2 == 0 ? 160 : -140) : 0))
                    .scaleEffect(out ? 0.45 : 1.15)
                    .offset(x: out ? CGFloat(cos(a)) * r : 0, y: out ? CGFloat(sin(a)) * r : 0)
                    .opacity(out ? 0 : 1)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var glint: some View {
        if UIKitArt.has("hall_glint_gold") {
            KitImage(name: "hall_glint_gold")
        } else if UIKitArt.has("it_sparkle") {
            KitImage(name: "it_sparkle")
        } else {
            Image(systemName: "sparkle").resizable().scaledToFit().foregroundColor(Theme.goldLight)
        }
    }
}

/// Rarity stamp: tinted capsule, one gold star per rarity step, rarity name.
struct SkinRevealRarityBadge: View {
    let rarity: SkinRarity
    var scale: CGFloat = 1

    private var stars: Int { (SkinRarity.allCases.firstIndex(of: rarity) ?? 0) + 1 }

    var body: some View {
        let tint = SkinText.rarityColor(rarity)
        HStack(spacing: 6 * scale) {
            HStack(spacing: 1) {
                ForEach(0..<stars, id: \.self) { _ in
                    if UIKitArt.has("ui_star_rarity_\(stars)") {
                        KitImage(name: "ui_star_rarity_\(stars)").frame(width: 17 * scale, height: 17 * scale)
                    } else {
                        KitStar(kind: .gold, size: 17 * scale)
                    }
                }
            }
            Text(SkinText.rarity(rarity))
                .font(Theme.heading(max(14, 17 * scale)))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.5), radius: 0, y: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 14 * scale)
        .padding(.vertical, 6 * scale)
        .background(Capsule().fill(LinearGradient(colors: [tint, tint.opacity(0.72)], startPoint: .top, endPoint: .bottom)))
        .overlay(Capsule().strokeBorder(Theme.goldLight, lineWidth: 2))
        .shadow(color: tint.opacity(0.7), radius: 8)
        .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
    }
}

/// Name on the painted arched ribbon (board_reward_ribbon), or the sliced title ribbon as a fallback.
struct SkinRevealNameRibbon: View {
    let title: String
    let width: CGFloat

    var body: some View {
        if UIKitArt.has("board_reward_ribbon") {
            ZStack {
                KitImage(name: "board_reward_ribbon")
                Text(title)
                    .font(Theme.heading(max(19, width * 0.08)))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.6), radius: 1.5, y: 1.5)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .allowsTightening(true)
                    .padding(.horizontal, width * 0.2)
                    .offset(y: -width * 0.035)
            }
            .frame(width: width, height: width * 234 / 768)
        } else {
            KitRibbon(title: title, fontSize: 24)
                .frame(maxWidth: width)
        }
    }
}
