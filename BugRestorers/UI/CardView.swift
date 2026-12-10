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

    var body: some View {
        let rc = Theme.rarityColor(card.rarity)
        let setColor = Album.shared.sets.first(where: { $0.id == card.setId }).map { Color(hex: $0.color) } ?? Theme.gold
        VStack(spacing: width * 0.03) {
            ZStack {
                if let bg = UIKitArt.image(card.bgImageName) {
                    // set scene (art 226-237); the portrait sits in the calm centre
                    Image(uiImage: bg).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
                        .frame(width: width * 0.86, height: width * 0.86)
                        .clipShape(RoundedRectangle(cornerRadius: width * 0.1, style: .continuous))
                        .saturation(owned ? 1 : 0.2)
                } else {
                    RoundedRectangle(cornerRadius: width * 0.1, style: .continuous)
                        .fill(LinearGradient(colors: [setColor.opacity(0.35), setColor.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                }
                if owned, let portrait = UIKitArt.image("card_\(card.id)") {
                    // hand-made portrait for rare cards (art 238-269)
                    Image(uiImage: portrait).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                        .padding(width * 0.04)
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
                    Image(systemName: "questionmark")
                        .font(.system(size: width * 0.13, weight: .heavy))
                        .foregroundColor(Theme.cream)
                        .frame(width: width * 0.22, height: width * 0.22)
                        .background(Circle().fill(Color.black.opacity(0.55)))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(width * 0.05)
                }
            }
            .frame(width: width * 0.86, height: width * 0.86)
            // Long names ("Дубовая божья коровка") wrap to 2 lines and shrink, inset from the rarity border
            // (they ran under both card edges in the pack reveal).
            Text(owned ? card.name : "? ? ?")
                .font(Theme.font(max(9, width * 0.11), .heavy))
                .foregroundColor(Theme.ink)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, max(4, width * 0.08))
                .frame(maxWidth: .infinity)
            RarityStars(rarity: card.rarity, size: max(7, width * 0.08))
        }
        .padding(.vertical, width * 0.06)
        .frame(width: width, height: width * 1.36)
        .background(RoundedRectangle(cornerRadius: width * 0.12, style: .continuous).fill(Theme.creamGradient))
        .overlay {
            if isFoil {
                FoilShine(cornerRadius: width * 0.12)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: width * 0.12, style: .continuous).strokeBorder(rc, lineWidth: max(2, width * 0.04)))
        .overlay(alignment: .topLeading) {
            if card.exclusive {
                Image(systemName: "crown.fill")
                    .font(.system(size: max(10, width * 0.14), weight: .bold))
                    .foregroundColor(Theme.gold)
                    .padding(width * 0.06)
            }
        }
        .overlay(alignment: .topTrailing) {
            if isNew {
                Text(L("card.new"))
                    .font(Theme.font(max(8, width * 0.1), .heavy))
                    .foregroundColor(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Theme.red))
                    .offset(x: 4, y: -4)
            }
        }
        .shadow(color: card.rarity >= 4 && owned ? rc.opacity(0.7) : .black.opacity(0.3), radius: card.rarity >= 4 ? 8 : 4, x: 0, y: 3)
    }
}

/// Holographic foil: a rainbow tint + a light band sweeping across every 2.6 s.
/// Core Animation drives the sweep (repeatForever), no per-frame SwiftUI work; static under Reduce Motion.
struct FoilShine: View {
    let cornerRadius: CGFloat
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
                LinearGradient(colors: [.white.opacity(0), .white.opacity(0.75), .white.opacity(0)],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: w * 0.45, height: h * 1.6)
                    .rotationEffect(.degrees(25))
                    .offset(x: phase * w * 1.2)
                    .blendMode(.plusLighter)
            }
            .frame(width: w, height: h)
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .allowsHitTesting(false)
        .onAppear {
            guard !reduceMotion else { phase = 0.1; return }
            withAnimation(.easeInOut(duration: 1.3).delay(0.4).repeatForever(autoreverses: false)) { phase = 1 }
        }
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
        VStack(spacing: 12) {
            ScreenHeader(title: card?.name ?? "", onBack: onClose)
            if let card {
                let species = Species(rawValue: card.species) ?? .ant
                let level = album.speciesLevel(card.species)
                let equipped = album.equippedCard(for: card.species)?.id == card.id
                ScrollView {
                    VStack(spacing: 16) {
                        CardView(card: card, owned: album.isOwned(card.id), width: 210)
                        VStack(spacing: 8) {
                            HStack {
                                Text(species.displayName)
                                    .font(Theme.display(20))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                                    .foregroundColor(Theme.ink)
                                Spacer()
                                RarityStars(rarity: card.rarity, size: 16)
                            }
                            Text(species.ruleText)
                                .font(Theme.font(14, .semibold))
                                .foregroundColor(Theme.inkSoft)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Divider()
                            Text(card.fact)
                                .font(Theme.bodyFont)
                                .foregroundColor(Theme.ink)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Divider()
                            HStack {
                                Text(LF("card.species_level", level))
                                    .font(Theme.font(16, .heavy))
                                    .foregroundColor(Theme.ink)
                                Spacer()
                                Text(LF("card.unique", album.uniqueCards(ofSpecies: card.species)))
                                    .font(Theme.font(13, .bold))
                                    .foregroundColor(Theme.inkSoft)
                            }
                            ProgressBar(value: Double(level) / 5, height: 14, tint: Theme.accent)
                            Text(level >= 5 ? L("card.bonus_gold") : (level >= 3 ? L("card.bonus_charge") : L("card.bonus_next")))
                                .font(Theme.font(14, .bold))
                                .foregroundColor(Theme.accentDark)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(LF("card.copies", album.copies(of: card.id)))
                                .font(Theme.captionFont)
                                .foregroundColor(Theme.inkSoft)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .creamPanel()

                        if album.isOwned(card.id) {
                            if equipped {
                                PrimaryButton(L("card.in_squad"), systemImage: "checkmark.circle.fill", kind: .secondary, fullWidth: true) {}
                                    .disabled(true)
                            } else {
                                PrimaryButton(L("card.equip"), systemImage: "person.crop.circle.badge.plus", kind: .green, fullWidth: true) {
                                    if album.equip(card.id) {
                                        Haptics.shared.success()
                                        AppRouter.shared.showToast(L("card.equipped_toast"))
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 30)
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
}
