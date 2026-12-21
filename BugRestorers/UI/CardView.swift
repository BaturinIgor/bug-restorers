//
//  CardView.swift
//  UI
//
//  Collectible bug card (procedural look from CardArt), the card back used in pack opening,
//  and card_detail: big card, rarity, species level and its in-game bonus, "Take into squad".
//

import SwiftUI

struct CardView: View {
    let card: CardDef
    var owned: Bool = true
    var isNew: Bool = false
    var width: CGFloat = 100
    /// Foil shine (Treats.swift). nil = the player owns a foil copy of this card.
    var foil: Bool? = nil

    private var species: Species { Species(rawValue: card.species) ?? .ant }
    private var isFoil: Bool { owned && (foil ?? Foil.owns(card.id)) }

    /// Round 14: the name is drawn only where it gets at least 12 pt (width * 0.105 >= 12). On the album grid
    /// (83-100 pt cards) it used to shrink to 3.6 pt; there the plate shows bigger rarity stars instead and the
    /// name lives on the opened card.
    static let nameMinWidth: CGFloat = 115
    static func showsName(width: CGFloat) -> Bool { width >= nameMinWidth }

    var body: some View {
        let rc = Theme.rarityColor(card.rarity)
        let setColor = Album.shared.sets.first(where: { $0.id == card.setId }).map { Color(hex: $0.color) } ?? Theme.gold
        let frameName = CardFrameArt.name(rarity: card.rarity)
        let framed = UIKitArt.has(frameName)
        let height = width * 1.36
        // Content sits inside the painted frame's border (slightly under it so no gap shows).
        let inset = framed ? CardFrameArt.border(width: width) * 0.82 : width * 0.05
        let innerW = width - inset * 2
        let innerH = height - inset * 2
        let showsName = Self.showsName(width: width)
        let sceneH = innerH * (showsName ? 0.66 : 0.80)
        let corner = width * 0.12
        let nameFont = max(12, width * 0.105)
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous).fill(Theme.creamGradient)
            VStack(spacing: 0) {
                scene(setColor: setColor, size: CGSize(width: innerW, height: sceneH))
                    .frame(width: innerW, height: sceneH)
                    .clipped()
                    // Foil lives on the picture only, so the name plate always stays readable (Igor, build 103).
                    .overlay { if isFoil { FoilShine(cornerRadius: 0, animated: width >= 160) } }
                    .contentShape(Rectangle()) // overflow of the .fill art must not catch taps (Igor, build 76)
                // name plate: stars + the full name (two lines, 12 pt or more); stars alone on a small card
                VStack(spacing: width * 0.015) {
                    if showsName {
                        RarityStars(rarity: card.rarity, size: max(7, width * 0.075))
                        Text(owned ? card.name : "? ? ?")
                            .font(Theme.font(nameFont, .heavy))
                            .foregroundColor(Theme.ink)
                            .multilineTextAlignment(.center)
                            .readableLines(owned ? card.name : "? ? ?", minScale: max(0.75, 12 / nameFont))
                            .padding(.horizontal, width * 0.03)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        RarityStars(rarity: card.rarity, size: max(7, min(width * 0.115, (innerW - 8) / 6.2)))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .padding(.top, width * 0.02)
                .padding(.bottom, framed ? width * 0.025 : width * 0.04)
                .frame(width: innerW, height: innerH - sceneH)
                .background(LinearGradient(colors: [Theme.cream, Color(hex: "#F3DFB4")], startPoint: .top, endPoint: .bottom))
            }
            .frame(width: innerW, height: innerH)
            .clipShape(RoundedRectangle(cornerRadius: width * 0.05, style: .continuous))
            if framed {
                PaintedFrame(name: frameName, width: width)
            } else {
                RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(rc, lineWidth: max(2, width * 0.04))
            }
        }
        .frame(width: width, height: height)
        .overlay(alignment: .topLeading) {
            if card.exclusive {
                SymbolArt("crown.fill", art: "it_icon_crown", size: max(10, width * 0.14), color: Theme.gold)
                    .offset(x: -width * 0.03, y: -width * 0.04)
            }
        }
        .overlay(alignment: .topTrailing) {
            if isNew, !showsNewText, UIKitArt.has("ui_badge_new") {
                // Small card: the painted gold seal (the 8 pt "NEW" capsule was unreadable).
                KitImage(name: "ui_badge_new")
                    .frame(width: max(20, width * 0.26), height: max(20, width * 0.26))
                    .shadow(color: .black.opacity(0.35), radius: 1, y: 1)
                    .padding(.top, 1)
                    .padding(.trailing, 1)
            } else if isNew {
                Text(L("card.new"))
                    .font(Theme.font(max(12, width * 0.1), .heavy))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Theme.red))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.8), lineWidth: 1))
                    .padding(.top, 2)
                    .padding(.trailing, 2) // inside the card: paged grids clip anything past its edge
            }
        }
        .shadow(color: card.rarity >= 4 && owned ? rc.opacity(0.7) : .black.opacity(0.3), radius: card.rarity >= 4 ? 8 : 4, x: 0, y: 3)
        // VoiceOver: one element per card: the name (also where the grid does not draw it), rarity, "new".
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(owned ? card.name : L("a11y.card_locked")))
        .accessibilityValue(Text(isNew ? LF("a11y.stars", card.rarity) + ", " + L("card.new_long") : LF("a11y.stars", card.rarity)))
    }

    /// The "NEW" capsule needs a 12 pt font (width * 0.1 >= 12); smaller cards get the painted seal.
    private var showsNewText: Bool { width >= 120 }

    /// Set scene (art 226-237) with the portrait, or the locked silhouette.
    @ViewBuilder private func scene(setColor: Color, size: CGSize) -> some View {
        ZStack {
            if let bg = UIKitArt.image(card.bgImageName) {
                Image(uiImage: bg).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
                    .frame(width: size.width, height: size.height)
                    .clipped()
                    .contentShape(Rectangle()) // overflow of the .fill art must not catch taps (Igor, build 76)
                    .saturation(owned ? 1 : 0.2)
            } else {
                LinearGradient(colors: [setColor.opacity(0.35), setColor.opacity(0.75)], startPoint: .top, endPoint: .bottom)
            }
            if owned, let portrait = UIKitArt.image("card_\(card.id)") {
                // hand-made portrait for rare cards (art 238-269)
                Image(uiImage: portrait).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                    .padding(width * 0.03)
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 2)
            } else if owned {
                BugShape(species: species, art: card.art)
                    .padding(width * 0.06)
            } else {
                // Locked: the bug's dark silhouette over the set scene (sets look different, not nine
                // identical "?" boxes); a small "?" badge in the corner.
                Group {
                    if let sprite = BugSprites.image(species.rawValue, pose: "master") {
                        sprite.resizable().interpolation(.medium).aspectRatio(contentMode: .fit)
                            .padding(width * 0.05)
                    } else {
                        BugShape(species: species, art: card.art)
                            .padding(width * 0.06)
                    }
                }
                .colorMultiply(.black)
                .opacity(0.72)
                .shadow(color: Theme.cream.opacity(0.35), radius: 2)
                UnknownSeal(size: width * 0.22)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(width * 0.04)
            }
        }
    }
}

/// Holographic foil: a rainbow tint + a light band sweeping across every 2.6 s.
/// Core Animation drives the sweep (repeatForever), no per-frame SwiftUI work; static under Reduce Motion.
struct FoilShine: View {
    let cornerRadius: CGFloat
    var animated: Bool = true
    @State private var phase: CGFloat = -1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                LinearGradient(colors: [Color(hex: "#FF8FB1"), Color(hex: "#FFE38A"), Color(hex: "#8FF5C8"),
                                        Color(hex: "#8FC8FF"), Color(hex: "#D59BFF")],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .opacity(0.22)
                    .blendMode(.overlay)
                // Small (still) cards get only the rainbow tint: a parked light band read as a smear.
                if animated && !reduceMotion {
                LinearGradient(colors: [.white.opacity(0), .white.opacity(0.75), .white.opacity(0)],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: w * 0.45, height: h * 1.6)
                    .rotationEffect(.degrees(25))
                    .offset(x: phase * w * 1.2)
                    .blendMode(.plusLighter)
                }
            }
            .frame(width: w, height: h)
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .allowsHitTesting(false)
        .decorLoop(enabled: animated, start: {
            phase = -1
            withAnimation(.easeInOut(duration: 1.3).delay(0.4).repeatForever(autoreverses: false)) { phase = 1 }
        }, stop: { phase = 0.1 })
        .onAppear { if !animated || reduceMotion { phase = 0.1 } }
    }
}

/// Back of a card (pack opening).
struct CardBack: View {
    var width: CGFloat = 200

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: width * 0.12, style: .continuous)
                .fill(LinearGradient(colors: [Theme.accentDark, Theme.background], startPoint: .top, endPoint: .bottom))
            RoundedRectangle(cornerRadius: width * 0.09, style: .continuous)
                .strokeBorder(Theme.goldFrameGradient, lineWidth: width * 0.03)
                .padding(width * 0.06)
            BugShape(species: .ladybug, art: CardArt(shell: "#D9A441", shell2: "#8C5A1E", pattern: "stars",
                                                     eyes: "round", accessory: "crown", glow: true))
                .frame(width: width * 0.55)
        }
        .frame(width: width, height: width * 1.36)
        .shadow(color: .black.opacity(0.4), radius: 8, x: 0, y: 4)
    }
}

struct CardDetailView: View {
    let cardId: String
    let onClose: () -> Void
    @ObservedObject private var album = Album.shared

    var body: some View {
        let card = album.card(id: cardId)
        VStack(spacing: 8) {
            // Stays above the page (the card's sunburst used to spread over the back button).
            ScreenHeader(title: card?.name ?? "", onBack: onClose)
                .zIndex(1)
            if let card {
                GeometryReader { geo in
                    // The card takes what the info panel and the button leave (~330 pt), so the whole page fits
                    // from iPhone SE up without a scroll; a scroll appears only for huge Dynamic Type.
                    // Igor (build 76): the page ran off the right edge. The 1.7x sunburst sat in the card's ZStack
                    // and widened the whole column past the screen; it is a background now and the column is
                    // pinned to the screen width with 16 pt margins.
                    let pageW = max(0, min(520, geo.size.width))
                    let cw = max(110, min(240, (pageW - 32) * 0.62, (geo.size.height - 330) / 1.36))
                    CollectionsFit {
                        content(card, cardWidth: cw)
                            .frame(width: pageW)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .museumBackground("bg_collections")
        .onAppear {
            Analytics.screen("card_detail")
            album.logCardView(cardId)
            album.markSeen(cardId)
        }
    }

    @ViewBuilder private func content(_ card: CardDef, cardWidth: CGFloat) -> some View {
        let species = Species(rawValue: card.species) ?? .ant
        let level = album.speciesLevel(card.species)
        let equipped = album.equippedCard(for: card.species)?.id == card.id
        let owned = album.isOwned(card.id)
        let foil = owned && Foil.owns(card.id)
        VStack(spacing: 12) {
            CardView(card: card, owned: owned, width: cardWidth)
                // foil copies sweep their rainbow shine (CardView); every other owned card gets a gloss glint
                .juiceGlint(owned && !foil, period: 3.2, opacity: 0.45)
                .frame(height: cardWidth * 1.36 + 8)
                // painted sunburst behind an owned card, brighter for the rare ones; a background, so it never
                // widens the page nor catches taps
                .background {
                    if owned, UIKitArt.has("ui_sunburst") {
                        SoftGlow()
                            .frame(width: cardWidth * 1.7, height: cardWidth * 1.7)
                            .opacity(card.rarity >= 4 ? 0.9 : 0.5)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }

            VStack(spacing: 7) {
                HStack(spacing: 8) {
                    Text(species.displayName)
                        .font(Theme.display(20))
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                        .foregroundColor(Theme.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    RarityStars(rarity: card.rarity, size: 16)
                        .fixedSize()
                        .infoTip(L("tip.rarity"), id: "card_rarity")
                }
                Text(species.ruleText)
                    .font(Theme.font(14, .semibold))
                    .foregroundColor(Theme.inkSoft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(card.fact)
                    .font(Theme.font(14, .semibold))
                    .foregroundColor(Theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.55)))
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(LF("card.species_level", level))
                        .font(Theme.font(16, .heavy))
                        .foregroundColor(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .infoTip(L("tip.species_level"), id: "species_level")
                        .layoutPriority(1)
                    // two lines rather than "…" in long languages
                    Text(LF("card.unique", album.uniqueCards(ofSpecies: card.species)))
                        .font(Theme.font(13, .bold))
                        .foregroundColor(Theme.inkSoft)
                        .multilineTextAlignment(.trailing)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                ProgressBar(value: Double(level) / 5, height: 14, tint: Theme.accent)
                    .frame(maxWidth: .infinity)
                HStack(alignment: .firstTextBaseline) {
                    Text(level >= 5 ? L("card.bonus_gold") : (level >= 3 ? L("card.bonus_charge") : L("card.bonus_next")))
                        .font(Theme.font(14, .bold))
                        .foregroundColor(Theme.accentDark)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(LF("card.copies", album.copies(of: card.id)))
                        .font(Theme.captionFont)
                        .foregroundColor(Theme.inkSoft)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .creamPanel()

            if owned {
                if equipped {
                    // A state, not an action: the cream pill with the painted check (the grey pill read as broken).
                    CreamButton(L("card.in_squad"), art: "ic_check", fullWidth: true, fontSize: 20) {}
                        .disabled(true)
                        .accessibilityAddTraits(.isSelected)
                } else {
                    PrimaryButton(L("card.equip"), systemImage: "person.crop.circle.badge.plus", art: "ic_beetle", kind: .green, fullWidth: true) {
                        if album.equip(card.id) {
                            Haptics.shared.success()
                            AppRouter.shared.showToast(L("card.equipped_toast"))
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }
}
