//
//  PackOpenView.swift
//  UI
//
//  pack_open: the pending pack (odds viewable before opening, App Store loot box rule),
//  card-by-card flip with "NEW" / "duplicate +N stars", summary with completed sets,
//  "second pack for video", open next / to album.
//  Game feel (docs/08-game-feel.md 6): the sealed pack is the painted foil (ui_pack_*), floating and tilting
//  over rotating rays and a glow in its colour, with a glint, a "N cards" ribbon and a "1/3" stack badge;
//  opening shakes it for 350 ms (haptic ticks, rays turn the colour of the best rarity inside) and bursts
//  (white flash, 60 sparks, confetti, the torn ui_pack_*_open art pops and fades); a 4-5 star card trembles
//  and glows before the flip and gets a holo foil after it
//  (5 stars: rays + fanfare); a new card gets a "New" burst; duplicate stars fly into the star meter;
//  a completed set drops a banner with confetti and fanfare.
//

import SwiftUI

/// A frame of the pack reveal to start on (screenshot tests): card `index` face down / flipped,
/// `index` = `result.cards.count` for the summary.
struct PackOpenPreview {
    var result: PackOpenResult
    var index: Int
    var flipped: Bool = true
}

struct PackOpenView: View {
    let onClose: () -> Void

    @ObservedObject private var album = Album.shared
    @ObservedObject private var economy = Economy.shared
    @ObservedObject private var ads = AdsService.shared

    @State private var packType: PackType?
    @State private var result: PackOpenResult?
    @State private var index = 0
    @State private var flipped = false
    @State private var showOdds = false
    @State private var secondPackUsed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.decorFPSScale) private var decorFPSScale
    @State private var chargeStart: Date?
    @State private var chargeColor: Color = Theme.goldLight
    @State private var flash: Double = 0
    @State private var burst = 0
    @State private var tease: CGFloat = 0
    @State private var newBurst = 0
    @State private var newScale: CGFloat = 1
    @State private var shownStars: Double = 0
    @State private var starFlight: Date?
    @State private var starCount = 0
    @State private var setBanner = false
    @State private var setConfetti = 0
    /// Packs pending when the screen opened (for the "1/3" stack badge).
    @State private var queueTotal = 0
    /// Sealed -> torn: the _open art pops and fades between the burst and the first card.
    @State private var packTorn = false
    @State private var tornScale: CGFloat = 1
    @State private var tornOpacity: Double = 1
    @State private var confettiBurst = 0
    /// Centre of the star meter's icon in "packOpen" space (where the duplicate stars land) and its landing hop.
    @State private var starTarget: CGPoint?
    @State private var starHop = false

    /// `preview` (screenshot tests): the screen opens on that frame of the reveal instead of the sealed pack.
    /// No pack is opened and nothing is granted; the buttons work as usual from there.
    init(onClose: @escaping () -> Void, preview: PackOpenPreview? = nil) {
        self.onClose = onClose
        if let preview {
            let count = preview.result.cards.count
            _result = State(initialValue: preview.result)
            _index = State(initialValue: max(0, min(preview.index, count)))
            _flipped = State(initialValue: preview.flipped && preview.index < count)
        }
    }

    var body: some View {
        GeometryReader { geo in
        ZStack {
            VStack(spacing: 16) {
                HStack {
                    if result != nil {
                        // Star meter the duplicate stars fly into
                        HStack(spacing: 5) {
                            KitStar(kind: .gold, size: 22)
                                .flightTarget(in: "packOpen")
                                .scaleEffect(starHop ? 1.25 : 1)
                            CountingText(value: shownStars, font: Theme.font(17, .heavy), color: Theme.textOnDark)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.black.opacity(0.45)))
                        .overlay(Capsule().strokeBorder(Theme.gold, lineWidth: 1.5))
                        .transition(.opacity)
                    }
                    Spacer()
                    IconButton("xmark", size: 40, kind: .red, action: onClose)
                }
                .padding(.horizontal, 16)

                if let result {
                    if index < result.cards.count {
                        revealing(result, size: geo.size)
                    } else {
                        summary(result, size: geo.size)
                    }
                } else if let packType {
                    closedPack(packType, size: geo.size)
                } else {
                    emptyState
                }
                if !showingSummary {
                    // the summary fills the rest itself (buttons pinned to the bottom)
                    Spacer(minLength: 0)
                }
            }
            .padding(.top, 8)

            if let start = starFlight, !reduceMotion {
                FlyingSprites(count: starCount,
                              from: CGPoint(x: geo.size.width / 2, y: geo.size.height * 0.38),
                              to: starTarget ?? CGPoint(x: 40, y: 26), start: start, sprite: .star, size: 26)
                    .zIndex(4)
            }

            // Burst of the pack: white flash + sparks in the best rarity's colour
            Color.white
                .opacity(flash)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .zIndex(6)
            SparkBurst(trigger: burst, count: 60, color: chargeColor, speed: 380)
                .frame(width: 10, height: 10)
                .position(x: geo.size.width / 2, y: geo.size.height * 0.45)
                .zIndex(6)
            SparkBurst(trigger: confettiBurst, count: 50, speed: 360, confetti: true)
                .frame(width: 10, height: 10)
                .position(x: geo.size.width / 2, y: geo.size.height * 0.42)
                .allowsHitTesting(false)
                .zIndex(6)

            if showOdds, let t = packType ?? result?.packType {
                oddsSheet(t)
                    .transition(.opacity)
                    .zIndex(5)
            }
        }
        }
        .coordinateSpace(name: "packOpen")
        .onPreferenceChange(FlightTargetKey.self) { p in
            if let p { starTarget = p }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .museumBackground("bg_collections")
        .onAppear {
            Analytics.screen("pack_open")
            if packType == nil { packType = album.nextPendingPack }
            queueTotal = economy.totalPendingPacks
            // A preview starts past the opening, which is where the star meter gets its value.
            if result != nil && shownStars == 0 { shownStars = Double(economy.balance(.stars)) }
        }
    }

    // MARK: States

    private var showingSummary: Bool {
        guard let result else { return false }
        return index >= result.cards.count
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Spacer()
            PaintedGlyph(systemName: "rectangle.stack.badge.minus")
                .font(.system(size: 56, weight: .bold))
            Text(L("pack.none"))
                .font(Theme.bodyFont)
                .foregroundColor(Theme.textOnDark)
            PrimaryButton(L("common.close"), kind: .secondary, action: onClose)
            Spacer()
        }
    }

    // MARK: Sealed pack

    /// Pack art by kind: gold -> ui_pack_gold, rare -> ui_pack_purple, common / single -> the gold foil hue-shifted
    /// to blue (matches it_pack_blue, the small icon of these packs).
    private func packArtName(_ type: PackType, torn: Bool) -> String {
        let base = type == .rare ? "ui_pack_purple" : "ui_pack_gold"
        return torn ? base + "_open" : base
    }

    private func packColor(_ type: PackType) -> Color {
        switch type {
        case .gold: return Theme.goldLight
        case .rare: return Theme.purple
        case .common, .single: return Theme.blue
        }
    }

    @ViewBuilder
    private func packArt(_ type: PackType, torn: Bool, width: CGFloat) -> some View {
        if let img = UIKitArt.image(packArtName(type, torn: torn)) {
            let isBlue = type == .common || type == .single
            Image(uiImage: img)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: width)  // HD art (Dec 11): the torn pack is drawn at the same width
                .hueRotation(.degrees(isBlue ? 180 : 0))
                .saturation(isBlue ? 1.5 : 1)
                .brightness(isBlue ? -0.06 : 0)
        } else {
            PackGraphic(type: type, cards: album.cardsPerPack(type))
                .frame(width: 200, height: 270)
                .scaleEffect(width / 200)
                .frame(width: width, height: width * 1.35)
        }
    }

    private func closedPack(_ type: PackType, size: CGSize) -> some View {
        let color = packColor(type)
        // ~60 % of the width, but never so tall that the buttons get pushed off a 667-pt phone.
        let packW = max(110, min(size.width * 0.55, (size.height - 340) * 0.58, 280))
        let packH = packW * 502 / 290
        let remaining = economy.totalPendingPacks
        let queueAll = max(queueTotal, remaining)
        let queuePos = queueAll - remaining + 1
        let sealed = chargeStart == nil && !packTorn
        return VStack(spacing: 10) {
            Spacer(minLength: 0)
            Text(type.displayName)
                .font(Theme.heading(30))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundColor(Theme.goldLight)
                .shadow(color: .black.opacity(0.55), radius: 0, x: 0, y: 2)
                .shadow(color: color.opacity(0.7), radius: 10)
                .padding(.horizontal, 24)

            // idle float (pack waiting for a tap): eco rate, paused when hot / covered; the tear charge always runs
            TimelineView(.animation(minimumInterval: chargeStart == nil ? 1.0 / (30 * decorFPSScale) : 1.0 / 30,
                                    paused: reduceMotion || packTorn || (decorPaused && chargeStart == nil))) { tl in
                sealedPackScene(type, date: tl.date, size: size, packW: packW, packH: packH,
                                remaining: remaining, queuePos: queuePos, queueAll: queueAll)
            }
            .padding(.vertical, 8)

            Text(album.guaranteedRarity(type) > 1 ? LF("pack.guaranteed", album.guaranteedRarity(type)) : L("pack.tap"))
                .font(Theme.font(15, .bold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .foregroundColor(Theme.textOnDarkSoft)
                .padding(.horizontal, 24)
                .padding(.top, 10)
                .opacity(sealed ? 1 : 0)
            PrimaryButton(L("pack.open"), art: type.artName, kind: .green, fontSize: 24) { open(type) }
                .juicePulse(sealed && !reduceMotion, amount: 0.03, period: 1.3)
                .disabled(!sealed)
            Button {
                album.logOddsView(type)
                withAnimation { showOdds = true }
            } label: {
                Text(L("pack.odds"))
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.goldLight)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    /// The pack with its rays, glow, stack and badges at one moment: idle float / tilt, or the anticipation shake.
    private func sealedPackScene(_ type: PackType, date: Date, size: CGSize, packW: CGFloat, packH: CGFloat,
                                 remaining: Int, queuePos: Int, queueAll: Int) -> some View {
        let color: Color = packColor(type)
        let cards: Int = album.cardsPerPack(type)
        let sealed: Bool = chargeStart == nil && !packTorn
        let now: Double = date.timeIntervalSinceReferenceDate
        let charging: Bool = chargeStart != nil
        let k: Double = chargeStart.map { min(1, max(0, date.timeIntervalSince($0) / Self.chargeSeconds)) } ?? 0
        let still: Bool = reduceMotion || charging
        let floatY: CGFloat = still ? 0 : CGFloat(sin(now * 2 * Double.pi / 2.6) * 7)
        let tilt: Double = still ? 0 : sin(now * 2 * Double.pi / 3.4) * 3
        let turn: Double = still ? 0 : sin(now * 2 * Double.pi / 4.2) * 9
        let shaking: Bool = charging && !reduceMotion
        let amp: Double = shaking ? 2 + 9 * k : 0
        let wiggle: CGFloat = CGFloat(amp * sin(now * 70))
        let shakeAngle: Double = shaking ? 4 * k * sin(now * 55) : 0
        let glowColor: Color = charging ? chargeColor : color
        let glowOpacity: Double = charging ? 0.6 + 0.4 * k : 0.75
        let glowRadius: CGFloat = charging ? CGFloat(18 + 16 * k) : 18
        let packScale: CGFloat = packTorn ? tornScale : CGFloat(1 + 0.08 * k)
        let raysSize: CGFloat = min(size.width * 1.1, packW * 2)
        let raysOpacity: Double = packTorn ? 0 : (charging ? 0.6 + 0.4 * k : 0.5)
        let raysScale: CGFloat = charging ? CGFloat(1 + 0.3 * k) : 1
        let ghostCount: Int = packTorn ? 0 : min(2, max(0, remaining - 1))
        return ZStack {
            // stacked packs still waiting behind this one
            if ghostCount > 0 {
                ForEach(0..<ghostCount, id: \.self) { i in
                    packArt(type, torn: false, width: packW)
                        .brightness(-0.3)
                        .opacity(0.85)
                        .rotationEffect(.degrees(i == 0 ? -8 : 7))
                        .offset(x: i == 0 ? -packW * 0.12 : packW * 0.12, y: 6)
                }
                .transition(.opacity)
            }
            ZStack {
                if packTorn {
                    packArt(type, torn: true, width: packW)
                } else {
                    packArt(type, torn: false, width: packW)
                        .juiceGlint(sealed, period: 2.2, opacity: 0.6)
                        .overlay(
                            BugShape(species: .ladybug, art: CardArt(shell: "#E0473B", shell2: "#8E2A1E", pattern: "spots",
                                                                     eyes: "big", accessory: type == .gold ? "crown" : "none",
                                                                     glow: type != .common && type != .single))
                                .frame(width: packW * 0.5, height: packW * 0.5)
                                .shadow(color: .black.opacity(0.35), radius: 4, x: 0, y: 3)
                                .offset(y: -packH * 0.02)
                                .allowsHitTesting(false)
                        )
                }
            }
            .shadow(color: glowColor.opacity(glowOpacity), radius: glowRadius)
            .rotation3DEffect(.degrees(turn), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .rotationEffect(.degrees(tilt + shakeAngle))
            .offset(x: wiggle, y: floatY + wiggle * 0.3)
            .scaleEffect(packScale)
            .opacity(packTorn ? tornOpacity : 1)
            .overlay(alignment: .topTrailing) {
                if queueAll > 1 && sealed {
                    Text("\(queuePos)/\(queueAll)")
                        .font(Theme.font(15, .heavy))
                        .monospacedDigit()
                        .foregroundColor(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Theme.red))
                        .overlay(Capsule().strokeBorder(Color.white, lineWidth: 2))
                        .shadow(color: .black.opacity(0.4), radius: 3, x: 0, y: 2)
                        .offset(x: 10, y: -8)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .overlay(alignment: .bottom) {
                if sealed {
                    HStack(spacing: 6) {
                        PaintedGlyph(systemName: "rectangle.stack.fill")
                            .font(.system(size: 14, weight: .heavy))
                        Text(LF("pack.cards_count", cards))
                            .font(Theme.font(17, .heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundColor(Theme.ink)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .frame(maxWidth: packW * 1.1)
                    .background(Capsule().fill(Theme.goldGradient))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.85), lineWidth: 2))
                    .shadow(color: .black.opacity(0.4), radius: 4, x: 0, y: 3)
                    .fixedSize(horizontal: false, vertical: true)
                    .offset(y: 14)
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { open(type) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(type.displayName + ", " + LF("pack.cards_count", cards))
            .accessibilityAddTraits(.isButton)
        }
        .frame(width: packW, height: packH)
        .background(
            ZStack {
                // Review 11: soft glow in the pack's colour, turning the best rarity's colour while it shakes
                // (was the BurstRays fan).
                SoftGlow(color: glowColor)
                    .frame(width: raysSize, height: raysSize)
                    .opacity(raysOpacity)
                    .scaleEffect(raysScale)
                Circle()
                    .fill(RadialGradient(colors: [glowColor.opacity(0.55), Color.clear],
                                         center: .center, startRadius: 0, endRadius: packW * 0.8))
                    .frame(width: packW * 1.6, height: packW * 1.6)
            }
            .allowsHitTesting(false)
        )
    }

    private func revealing(_ r: PackOpenResult, size: CGSize) -> some View {
        let item = r.cards[index]
        // iPhone SE: a smaller card and tighter rows, so "Show all" stays on the screen.
        let small = size.height < 700
        let cardW: CGFloat = small ? 184 : 220
        return VStack(spacing: small ? 10 : 16) {
            Text(LF("pack.card_of", index + 1, r.cards.count))
                .font(Theme.font(16, .bold))
                .foregroundColor(Theme.textOnDarkSoft)
            let rare = item.card.rarity >= 4
            let rarityColor = Theme.rarityColor(item.card.rarity)
            ZStack {
                // Review 11: rarity glow behind the revealed card (SoftGlow tinted by rarity, stronger for 4-5 stars).
                if flipped {
                    // The glow takes no room in the layout: as a 400 pt frame it was wider than an iPhone SE
                    // and pushed the close button and "Show all" off the screen (round 15).
                    Color.clear
                        .frame(width: cardW, height: cardW)
                        .overlay {
                            SoftGlow(color: rarityColor)
                                .frame(width: item.card.rarity >= 4 ? 400 : 320, height: item.card.rarity >= 4 ? 400 : 320)
                                .opacity(item.card.rarity >= 4 ? 0.95 : (item.card.rarity >= 3 ? 0.6 : 0.35))
                        }
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
                CardBack(width: cardW)
                    .shadow(color: rare ? rarityColor.opacity(0.9) : .clear, radius: 22)
                    .modifier(ShakeEffect(amount: 3, shakes: 5, animatableData: tease))
                    .opacity(flipped ? 0 : 1)
                CardView(card: item.card, owned: true, isNew: item.isNew, width: cardW, foil: item.foil)
                    .overlay(rare ? HoloFoil().clipShape(RoundedRectangle(cornerRadius: cardW * 0.12, style: .continuous)) : nil)
                    .overlay(alignment: .top) {
                        if item.foil {
                            Text(L("card.foil"))
                                .font(Theme.font(16, .heavy))
                                .foregroundColor(Theme.ink)
                                .padding(.horizontal, 12).padding(.vertical, 4)
                                .background(Capsule().fill(LinearGradient(colors: [Color(hex: "#FFB3CF"), Color(hex: "#FFF0A8"), Color(hex: "#A8F0FF")],
                                                                          startPoint: .leading, endPoint: .trailing)))
                                .overlay(Capsule().strokeBorder(Color.white, lineWidth: 2))
                                .shadow(color: .white.opacity(0.8), radius: 8)
                                .offset(y: -14)
                        }
                    }
                    .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                    .opacity(flipped ? 1 : 0)
            }
            .rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
            .id(item.id)
            .onAppear { teaseIfRare(item) }
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .leading).combined(with: .opacity)))
            .onTapGesture { advance(r) }

            Group {
                if flipped {
                    if item.isNew {
                        Text(L("card.new_long"))
                            .font(Theme.heading(24))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .foregroundColor(Theme.goldLight)
                            .shadow(color: Theme.accentDark, radius: 0, x: 0, y: 2)
                            .background(SoftGlow(color: Theme.goldLight).frame(width: 260, height: 120).opacity(0.7))
                            .overlay(SparkBurst(trigger: newBurst, count: 16, color: Theme.goldLight, speed: 170))
                            .scaleEffect(newScale)
                    } else {
                        HStack(spacing: 6) {
                            Text(L("card.duplicate"))
                            PaintedGlyph(systemName: "star.fill")
                            Text("+\(item.starsGained)")
                        }
                        .font(Theme.display(20))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundColor(Theme.textOnDark)
                    }
                } else {
                    Text(L("pack.tap_card"))
                        .font(Theme.font(16, .bold))
                        .foregroundColor(Theme.textOnDarkSoft)
                }
            }
            .frame(height: 34)

            // One width for "Flip" and "Next": the button does not jump between the two.
            PrimaryButton(flipped ? L("common.next") : L("pack.flip"), kind: .primary, fullWidth: true) { advance(r) }
                .frame(width: 240)
            Button(L("pack.skip")) {
                withAnimation { index = r.cards.count }
            }
            .font(Theme.font(15, .bold))
            .foregroundColor(Theme.textOnDarkSoft)
        }
    }

    /// Summary: title on top, the cards centred in the free space (as large as fits, 3 across), the buttons
    /// pinned to the bottom. Falls back to scrolling the middle when sets / rewards make it too tall.
    private func summary(_ r: PackOpenResult, size: CGSize) -> some View {
        let rows: Int = max(1, (r.cards.count + 2) / 3)
        let extras: CGFloat = CGFloat(r.completedSets.count) * 58
            + (r.albumCompleted ? 36 : 0) + (r.bonusReward.isEmpty ? 0 : 40)
        // top bar ~64, title ~50, buttons + close + margins ~200
        let cardsH: CGFloat = size.height - 64 - 50 - 200 - extras
        let byHeight: CGFloat = (cardsH / CGFloat(rows) - 34) / 1.36
        let byWidth: CGFloat = (min(size.width, 520) - 32 - 24) / 3
        let cardW: CGFloat = max(64, min(byWidth, byHeight, 132))
        return VStack(spacing: 0) {
            Text(L("pack.summary"))
                .font(Theme.heading(26))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundColor(Theme.goldLight)
                .padding(.horizontal, 24)
                .onAppear { celebrateSets(r) }

            ViewThatFits(in: .vertical) {
                summaryContent(r, cardW: cardW)
                    .padding(.vertical, 12)
                ScrollView(showsIndicators: false) {
                    summaryContent(r, cardW: cardW)
                        .padding(.vertical, 12)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            summaryButtons(r)
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func summaryContent(_ r: PackOpenResult, cardW: CGFloat) -> some View {
        let rowStarts: [Int] = Array(stride(from: 0, to: r.cards.count, by: 3))
        return VStack(spacing: 16) {
            VStack(spacing: 12) {
                ForEach(rowStarts, id: \.self) { start in
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(Array(r.cards[start..<min(start + 3, r.cards.count)])) { item in
                            VStack(spacing: 4) {
                                CardView(card: item.card, owned: true, isNew: item.isNew, width: cardW, foil: item.foil)
                                if !item.isNew {
                                    HStack(spacing: 2) {
                                        PaintedGlyph(systemName: "star.fill")
                                        Text("+\(item.starsGained)")
                                    }
                                    .font(Theme.font(13, .heavy))
                                    .foregroundColor(Theme.textOnDark)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)

            ForEach(r.completedSets, id: \.self) { setId in
                let name = album.sets.first(where: { $0.id == setId })?.name ?? setId
                Label { Text(LF("pack.set_complete", name)) } icon: { PaintedGlyph(systemName: "checkmark.seal.fill") }
                    .font(Theme.font(18, .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(Theme.ink)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Theme.goldGradient))
                    .overlay(Capsule().strokeBorder(Theme.goldLight, lineWidth: 2))
                    .shadow(color: Theme.goldLight.opacity(0.8), radius: setBanner ? 16 : 0)
                    .offset(y: setBanner || reduceMotion ? 0 : -80)
                    .opacity(setBanner ? 1 : 0)
                    .overlay(SparkBurst(trigger: setConfetti, count: 80, speed: 420, confetti: true))
                    .padding(.horizontal, 16)
            }
            if r.albumCompleted {
                Label { Text(L("album.complete")) } icon: { PaintedGlyph(systemName: "crown.fill") }
                    .font(Theme.font(18, .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(Theme.goldLight)
                    .padding(.horizontal, 16)
            }
            if !r.bonusReward.isEmpty {
                RewardRow(reward: r.bonusReward, iconSize: 22, textColor: Theme.textOnDark)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// Open next / second pack for video / to album, "Close" under them. Painted icons only (no SF Symbols).
    private func summaryButtons(_ r: PackOpenResult) -> some View {
        VStack(spacing: 10) {
            if let next = album.nextPendingPack {
                PrimaryButton(LF("pack.open_next", economy.totalPendingPacks), art: next.artName,
                              kind: .green, fullWidth: true) {
                    withAnimation {
                        result = nil
                        index = 0
                        flipped = false
                        packType = next
                    }
                }
            } else if !secondPackUsed && r.packType != .gold && ads.canOfferRewarded(.secondPack) {
                PrimaryButton(L("pack.second_video"), art: "it_icon_ad_clapper", kind: .blue, fullWidth: true) {
                    ads.showRewarded(.secondPack) { ok in
                        guard ok else { return }
                        secondPackUsed = true
                        let second = album.openPack(.common, source: "ad")
                        SoundEngine.shared.play(.packOpen)
                        withAnimation {
                            packType = .common
                            result = second
                            index = 0
                            flipped = false
                        }
                    }
                }
                .disabled(!ads.rewardedReady)
                .onAppear { ads.rewardedOfferShown(.secondPack) }
            }
            PrimaryButton(L("pack.to_album"), art: "ic_album", kind: .gold, fullWidth: true) {
                AppRouter.shared.collectionsSegment = .album
                AppRouter.shared.homeTab = .album
                onClose()
            }
            Button(L("common.close"), action: onClose)
                .font(Theme.font(16, .bold))
                .foregroundColor(Theme.textOnDarkSoft)
                .padding(.vertical, 4)
        }
        .frame(maxWidth: 420)
    }

    private func oddsSheet(_ type: PackType) -> some View {
        Popup(title: L("pack.odds"), onClose: { withAnimation { showOdds = false } }) {
            VStack(spacing: 10) {
                Text(type.displayName)
                    .font(Theme.font(18, .heavy))
                    .foregroundColor(Theme.ink)
                ForEach(Array(album.oddsTable(for: type).enumerated()), id: \.offset) { _, row in
                    HStack {
                        RarityStars(rarity: row.rarity, size: 14)
                        Spacer()
                        Text(String(format: "%.1f%%", row.percent))
                            .font(Theme.font(16, .heavy))
                            .foregroundColor(Theme.ink)
                            .monospacedDigit()
                    }
                }
                Divider()
                Text(LF("pack.odds_cards", album.cardsPerPack(type)))
                    .font(Theme.font(14, .bold))
                    .foregroundColor(Theme.inkSoft)
                if album.guaranteedRarity(type) > 1 {
                    Text(LF("pack.guaranteed", album.guaranteedRarity(type)))
                        .font(Theme.font(14, .bold))
                        .foregroundColor(Theme.inkSoft)
                }
                if album.isGoldBlocked() {
                    Text(L("pack.gold_blocked"))
                        .font(Theme.captionFont)
                        .foregroundColor(Theme.red)
                        .multilineTextAlignment(.center)
                }
                Text(L("pack.dupes_note"))
                    .font(Theme.captionFont)
                    .foregroundColor(Theme.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Actions

    /// Length of the anticipation shake before the pack bursts.
    private static let chargeSeconds: Double = 0.6

    /// Anticipation shake (600 ms, haptic ticks), burst (flash, sparks, confetti), the torn pack pops and
    /// fades (450 ms), then the first card.
    private func open(_ type: PackType) {
        guard result == nil, chargeStart == nil, !packTorn, let r = album.openPendingPack(type) else { return }
        let best = r.cards.map(\.card.rarity).max() ?? 1
        chargeColor = Theme.rarityColor(best)
        shownStars = Double(max(0, economy.balance(.stars) - r.cards.reduce(0) { $0 + $1.starsGained }))
        // Round 14 (psychologist's note on loot boxes): no rising swell while the pack charges, one soft click.
        SoundEngine.shared.play(.tick)
        chargeStart = Date()
        // Review 11: a longer, readable shake before the pack bursts (0.6 s, haptic ticks building up).
        for i in 0..<8 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.chargeSeconds / 8 * Double(i)) {
                if i < 5 { Haptics.shared.light() } else { Haptics.shared.medium() }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.chargeSeconds) {
            SoundEngine.shared.play(.packOpen)
            Haptics.shared.heavy()
            flash = reduceMotion ? 0.4 : 0.85
            if !reduceMotion {
                burst += 1
                confettiBurst += 1
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
                withAnimation(.easeOut(duration: 0.3)) { flash = 0 }
            }
            chargeStart = nil
            tornScale = 1
            tornOpacity = 1
            packTorn = true
            if reduceMotion {
                withAnimation(.easeOut(duration: 0.4)) { tornOpacity = 0 }
            } else {
                withAnimation(.spring(response: 0.22, dampingFraction: 0.5)) { tornScale = 1.2 }
                withAnimation(.easeIn(duration: 0.3).delay(0.15)) { tornOpacity = 0 }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                    result = r
                    index = 0
                    flipped = false
                }
                packTorn = false
                tornScale = 1
                tornOpacity = 1
            }
        }
    }

    /// A 4-5 star card trembles and glows before the flip (300 ms).
    private func teaseIfRare(_ item: PackCardResult) {
        guard item.card.rarity >= 4, !flipped else { return }
        Haptics.shared.medium()
        if !reduceMotion { withAnimation(.linear(duration: 0.3)) { tease += 1 } }
    }

    private func advance(_ r: PackOpenResult) {
        if !flipped {
            SoundEngine.shared.play(.cardFlip)
            let item = r.cards[index]
            if item.card.rarity >= 4 { Haptics.shared.heavy() } else { Haptics.shared.light() }
            withAnimation(.easeInOut(duration: 0.45)) { flipped = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { celebrate(item) }
        } else {
            withAnimation(.easeInOut(duration: 0.3)) {
                flipped = false
                index += 1
            }
            if index >= r.cards.count { shownStars = Double(economy.balance(.stars)) }
        }
    }

    /// After the flip: NEW burst, or duplicate stars flying into the meter.
    /// Sound (round 14): exactly one "ding" for a rare card (4-5 stars) and nothing that climbs in pitch: no
    /// fanfare or chime stack on the reveal, flat ticks for the duplicate stars. Haptics are unchanged.
    private func celebrate(_ item: PackCardResult) {
        if item.card.rarity >= 4 { SoundEngine.shared.playStar(2) }
        if item.foil {
            // foil copy: a double haptic
            Haptics.shared.success()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { Haptics.shared.light() }
        }
        if item.isNew {
            Haptics.shared.success()
            newBurst += 1
            newScale = reduceMotion ? 1 : 1.6
            withAnimation(.spring(response: 0.4, dampingFraction: 0.5)) { newScale = 1 }
        } else if item.starsGained > 0 {
            let n = min(5, item.starsGained)
            starCount = n
            starFlight = Date()
            let base = shownStars
            for j in 0..<n {
                // Lands exactly when FlyingSprites' j-th star reaches the meter (was 0.08 j + 0.6: ticks lagged the stars).
                let arrive = reduceMotion ? 0.08 * Double(j) : FlyingSprites.landing(j)
                DispatchQueue.main.asyncAfter(deadline: .now() + arrive) {
                    SoundEngine.shared.play(.tick)
                    Haptics.shared.light()
                    withAnimation(.easeOut(duration: 0.15)) {
                        shownStars = base + Double(item.starsGained) * Double(j + 1) / Double(n)
                    }
                    guard !reduceMotion else { return }
                    withAnimation(.spring(response: 0.16, dampingFraction: 0.45)) { starHop = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { starHop = false }
                    }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + FlyingSprites.duration(count: n) + 0.15) { starFlight = nil }
        }
    }

    /// Set completed: banner drops, confetti, fanfare.
    private func celebrateSets(_ r: PackOpenResult) {
        shownStars = Double(economy.balance(.stars))
        guard !r.completedSets.isEmpty || r.albumCompleted else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { setBanner = true }
            SoundEngine.shared.play(.fanfare)
            Haptics.shared.success()
            setConfetti += 1
        }
    }
}

/// A closed pack.
struct PackGraphic: View {
    let type: PackType
    let cards: Int

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(colors: [type.tint.opacity(0.75), type.tint, Theme.backgroundDeep],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 200, height: 270)
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 6))
            VStack(spacing: 10) {
                BugShape(species: .ladybug, art: CardArt(shell: "#E0473B", shell2: "#8E2A1E", pattern: "spots",
                                                         eyes: "big", accessory: type == .gold ? "crown" : "none",
                                                         glow: type != .common && type != .single))
                    .frame(width: 120, height: 120)
                Text(LF("pack.cards_count", cards))
                    .font(Theme.font(18, .heavy))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.5), radius: 1, x: 0, y: 1)
            }
        }
        .shadow(color: type.tint.opacity(0.6), radius: 16, x: 0, y: 6)
    }
}
