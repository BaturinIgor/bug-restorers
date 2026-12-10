//
//  PackOpenView.swift
//  UI
//
//  pack_open: the pending pack (odds viewable before opening, App Store loot box rule),
//  card-by-card flip with "NEW" / "duplicate +N stars", summary with completed sets,
//  "second pack for video", open next / to album.
//  Game feel (docs/08-game-feel.md 6): the closed pack glows; opening charges for 900 ms (shake
//  growing 2 -> 10 pt, rays in the colour of the best rarity inside, rising rumble) and bursts (white
//  flash, 60 sparks); a 4-5 star card trembles and glows before the flip and gets a holo foil after it
//  (5 stars: rays + fanfare); a new card gets a "New" burst; duplicate stars fly into the star meter;
//  a completed set drops a banner with confetti and fanfare.
//

import SwiftUI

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
    @State private var shakePack: CGFloat = 0
    @State private var secondPackUsed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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

    var body: some View {
        GeometryReader { geo in
        ZStack {
            VStack(spacing: 16) {
                HStack {
                    if result != nil {
                        // Star meter the duplicate stars fly into
                        HStack(spacing: 5) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 18, weight: .heavy))
                                .foregroundColor(Theme.coin)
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
                        revealing(result)
                    } else {
                        summary(result)
                    }
                } else if let packType {
                    closedPack(packType)
                } else {
                    emptyState
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 8)

            if let start = starFlight, !reduceMotion {
                FlyingSprites(count: starCount,
                              from: CGPoint(x: geo.size.width / 2, y: geo.size.height * 0.38),
                              to: CGPoint(x: 40, y: 26), start: start, stars: true, size: 26)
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

            if showOdds, let t = packType ?? result?.packType {
                oddsSheet(t)
                    .transition(.opacity)
                    .zIndex(5)
            }
        }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .museumBackground("bg_collections")
        .onAppear {
            Analytics.screen("pack_open")
            if packType == nil { packType = album.nextPendingPack }
        }
    }

    // MARK: States

    private var emptyState: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "rectangle.stack.badge.minus")
                .font(.system(size: 56, weight: .bold))
                .foregroundColor(Theme.gold)
            Text(L("pack.none"))
                .font(Theme.bodyFont)
                .foregroundColor(Theme.textOnDark)
            PrimaryButton(L("common.close"), kind: .secondary, action: onClose)
            Spacer()
        }
    }

    private func closedPack(_ type: PackType) -> some View {
        VStack(spacing: 18) {
            Spacer()
            Text(type.displayName)
                .font(Theme.heading(28))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundColor(Theme.goldLight)
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: chargeStart == nil)) { tl in
                let k = chargeStart.map { min(1, tl.date.timeIntervalSince($0) / 0.9) } ?? 0
                let amp = reduceMotion ? 0 : (chargeStart == nil ? 0 : 2 + 8 * k)
                let wiggle = CGFloat(amp * sin(tl.date.timeIntervalSinceReferenceDate * 70))
                ZStack {
                    BurstRays(color: chargeStart == nil ? type.tint : chargeColor, rays: 14)
                        .frame(width: 380, height: 380)
                        .opacity(chargeStart == nil ? 0.35 : 0.5 + 0.5 * k)
                        .scaleEffect(chargeStart == nil ? 1 : CGFloat(1 + 0.25 * k))
                    PackGraphic(type: type, cards: album.cardsPerPack(type))
                        .modifier(ShakeEffect(amount: 6, shakes: 4, animatableData: shakePack))
                        .offset(x: wiggle, y: wiggle * 0.4)
                        .scaleEffect(chargeStart == nil ? 1 : CGFloat(1 + 0.08 * k))
                        .shadow(color: chargeColor.opacity(chargeStart == nil ? 0 : k), radius: 30)
                        .onTapGesture { open(type) }
                }
                .frame(height: 290)
            }
            Text(album.guaranteedRarity(type) > 1 ? LF("pack.guaranteed", album.guaranteedRarity(type)) : L("pack.tap"))
                .font(Theme.font(15, .bold))
                .foregroundColor(Theme.textOnDarkSoft)
            PrimaryButton(L("pack.open"), systemImage: "sparkles", kind: .green, fontSize: 24) { open(type) }
            Button {
                album.logOddsView(type)
                withAnimation { showOdds = true }
            } label: {
                Label(L("pack.odds"), systemImage: "percent")
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.goldLight)
            }
            Spacer()
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: false)) { shakePack = 1 }
        }
    }

    private func revealing(_ r: PackOpenResult) -> some View {
        let item = r.cards[index]
        return VStack(spacing: 16) {
            Text(LF("pack.card_of", index + 1, r.cards.count))
                .font(Theme.font(16, .bold))
                .foregroundColor(Theme.textOnDarkSoft)
            let rare = item.card.rarity >= 4
            let rarityColor = Theme.rarityColor(item.card.rarity)
            ZStack {
                if item.card.rarity >= 5 && flipped {
                    BurstRays(color: rarityColor, rays: 16)
                        .frame(width: 420, height: 420)
                        .transition(.opacity)
                }
                CardBack(width: 220)
                    .shadow(color: rare ? rarityColor.opacity(0.9) : .clear, radius: 22)
                    .modifier(ShakeEffect(amount: 3, shakes: 5, animatableData: tease))
                    .opacity(flipped ? 0 : 1)
                CardView(card: item.card, owned: true, isNew: item.isNew, width: 220, foil: item.foil)
                    .overlay(rare ? HoloFoil().clipShape(RoundedRectangle(cornerRadius: 220 * 0.12, style: .continuous)) : nil)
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
                            .background(BurstRays(color: Theme.goldLight, rays: 12).frame(width: 220, height: 120).opacity(0.7))
                            .overlay(SparkBurst(trigger: newBurst, count: 16, color: Theme.goldLight, speed: 170))
                            .scaleEffect(newScale)
                    } else {
                        HStack(spacing: 6) {
                            Text(L("card.duplicate"))
                            Image(systemName: "star.fill").foregroundColor(Theme.coin)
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

            PrimaryButton(flipped ? L("common.next") : L("pack.flip"), systemImage: flipped ? "arrow.forward" : "arrow.triangle.2.circlepath",
                          kind: .primary) { advance(r) }
            Button(L("pack.skip")) {
                withAnimation { index = r.cards.count }
            }
            .font(Theme.font(15, .bold))
            .foregroundColor(Theme.textOnDarkSoft)
        }
    }

    private func summary(_ r: PackOpenResult) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                Text(L("pack.summary"))
                    .font(Theme.heading(26))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(Theme.goldLight)
                    .onAppear { celebrateSets(r) }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 12) {
                    ForEach(r.cards) { item in
                        VStack(spacing: 4) {
                            CardView(card: item.card, owned: true, isNew: item.isNew, width: 96, foil: item.foil)
                            if !item.isNew {
                                HStack(spacing: 2) {
                                    Image(systemName: "star.fill").foregroundColor(Theme.coin)
                                    Text("+\(item.starsGained)")
                                }
                                .font(Theme.font(12, .heavy))
                                .foregroundColor(Theme.textOnDark)
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)

                ForEach(r.completedSets, id: \.self) { setId in
                    let name = album.sets.first(where: { $0.id == setId })?.name ?? setId
                    Label(LF("pack.set_complete", name), systemImage: "checkmark.seal.fill")
                        .font(Theme.font(18, .heavy))
                        .foregroundColor(Theme.ink)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Theme.goldGradient))
                        .overlay(Capsule().strokeBorder(Theme.goldLight, lineWidth: 2))
                        .shadow(color: Theme.goldLight.opacity(0.8), radius: setBanner ? 16 : 0)
                        .offset(y: setBanner || reduceMotion ? 0 : -80)
                        .opacity(setBanner ? 1 : 0)
                        .overlay(SparkBurst(trigger: setConfetti, count: 80, speed: 420, confetti: true))
                }
                if r.albumCompleted {
                    Label(L("album.complete"), systemImage: "crown.fill")
                        .font(Theme.font(18, .heavy))
                        .foregroundColor(Theme.goldLight)
                }
                if !r.bonusReward.isEmpty {
                    RewardRow(reward: r.bonusReward, iconSize: 22, textColor: Theme.textOnDark)
                }

                VStack(spacing: 10) {
                    if let next = album.nextPendingPack {
                        PrimaryButton(LF("pack.open_next", economy.totalPendingPacks), systemImage: "rectangle.stack.fill",
                                      kind: .green, fullWidth: true) {
                            withAnimation {
                                result = nil
                                index = 0
                                flipped = false
                                packType = next
                            }
                        }
                    } else if !secondPackUsed && r.packType != .gold && ads.canOfferRewarded(.secondPack) {
                        PrimaryButton(L("pack.second_video"), systemImage: "play.rectangle.fill", kind: .blue, fullWidth: true) {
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
                    PrimaryButton(L("pack.to_album"), systemImage: "rectangle.stack.fill", kind: .gold, fullWidth: true) {
                        AppRouter.shared.collectionsSegment = .album
                        AppRouter.shared.homeTab = .album
                        onClose()
                    }
                    Button(L("common.close"), action: onClose)
                        .font(Theme.font(16, .bold))
                        .foregroundColor(Theme.textOnDarkSoft)
                }
                .padding(.horizontal, 30)
            }
            .padding(.bottom, 30)
        }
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

    /// Charge (900 ms) then burst, then the first card.
    private func open(_ type: PackType) {
        guard result == nil, chargeStart == nil, let r = album.openPendingPack(type) else { return }
        let best = r.cards.map(\.card.rarity).max() ?? 1
        chargeColor = Theme.rarityColor(best)
        shownStars = Double(max(0, economy.balance(.stars) - r.cards.reduce(0) { $0 + $1.starsGained }))
        SoundEngine.shared.play(.charge)
        Haptics.shared.play(.packCharge)
        chargeStart = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            SoundEngine.shared.play(.packOpen)
            flash = reduceMotion ? 0.4 : 0.85
            burst += 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
                withAnimation(.easeOut(duration: 0.25)) { flash = 0 }
            }
            chargeStart = nil
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                result = r
                index = 0
                flipped = false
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

    /// After the flip: 5 stars fanfare, NEW burst, or duplicate stars flying into the meter.
    private func celebrate(_ item: PackCardResult) {
        if item.card.rarity >= 5 { SoundEngine.shared.play(.fanfare) }
        if item.foil {
            // foil copy: an extra shimmer chime + double haptic
            SoundEngine.shared.play(.sparkle)
            Haptics.shared.success()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { Haptics.shared.light() }
        }
        if item.isNew {
            SoundEngine.shared.play(.sparkle)
            SoundEngine.shared.playStar(2)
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
                let arrive = reduceMotion ? 0.08 * Double(j) : 0.08 * Double(j) + 0.6
                DispatchQueue.main.asyncAfter(deadline: .now() + arrive) {
                    SoundEngine.shared.playStar(j % 3)
                    Haptics.shared.light()
                    withAnimation(.easeOut(duration: 0.15)) {
                        shownStars = base + Double(item.starsGained) * Double(j + 1) / Double(n)
                    }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08 * Double(n) + 0.7) { starFlight = nil }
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
