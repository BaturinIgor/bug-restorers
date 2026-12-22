//
//  GreenhouseView.swift
//  UI
//
//  «Теплица» (docs/16-greenhouse.md): full-screen greenhouse wing opened from the home medallion.
//  One screen, no scrolling: header (close, ribbon, nectar / petals / coins), herbarium bar with the next
//  milestone, a 3x3 grid of pots (locked pots show the next plot's price), bottom row (daily seed, herbarium,
//  petal exchange). Popups: seed picker (tier tabs, 8 seeds in a 4x2 grid), plot actions (water / video /
//  nectar / gems), herbarium (one tier per page, pager), petal exchange.
//  Animation: sway (repeatForever, only plants that are visible), sparkle on ready, watering can, harvest burst
//  + petals flying to the counter, a bug fluttering over ready rare flowers. The 1 s clock that moves the
//  timers and stages is a TimelineView paused when nothing grows.
//

import SwiftUI

struct GreenhouseView: View {
    @ObservedObject private var gh = Greenhouse.shared
    @ObservedObject private var economy = Economy.shared
    @ObservedObject private var storeService = StoreService.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Sheet: Equatable { case seeds(Int), actions(Int), herbarium, petals, kit }
    @State private var sheet: Sheet? = nil
    @State private var seedTier = 1
    @State private var watering: Int? = nil
    @State private var bursts: [Int: Int] = [:]
    @State private var flights: [GHFlight] = []
    @State private var frames: [String: CGRect] = [:]
    @State private var toast: String? = nil
    @State private var celebrate: Greenhouse.Harvest? = nil

    struct GHFlight: Identifiable {
        let id = UUID()
        let from: CGPoint
        let to: CGPoint
        let count: Int
        let color: Color
        let start = Date()
    }

    private var hasGrowing: Bool { gh.plots.contains { !$0.isEmpty } && gh.readyCount < gh.plots.filter { !$0.isEmpty }.count }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 700
            ZStack {
                VStack(spacing: compact ? 8 : 12) {
                    header
                    counters
                    herbariumBar
                    TimelineView(.animation(minimumInterval: 1, paused: !hasGrowing)) { tl in
                        grid(width: min(geo.size.width - 32, 520), compact: compact, now: tl.date)
                    }
                    .frame(maxHeight: .infinity)
                    bottomRow
                        .padding(.bottom, max(12, geo.safeAreaInsets.bottom > 0 ? 0 : 12))
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .frame(maxWidth: 560)
                ForEach(flights) { f in
                    GHFlyingIcons(from: f.from, to: f.to, count: f.count, start: f.start, color: f.color)
                }
                if let toast {
                    Text(toast)
                        .font(Theme.font(15, .heavy))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Capsule().fill(Color.black.opacity(0.72)))
                        .overlay(Capsule().strokeBorder(Theme.goldLight.opacity(0.8), lineWidth: 1.2))
                        .padding(.horizontal, 24)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, 96)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                        .allowsHitTesting(false)
                }
                popup
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            .coordinateSpace(name: "gh")
            .onPreferenceChange(GHFrameKey.self) { frames = $0 }
            // Shown in a fullScreenCover: the root tip host is under it, so the greenhouse draws its own.
            .overlay(InfoTipHost())
        }
        // Review r10: the backdrop sits outside the GeometryReader's clipped safe-area frame, so it fills the
        // status bar and home indicator areas too (it was clipped with the content: black bands top and bottom).
        .background(background)
        .onAppear {
            gh.rollover()
            gh.markIntroSeen()
        }
    }

    // MARK: Background

    private var background: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: "#1E3B2A"), Color(hex: "#2F5A3A"), Color(hex: "#203A2B")], startPoint: .top, endPoint: .bottom)
            if let bg = ["bg_greenhouse", "hall_greenhouse_restored"].first(where: { UIKitArt.has($0) }) {
                // Overlay on a zero-size-preference Color.clear: a scaledToFill image must never set the layout width.
                Color.clear
                    .overlay(KitImage(name: bg).scaledToFill())
                    .clipped()
                    .overlay(Color.black.opacity(bg == "bg_greenhouse" ? 0.1 : 0.35))
            } else {
                // glass panes of the greenhouse roof
                VStack(spacing: 0) {
                    ForEach(0..<6, id: \.self) { _ in
                        HStack(spacing: 0) {
                            ForEach(0..<4, id: \.self) { _ in
                                Rectangle().fill(Color.white.opacity(0.04)).border(Color(hex: "#C9A45C").opacity(0.25), width: 1)
                            }
                        }
                    }
                }
            }
            RadialGradient(colors: [Color(hex: "#FFF3C4").opacity(0.25), .clear], center: .top, startRadius: 10, endRadius: 420)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 8) {
            IconButton("xmark", size: 40, kind: .red) { dismiss() }
                .accessibilityLabel(Text(L("common.close")))
            Spacer(minLength: 4)
            // Review r10: white on the light glass roof was hard to read; a dark plate with a gold rim behind it.
            Text(L("gh.title"))
                .font(Theme.heading(24))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.8), radius: 0, x: 0, y: 2)
                .shadow(color: .black.opacity(0.6), radius: 3, x: 0, y: 0)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.black.opacity(0.5)))
                .overlay(Capsule().strokeBorder(Theme.goldFrameGradient, lineWidth: 1.2))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            // Balances the close button, so the title stays centred (the counters moved to their own row).
            Color.clear.frame(width: 40, height: 40).accessibilityHidden(true)
        }
    }

    /// Round 14: the two counters have names. They used to be two bare numbers next to the title and nobody
    /// knew which was nectar and which was petals; now a row of two equal pills "icon, name, number".
    private var counters: some View {
        HStack(spacing: 8) {
            counter(.nectar, gh.state.nectar).ghFrame("nectar")
                .infoTip(L("tip.nectar"), title: L("gh.nectar"), id: "gh_nectar")
            counter(.petal, gh.state.petals).ghFrame("petals")
                .infoTip(L("tip.petals"), title: L("gh.petals"), id: "gh_petals")
        }
        // Both pills share the height of the taller one (a long name takes two lines on iPhone SE).
        .fixedSize(horizontal: false, vertical: true)
    }

    private func counter(_ k: GHIcon.Kind, _ n: Int) -> some View {
        let name = k == .nectar ? L("gh.nectar") : L("gh.petals")
        return HStack(spacing: 4) {
            GHIcon(kind: k, size: 20)
            // 12 pt, never smaller and never "…": "Taç yaprakları" / "Blüten-blätter" wrap to a second line.
            Text(name)
                .font(Theme.font(12, .heavy))
                .foregroundColor(Theme.textOnDark)
                .lineLimit(ReadableLines.breakable(name) ? 2 : 1)
                .multilineTextAlignment(.leading)
                .allowsTightening(true)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Text("\(n)")
                .font(Theme.display(15))
                .monospacedDigit()
                .foregroundColor(.white)
                .lineLimit(1)
                .fixedSize()
                .layoutPriority(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, minHeight: 30, maxHeight: .infinity)
        .background(Capsule().fill(Color.black.opacity(0.5)))
        .overlay(Capsule().strokeBorder(Theme.goldFrameGradient, lineWidth: 1.2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(name))
        .accessibilityValue(Text("\(n)"))
    }

    // MARK: Seeds

    /// Free seeds in the pouch (all plants).
    private var freeSeedsTotal: Int { gh.state.seeds.values.reduce(0, +) }

    /// Round 14: with no seed in the pouch and today's free seed not taken yet, the first empty pot offers it
    /// right there ("Seed of the day ->") instead of sending the player to look for the tile at the bottom.
    private var offersSeedOfDay: Bool { freeSeedsTotal == 0 && gh.dailyGiftAvailable }

    private enum PulseTarget { case pot, gift, exchange, none }

    /// One pulsing element on the screen: the first empty pot, else the free seed tile, else the exchange tile.
    private var pulseTarget: PulseTarget {
        if reduceMotion { return .none }
        if firstEmpty != nil { return .pot }
        if gh.dailyGiftAvailable { return .gift }
        if gh.config.petalPacks.contains(where: { gh.state.petals >= $0.petals }) { return .exchange }
        return .none
    }

    // MARK: Herbarium bar

    private var herbariumBar: some View {
        Button {
            SoundEngine.shared.play(.click)
            Haptics.shared.tap()
            seedTier = max(1, (1...GreenhouseCatalog.tiers).last { gh.isTierOpen($0) } ?? 1)
            withAnimation(.spring(response: 0.3)) { sheet = .herbarium }
        } label: {
            HStack(spacing: 10) {
                Group {
                    if UIKitArt.has("gh_herbarium_book") { KitImage(name: "gh_herbarium_book") } else {
                        Image(systemName: "book.closed.fill").resizable().scaledToFit()
                            .foregroundStyle(Color(hex: "#7A4E12"), Theme.goldLight)
                            .padding(4)
                    }
                }
                .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(L("gh.herbarium"))
                            .font(Theme.heading(16))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)   // shrinks next to the reward note instead of "Herba…"
                        Spacer(minLength: 4)
                        if let m = gh.nextMilestone {
                            let note = LF("gh.next_reward", m.pages)
                            // Round 11: 12 pt never shrinks below ~11 pt; wraps to a second line instead.
                            Text(note)
                                .font(Theme.font(12, .heavy))
                                .foregroundColor(Theme.goldLight)
                                .multilineTextAlignment(.trailing)
                                .labelLines(note, 2, minScale: 0.9)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    ProgressBar(value: Double(gh.pagesDone) / Double(max(1, gh.pagesTotal)), height: 16,
                                label: "\(gh.pagesDone)/\(gh.pagesTotal)")
                }
                if let m = gh.nextMilestone {
                    rewardIcon(m.reward).frame(width: 36, height: 36)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black.opacity(0.5)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("\(L("gh.herbarium")) \(gh.pagesDone)/\(gh.pagesTotal)"))
    }

    @ViewBuilder private func rewardIcon(_ r: RewardBundle) -> some View {
        if !r.skins.isEmpty, UIKitArt.has("gh_bee_medallion") {
            KitImage(name: "gh_bee_medallion")
        } else if r.packCount(.gold) > 0, UIKitArt.has("ui_pack_gold") {
            KitImage(name: "ui_pack_gold")
        } else if r.gems > 0 {
            GemIcon(size: 26)
        } else if UIKitArt.has("ui_chest_small") {
            KitImage(name: "ui_chest_small")
        } else {
            PaintedGlyph(systemName: "gift.fill").font(.system(size: 22)).foregroundColor(Theme.goldLight)
        }
    }

    // MARK: Grid

    private func grid(width: CGFloat, compact: Bool, now: Date) -> some View {
        let maxSlots = gh.config.maxPlots
        let cols = 3
        let rows = Int((Double(maxSlots) / Double(cols)).rounded(.up))
        let cell = width / CGFloat(cols)
        return GeometryReader { g in
            // Review round 12: the rows share the whole height down to the floor (was: a block of cell-high rows
            // in the middle with ~35 % empty floor under it); pots grow up to the full cell width.
            let h = min(cell * 1.6, g.size.height / CGFloat(max(1, rows)))
            let size = min(cell, h / 1.12)
            VStack(spacing: 0) {
                ForEach(0..<rows, id: \.self) { r in
                    HStack(spacing: 0) {
                        ForEach(0..<cols, id: \.self) { c in
                            let i = r * cols + c
                            if i < maxSlots {
                                // Bottom-aligned: open and locked plots stand on the same line (locked ones sat
                                // ~0.3 of a cell higher, Igor build 103).
                                plotCell(i, size: size, now: now)
                                    .frame(width: size, height: size * 1.1, alignment: .bottom)
                                    .frame(width: cell, height: h, alignment: .bottom)
                            }
                        }
                    }
                    // Painted shelf (art 458) under each row of three pots: the plank's top face is the line the
                    // pots stand on, the brackets hang below it behind the next row.
                    .background(alignment: .bottom) {
                        if UIKitArt.has("gh_shelf") {
                            let sw = cell * CGFloat(cols) * 0.97
                            let sh = sw * 268 / 1024
                            KitImage(name: "gh_shelf")
                                .frame(width: sw, height: sh)
                                .offset(y: sh * 0.80)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    .zIndex(Double(rows - r))
                }
            }
            .padding(.bottom, UIKitArt.has("gh_shelf") ? cell * CGFloat(cols) * 0.97 * 268 / 1024 * 0.5 : 0)
            .frame(width: g.size.width, height: g.size.height, alignment: .bottom)
        }
    }

    @ViewBuilder private func plotCell(_ i: Int, size: CGFloat, now: Date) -> some View {
        if i >= gh.plotCount {
            lockedPlot(i, size: size)
        } else {
            let plot = gh.plots[i]
            let p = plot.plant.flatMap { GreenhouseCatalog.plant($0) }
            let stage = GreenhouseRules.stage(plot, now: now)
            let ready = p != nil && gh.isReady(i)
            Button { tapPlot(i) } label: {
                ZStack(alignment: .bottom) {
                    // soft glow under a ready plant
                    if ready {
                        Ellipse().fill(RadialGradient(colors: [Theme.goldLight.opacity(0.55), .clear], center: .center,
                                                      startRadius: 2, endRadius: size * 0.5))
                            .frame(width: size, height: size * 0.6)
                            .offset(y: -size * 0.3)
                    }
                    GHPot(ready: ready, size: size * 0.62)
                    if let p {
                        GHPlantArt(plant: p, stage: stage, size: size * 0.78)
                            .modifier(GHSway(active: stage >= 2, seed: i))
                            .offset(y: -size * 0.28)
                            .transition(.scale(scale: 0.3, anchor: .bottom).combined(with: .opacity))
                            .id("\(p.id)-\(stage)")
                        if ready {
                            GHReadySparkle(size: size * 0.8).offset(y: -size * 0.55)
                            if p.tier >= 4 { GHVisitorBug(size: size * 0.24).offset(y: -size * 0.78) }
                        }
                    } else {
                        // Round 14: the painted seed over an empty pot says what goes there; the painted plus
                        // (review round 12) stays as its badge.
                        emptyPotMark(size: size)
                            .offset(y: -size * 0.42)
                            .juicePulse(i == firstEmpty && pulseTarget == .pot, amount: 0.05, period: 1.4)
                    }
                    if p == nil, i == firstEmpty, offersSeedOfDay {
                        seedOfDayPill(width: size * 0.92)
                            .offset(y: size * 0.04)
                    } else {
                        statusPill(i, plot: plot, plant: p, ready: ready, now: now, width: size * 0.74)
                            .offset(y: size * 0.04)
                    }
                    if watering == i {
                        GHWateringCan(size: size * 0.42)
                            .offset(x: size * 0.18, y: -size * 0.7)
                            .transition(.opacity)
                    }
                    SparkBurst(trigger: bursts[i] ?? 0, count: 16, color: Color(hex: "#FFB3D1"), speed: 160)
                        .frame(width: size, height: size)
                        .offset(y: -size * 0.3)
                }
                .frame(width: size, height: size * 1.1)
                .ghFrame("plot\(i)")
            }
            .buttonStyle(GHPressStyle())
            .accessibilityLabel(Text(a11y(i, plant: p, ready: ready)))
        }
    }

    private var firstEmpty: Int? { gh.plots.firstIndex { $0.isEmpty } }

    /// Seed (gh_icon_seed) with the painted plus as a corner badge; the plus alone when the seed art is missing.
    @ViewBuilder private func emptyPotMark(size: CGFloat) -> some View {
        if UIKitArt.has("gh_icon_seed") {
            KitImage(name: "gh_icon_seed")
                .frame(width: size * 0.3, height: size * 0.36)
                .shadow(color: .black.opacity(0.35), radius: 2, y: 2)
                .overlay(alignment: .bottomTrailing) {
                    KitImage(name: "ui_round_plus")
                        .frame(width: size * 0.2, height: size * 0.2)
                        .directionalOffset(x: size * 0.1, y: size * 0.03)
                }
        } else {
            KitImage(name: "ui_round_plus")
                .frame(width: size * 0.34, height: size * 0.34)
        }
    }

    /// "Seed of the day ->" under the first empty pot: 12 pt, two lines when the phrase is long, one fixed width.
    private func seedOfDayPill(width: CGFloat) -> some View {
        Text(L("gh.seed_today_go"))
            .font(Theme.display(12))
            .foregroundColor(.white)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .frame(width: width)
            .frame(minHeight: 22)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.greenDark))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.goldLight.opacity(0.9), lineWidth: 1))
    }

    /// One fixed width for every state (time ticking, "Harvest", "Plant"): the pill never resizes under the pot.
    @ViewBuilder private func statusPill(_ i: Int, plot: GreenhousePlot, plant: GreenhousePlant?, ready: Bool, now: Date,
                                         width: CGFloat) -> some View {
        if ready {
            pill(L("gh.harvest"), fill: Theme.green, width: width)
        } else if plant != nil, let r = plot.readyAt {
            pill(TimeFormat.short(Int(max(0, r.timeIntervalSince(now)).rounded(.up))), fill: Color.black.opacity(0.6),
                 drop: !plot.watered, width: width)
        } else {
            pill(L("gh.plant_action"), fill: Color(hex: "#8C5A2B"), width: width)
        }
    }

    private func pill(_ text: String, fill: Color, drop: Bool = false, width: CGFloat) -> some View {
        HStack(spacing: 3) {
            if drop { PaintedGlyph(systemName: "drop.fill").font(.system(size: 10, weight: .bold)) }
            Text(text)
                .font(Theme.display(13))
                .monospacedDigit()
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.9)
                .allowsTightening(true)
        }
        .padding(.horizontal, 6)
        // Round 11: one width for every state, but a long word widens the pill instead of shrinking to 8 pt.
        .frame(minWidth: width, minHeight: 22)
        .fixedSize()
        .background(Capsule().fill(fill))
        .overlay(Capsule().strokeBorder(Theme.goldLight.opacity(0.8), lineWidth: 1))
    }

    private func lockedPlot(_ i: Int, size: CGFloat) -> some View {
        let isNext = i == gh.plotCount
        let price = gh.nextPlot
        let levelOK = price.map { economy.maxLevel >= $0.level } ?? false
        return Button {
            guard isNext, let price else { return }
            if !levelOK {
                show(LF("gh.plot_level", price.level))
            } else if gh.buyPlot() {
                SoundEngine.shared.play(.coin)
                Haptics.shared.success()
                bursts[i, default: 0] += 1
            } else {
                show(L("gh.no_coins"))
            }
        } label: {
            ZStack(alignment: .bottom) {
                // Review round 12: a locked plot is the full, opaque pot (desaturated) with a painted lock badge,
                // not a half-transparent "ghost" that looked like a render glitch.
                GHPot(ready: false, size: size * 0.62).saturation(isNext ? 0.6 : 0.3)
                KitImage(name: UIKitArt.has("ui_badge_lock") ? "ui_badge_lock" : "ic_lock")
                    .frame(width: size * 0.28, height: size * 0.28)
                    .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
                    .offset(y: -size * 0.4)
                if isNext, let price {
                    HStack(spacing: 3) {
                        if levelOK {
                            CoinIcon(size: 14)
                            Text(CoinLabel.grouped(price.coins))
                        } else {
                            Text(LF("gh.plot_level", price.level))
                        }
                    }
                    .font(Theme.display(13))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)
                    .padding(.horizontal, 8)
                    .frame(height: 22)
                    .fixedSize()
                    .background(Capsule().fill(levelOK ? Theme.greenDark : Color.black.opacity(0.55)))
                    .overlay(Capsule().strokeBorder(Theme.goldLight.opacity(0.8), lineWidth: 1))
                    .offset(y: size * 0.04)
                }
            }
            .frame(width: size, height: size * 1.1)
        }
        .buttonStyle(GHPressStyle())
        .disabled(!isNext)
        .accessibilityLabel(Text(L("gh.plot_buy")))
    }

    // MARK: Bottom row

    private var bottomRow: some View {
        HStack(spacing: 8) {
            bottomTile(art: "gh_seed_gift", symbol: "gift.fill", title: L("gh.daily_gift"),
                       active: gh.dailyGiftAvailable, pulses: pulseTarget == .gift) {
                if let p = gh.claimDailyGift() {
                    SoundEngine.shared.play(.packOpen)
                    Haptics.shared.success()
                    show(LF("gh.gift_claimed", L(p.nameKey)))
                } else {
                    show(L("gh.gift_tomorrow"))
                }
            }
            bottomTile(art: "gh_herbarium_book", symbol: "book.closed.fill", title: L("gh.herbarium"), active: false) {
                seedTier = 1
                withAnimation(.spring(response: 0.3)) { sheet = .herbarium }
            }
            bottomTile(art: "gh_icon_petal", symbol: "camera.macro", title: L("gh.exchange"),
                       active: gh.config.petalPacks.contains { gh.state.petals >= $0.petals },
                       pulses: pulseTarget == .exchange) {
                withAnimation(.spring(response: 0.3)) { sheet = .petals }
            }
            // IAP greenhouse_kit: only once the App Store returned the product.
            if storeService.isOnSale(.greenhouseKit) {
                bottomTile(art: "gh_seed_t5", symbol: "leaf.fill", title: L("gh.kit_tile"), active: false) {
                    Analytics.log(name: "greenhouse_kit_open", params: [:])
                    withAnimation(.spring(response: 0.3)) { sheet = .kit }
                }
            }
        }
    }

    private func bottomTile(art: String, symbol: String, title: String, active: Bool, pulses: Bool = false,
                            action: @escaping () -> Void) -> some View {
        Button {
            SoundEngine.shared.play(.click)
            Haptics.shared.tap()
            action()
        } label: {
            VStack(spacing: 4) {
                Group {
                    if UIKitArt.has(art) { KitImage(name: art) } else {
                        PaintedGlyph(systemName: symbol).font(.system(size: 22, weight: .bold)).foregroundColor(Theme.goldLight)
                    }
                }
                .frame(width: 34, height: 34)
                Text(title)
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .frame(height: 32)
                    .padding(.horizontal, 6)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black.opacity(0.5)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(active ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.white.opacity(0.25)), lineWidth: active ? 2 : 1))
            .overlay(alignment: .topTrailing) { if active { BadgeMark(value: .dot).offset(x: 3, y: -3) } }
            // Round 14: at most one pulsing element on the screen (`pulseTarget`); the dot still marks the tile.
            .juicePulse(active && pulses, amount: 0.03, period: 1.5)
        }
        .buttonStyle(.plain)
    }

    // MARK: Actions

    private func tapPlot(_ i: Int) {
        Haptics.shared.tap()
        if gh.isReady(i) {
            harvest(i)
        } else if gh.plots[i].isEmpty {
            if i == firstEmpty, offersSeedOfDay, let gift = gh.claimDailyGift() {
                // "Seed of the day ->": take today's free seed and open the picker on its tier, ready to plant.
                SoundEngine.shared.play(.packOpen)
                Haptics.shared.success()
                show(LF("gh.gift_claimed", L(gift.nameKey)))
                seedTier = gift.tier
                withAnimation(.spring(response: 0.3)) { sheet = .seeds(i) }
                return
            }
            seedTier = (1...GreenhouseCatalog.tiers).last { gh.isTierOpen($0) } ?? 1
            SoundEngine.shared.play(.click)
            withAnimation(.spring(response: 0.3)) { sheet = .seeds(i) }
        } else {
            SoundEngine.shared.play(.click)
            withAnimation(.spring(response: 0.3)) { sheet = .actions(i) }
        }
    }

    private func harvest(_ i: Int) {
        guard let h = gh.harvest(i) else { return }
        SoundEngine.shared.play(.coin)
        Haptics.shared.success()
        bursts[i, default: 0] += 1
        if let from = frames["plot\(i)"] {
            let c = CGPoint(x: from.midX, y: from.midY - from.height * 0.2)
            if let to = frames["petals"], h.petals > 0 {
                flights.append(GHFlight(from: c, to: CGPoint(x: to.minX + 14, y: to.midY), count: min(8, h.petals), color: Color(hex: "#F58AB8")))
            }
            if let to = frames["nectar"], h.nectar > 0 {
                flights.append(GHFlight(from: c, to: CGPoint(x: to.minX + 14, y: to.midY), count: min(6, h.nectar), color: Color(hex: "#FFC94A")))
            }
            let ids = flights.map(\.id)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { flights.removeAll { ids.contains($0.id) } }
        }
        if let v = h.visitor {
            show(LF("gh.visitor_got", v.reward.summaryText))
        } else if !h.milestones.isEmpty {
            show(L("gh.milestone"))
        } else if h.pageCompleted {
            show(LF("gh.page_done", L("gh.plant.\(h.plant)")))
        }
    }

    private func water(_ i: Int) {
        guard gh.water(i) else { return }
        SoundEngine.shared.play(.click)
        Haptics.shared.light()
        withAnimation(.easeOut(duration: 0.2)) { watering = i }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) {
            withAnimation(.easeIn(duration: 0.25)) { if watering == i { watering = nil } }
        }
    }

    private func show(_ text: String) {
        withAnimation(.easeOut(duration: 0.2)) { toast = text }
        let t = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            withAnimation(.easeIn(duration: 0.25)) { if toast == t { toast = nil } }
        }
    }

    private func close() { withAnimation(.easeOut(duration: 0.2)) { sheet = nil } }

    private func a11y(_ i: Int, plant: GreenhousePlant?, ready: Bool) -> String {
        guard let plant else {
            if i == firstEmpty, offersSeedOfDay { return "\(LF("gh.a11y_empty", i + 1)), \(L("gh.daily_gift"))" }
            return LF("gh.a11y_empty", i + 1)
        }
        return "\(L(plant.nameKey)), \(ready ? L("gh.harvest") : TimeFormat.short(Int(gh.secondsLeft(i))))"
    }

    // MARK: Popups

    @ViewBuilder private var popup: some View {
        switch sheet {
        case .some(.seeds(let i)):
            Popup(title: L("gh.choose_seed"), onClose: close) { GHSeedPicker(plot: i, tier: $seedTier) { id in
                if gh.plant(id, in: i) {
                    SoundEngine.shared.play(.click)
                    Haptics.shared.success()
                    close()
                    water(i)
                } else {
                    show(L("gh.no_coins"))
                }
            } }
        case .some(.actions(let i)):
            Popup(title: gh.plots[ghSafe: i]?.plant.map { L("gh.plant.\($0)") } ?? L("gh.title"), onClose: close) {
                GHPlotActions(index: i, onWater: { close(); water(i) }, onDone: { msg in
                    close()
                    if let msg { show(msg) }
                })
            }
        case .some(.herbarium):
            Popup(title: L("gh.herbarium"), onClose: close) { GHHerbarium(tier: $seedTier) }
        case .some(.petals):
            Popup(title: L("gh.exchange"), onClose: close) { GHPetalExchange { msg in show(msg) } }
        case .some(.kit):
            Popup(title: L("product.greenhouse_kit"), onClose: close) {
                GHKitOffer {
                    close()
                    show(L("gh.kit_bought"))
                }
            }
        case .none:
            EmptyView()
        }
    }
}

/// Press: shrink 0.95 for 80 ms.
struct GHPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

extension Array {
    subscript(ghSafe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

extension RewardBundle {
    /// "+5 💎"-free short text for toasts: "5 gems", "rare pack".
    var summaryText: String {
        var parts: [String] = []
        if gems > 0 { parts.append("+\(CoinLabel.grouped(gems)) \(L("gh.gems_short"))") }
        if coins > 0 { parts.append("+\(CoinLabel.grouped(coins)) \(L("gh.coins_short"))") }
        if blestki > 0 { parts.append("+\(blestki) \(L("gh.blestki_short"))") }
        if packs.values.reduce(0, +) > 0 { parts.append(L("gh.pack_short")) }
        return parts.joined(separator: ", ")
    }
}

// MARK: - Seed picker

struct GHSeedPicker: View {
    let plot: Int
    @Binding var tier: Int
    let onPick: (String) -> Void
    @ObservedObject private var gh = Greenhouse.shared
    @ObservedObject private var economy = Economy.shared

    var body: some View {
        VStack(spacing: 12) {
            GHTierTabs(tier: $tier)
            // Same height for every tier (locked ones too): an invisible copy of the fullest tier's grid
            // reserves the space, so the popup never jumps when tabs switch.
            ZStack(alignment: .top) {
                grid(Self.fullestTier).hidden().accessibilityHidden(true)
                if gh.isTierOpen(tier) {
                    grid(tier)
                } else {
                    // Locked: the tier's own seeds greyed out under the lock note, so the popup keeps its height
                    // (it used to stretch to the whole screen, Igor build 103).
                    grid(tier)
                        .saturation(0)
                        .opacity(0.35)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .overlay { lockedTier }
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 20)
    }

    private static var fullestTier: Int {
        (1...GreenhouseCatalog.tiers).max(by: { GreenhouseCatalog.plants(tier: $0).count < GreenhouseCatalog.plants(tier: $1).count }) ?? 1
    }

    private func grid(_ t: Int) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(GreenhouseCatalog.plants(tier: t)) { p in seedTile(p) }
        }
    }

    private var lockedTier: some View {
        VStack(spacing: 8) {
            PaintedGlyph(systemName: "lock.fill").font(.system(size: 30, weight: .bold)).foregroundColor(Theme.goldDark)
            Text(LF("gh.tier_locked", gh.config.tier(tier).unlockPages, L("gh.tier.\(tier - 1)")))
                .font(Theme.font(14, .heavy))
                .foregroundColor(Theme.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.cream.opacity(0.95)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.goldDark.opacity(0.6), lineWidth: 1.5))
        .shadow(color: .black.opacity(0.2), radius: 6, y: 3)
        .padding(.horizontal, 10)
    }

    private func seedTile(_ p: GreenhousePlant) -> some View {
        let free = gh.freeSeeds(p.id)
        let price = gh.seedPrice(p)
        let afford = free > 0 || economy.coins >= price
        let done = gh.isPageDone(p)
        return Button { onPick(p.id) } label: {
            VStack(spacing: 2) {
                ZStack(alignment: .topTrailing) {
                    Group {
                        if UIKitArt.has(p.seedArt) {
                            KitImage(name: p.seedArt).overlay(GHPlantArt(plant: p, stage: 3, size: 30).offset(y: -2))
                        } else {
                            GHPlantArt(plant: p, stage: 3, size: 48)
                        }
                    }
                    .frame(width: 48, height: 48)
                    if done {
                        PaintedGlyph(systemName: "checkmark.seal.fill").font(.system(size: 14)).foregroundColor(Theme.green)
                            .background(Circle().fill(Color.white).padding(2))
                    }
                }
                // A one-word name ("Колокольчик", "Одуванчик") stays on one line and shrinks; it used to
                // break mid-word ("Колокольч/ик"). Names with a space may take two lines.
                let name = L(p.nameKey)
                // Three columns leave room for every name at one size (no tile shrinks its own name).
                Text(name)
                    .font(Theme.font(13, .heavy))
                    .foregroundColor(Theme.ink)
                    .lineLimit(2)
                    // 13 -> 12 pt at most: two 13 pt lines are ~31 pt, over the 30 pt slot, which cut the name to
                    // one line with "..." (and a long one-word name had no way to fit).
                    .minimumScaleFactor(0.93)
                    .allowsTightening(true)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .frame(height: 30)
                HStack(spacing: 2) {
                    if free > 0 {
                        Text("\(L("gh.free_seed")) ×\(free)")
                    } else {
                        CoinIcon(size: 12)
                        Text(CoinLabel.grouped(price))
                    }
                }
                .font(Theme.display(12))
                .foregroundColor(.white)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.9)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .frame(minHeight: 20)
                .fixedSize(horizontal: false, vertical: true)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(free > 0 ? Theme.green : (afford ? Theme.goldDark : Color.gray)))
                Text(TimeFormat.short(Int(GreenhouseRules.growSeconds(p, config: gh.config))))
                    .font(Theme.font(12, .bold))
                    .minimumScaleFactor(0.9)
                    .foregroundColor(Theme.inkSoft)
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(6)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.55)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.goldDark.opacity(0.5), lineWidth: 1))
            .mutedWhen(!afford)
        }
        .buttonStyle(GHPressStyle())
        .accessibilityLabel(Text(L(p.nameKey)))
    }
}

struct GHTierTabs: View {
    @Binding var tier: Int
    @ObservedObject private var gh = Greenhouse.shared

    /// Two centred rows (3 + 2): five tabs in one row squeezed "Оранжерея" to "Оран…" on a phone.
    var body: some View {
        let all = Array(1...GreenhouseCatalog.tiers)
        let first = Array(all.prefix(3)), second = Array(all.dropFirst(3))
        VStack(spacing: 6) {
            HStack(spacing: 6) { ForEach(first, id: \.self) { tab($0) } }
            if !second.isEmpty {
                HStack(spacing: 6) { ForEach(second, id: \.self) { tab($0) } }
                    .padding(.horizontal, CGFloat(first.count - second.count) * 28)
            }
        }
    }

    private func tab(_ t: Int) -> some View {
        Button {
            SoundEngine.shared.play(.click)
            withAnimation(.easeOut(duration: 0.2)) { tier = t }
        } label: {
            Text(L("gh.tier.\(t)"))
                .lineLimit(1)
                .minimumScaleFactor(0.93)   // 12 pt floor; was "..." in long languages on SE
                .allowsTightening(true)
            .font(Theme.font(13, .heavy))
            .foregroundColor(t == tier ? .white : Theme.ink)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 32)
            .background(Capsule().fill(t == tier ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.white.opacity(0.5))))
            .overlay(Capsule().strokeBorder(Theme.goldDark.opacity(t == tier ? 0 : 0.35), lineWidth: 1))
            .overlay(alignment: .topTrailing) {
                if !gh.isTierOpen(t) {
                    PaintedGlyph(systemName: "lock.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(Theme.goldDark))
                        .offset(x: 2, y: -6)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Plot actions

/// Plant care: a compact header (plant art, timer, growth bar, herbarium page) and one explained row per
/// speed-up (water / video / nectar / gems), each with a price button that shows its currency.
struct GHPlotActions: View {
    let index: Int
    let onWater: () -> Void
    let onDone: (String?) -> Void
    @ObservedObject private var gh = Greenhouse.shared
    @ObservedObject private var economy = Economy.shared
    @ObservedObject private var ads = AdsService.shared

    var body: some View {
        let plot = gh.plots[ghSafe: index] ?? GreenhousePlot()
        let p = plot.plant.flatMap { GreenhouseCatalog.plant($0) }
        VStack(spacing: 8) {
            if let p { header(p, plot: plot) }
            waterRow(plot)
            adRow
            nectarRow
            finishRow
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 16)
    }

    private func header(_ p: GreenhousePlant, plot: GreenhousePlot) -> some View {
        HStack(spacing: 10) {
            GHPlantArt(plant: p, stage: max(1, gh.stage(index)), size: 72)
                .modifier(GHSway(active: true, seed: index))
            VStack(alignment: .leading, spacing: 5) {
                if let r = plot.readyAt {
                    TimerLabel(until: r, prefix: L("gh.ready_in"), font: Theme.font(15, .heavy), color: Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    TimelineView(.periodic(from: .now, by: 1)) { tl in
                        ProgressBar(value: GreenhouseRules.progress(plot, now: tl.date), height: 16)
                    }
                    .frame(height: 16)
                }
                let page = LF("gh.page_progress", min(gh.harvests(p.id), gh.need(p)), gh.need(p))
                Text(page)
                    .font(Theme.font(13, .heavy))
                    .foregroundColor(Theme.inkSoft)
                    .labelLines(page, 2, minScale: 0.92)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .glossyTile(.green, cornerRadius: 16)
    }

    // Water: free, once per plant, cuts `water_cut` of the whole grow time.
    private func waterRow(_ plot: GreenhousePlot) -> some View {
        let ok = gh.canWater(index)
        var minutes = 0
        if let a = plot.plantedAt, let r = plot.readyAt {
            minutes = max(1, Int((r.timeIntervalSince(a) * max(0, min(0.9, gh.config.waterCut)) / 60).rounded()))
        }
        let detail = plot.watered ? L("gh.watered") : "\(LF("gh.faster", minutes)). \(L("gh.water_note"))"
        return GHActionRow(title: L("gh.water"), detail: detail, kind: .green, enabled: ok, action: onWater) {
            GHWaterDrop(size: 44)
        } price: {
            PaintedGlyph(systemName: plot.watered ? "checkmark" : "drop.fill")
                .font(.system(size: 16, weight: .heavy))
            Text(L("gh.free_seed"))
        }
    }

    // Rewarded video: −`ad_skip_min`, `ad_daily_cap` a day.
    private var adRow: some View {
        let detail = "\(LF("gh.faster", gh.config.adSkipMin)). \(LF("gh.ads_left", gh.adSkipsLeft))"
        return GHActionRow(title: L("gh.ad_title"), detail: detail, kind: .primary, enabled: adOK, action: {
            AdsService.shared.showRewarded(.greenhouseGrow) { ok in
                if ok, gh.adSkip(index) { onDone(nil) }
            }
        }) {
            GHArtIcon(names: ["it_icon_ad_clapper"], symbol: "play.rectangle.fill", size: 44)
        } price: {
            GHArtIcon(names: ["it_icon_ad_clapper"], symbol: "play.rectangle.fill", size: 22)
            Text(L("gh.watch"))
        }
    }

    // Nectar: −`nectar_skip_min` for `nectar_per_skip` nectar.
    private var nectarRow: some View {
        let price = max(1, gh.config.nectarPerSkip)
        let short = price - gh.state.nectar
        return GHActionRow(title: L("gh.nectar"), detail: LF("gh.faster", gh.config.nectarSkipMin),
                           hint: short > 0 ? LF("gh.short_by", short) : nil,
                           kind: .gold, enabled: gh.canNectarSkip, action: {
            if gh.nectarSkip(index) { onDone(LF("gh.nectar_used", gh.config.nectarSkipMin)) }
        }) {
            GHIcon(kind: .nectar, size: 40).frame(width: 44, height: 44)
        } price: {
            GHIcon(kind: .nectar, size: 22)
            Text("\(price)")
        }
    }

    // Gems: finish now (always tappable: a short balance shows the "not enough gems" toast as before).
    private var finishRow: some View {
        let cost = gh.gemCost(index)
        let short = cost - economy.gems
        return GHActionRow(title: L("gh.finish"), detail: L("gh.finish_desc"),
                           hint: short > 0 ? LF("gh.short_by", short) : nil,
                           kind: .blue, enabled: short <= 0, tappableWhenOff: true, action: {
            if gh.finishWithGems(index) { onDone(nil) } else { onDone(L("gh.no_gems")) }
        }) {
            GHArtIcon(names: ["gems_2", "it_gem"], symbol: "bolt.fill", size: 44)
        } price: {
            GHArtIcon(names: ["it_gem"], symbol: "diamond.fill", size: 22)
            Text(CoinLabel.grouped(cost))
        }
    }

    private var adOK: Bool { gh.adSkipsLeft > 0 && ads.canOfferRewarded(.greenhouseGrow) }
}

/// One explained action: art, title, short explanation (and a red "not enough" hint), and a coloured price
/// button with its currency icon. Greyed when it can't be used.
struct GHActionRow<Icon: View, Price: View>: View {
    let title: String
    let detail: String
    let hint: String?
    let kind: ButtonKind
    let enabled: Bool
    let tappableWhenOff: Bool
    let action: () -> Void
    let icon: Icon
    let price: Price

    init(title: String, detail: String, hint: String? = nil, kind: ButtonKind, enabled: Bool,
         tappableWhenOff: Bool = false, action: @escaping () -> Void,
         @ViewBuilder icon: () -> Icon, @ViewBuilder price: () -> Price) {
        self.title = title
        self.detail = detail
        self.hint = hint
        self.kind = kind
        self.enabled = enabled
        self.tappableWhenOff = tappableWhenOff
        self.action = action
        self.icon = icon()
        self.price = price()
    }

    var body: some View {
        // Igor (iPhone 16): with the price button beside the text, the text column got ~60 pt and words
        // broke mid-word ("Карточ/ки"). Now the text takes the full row width and the fixed-width price
        // button sits under it on the right, next to the "short by N" hint.
        HStack(alignment: .top, spacing: 10) {
            icon
                .frame(width: 46, height: 46)
                .shadow(color: .black.opacity(0.2), radius: 1.5, y: 1.5)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.ink)
                    .labelLines(title, 2, minScale: 0.75)
                Text(detail)
                    .font(Theme.font(13, .bold))
                    .foregroundColor(Theme.inkSoft)
                    .labelLines(detail, 2, minScale: 0.9)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    if let hint {
                        Text(hint)
                            .font(Theme.font(12, .heavy))
                            .foregroundColor(Theme.redDark)
                            .labelLines(hint, 2, minScale: 0.9)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    Button {
                        SoundEngine.shared.play(.click)
                        Haptics.shared.tap()
                        action()
                    } label: {
                        // One fixed width for every row's price (water / video / nectar / gems), whatever the label.
                        HStack(spacing: 4) { price }
                            .frame(width: 76)
                    }
                    .buttonStyle(BulgeButtonStyle(kind: kind, fullWidth: false, fontSize: 16))
                    // Round 14: same pill, toned down (a grey pill read as broken).
                    .mutedWhen(!enabled)
                    .disabled(!enabled && !tappableWhenOff)
                    .fixedSize()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .glossyTile(.cream, cornerRadius: 14)
    }
}

/// First painted icon that exists, else an SF symbol.
struct GHArtIcon: View {
    let names: [String]
    let symbol: String
    var size: CGFloat

    var body: some View {
        if let art = names.first(where: { UIKitArt.has($0) }) {
            KitImage(name: art).frame(width: size, height: size)
        } else {
            Image(systemName: symbol)
                .resizable().scaledToFit()
                .foregroundColor(Theme.goldDark)
                .frame(width: size * 0.8, height: size * 0.8)
                .frame(width: size, height: size)
        }
    }
}

/// Water drop badge for the "water" row (painted watering can when present).
struct GHWaterDrop: View {
    var size: CGFloat

    var body: some View {
        if UIKitArt.has("gh_watering_can") {
            KitImage(name: "gh_watering_can").frame(width: size, height: size)
        } else {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Color(hex: "#BFE6FF"), Color(hex: "#4A9BE0")], startPoint: .top, endPoint: .bottom))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.7), lineWidth: 2))
                PaintedGlyph(systemName: "drop.fill")
                    .font(.system(size: size * 0.48, weight: .bold))
                    .shadow(color: Color(hex: "#2B6CB0").opacity(0.6), radius: 0, x: 0, y: 1)
            }
            .frame(width: size, height: size)
        }
    }
}

// MARK: - Herbarium

struct GHHerbarium: View {
    @Binding var tier: Int
    @ObservedObject private var gh = Greenhouse.shared

    var body: some View {
        VStack(spacing: 10) {
            GHTierTabs(tier: $tier)
            TabView(selection: $tier) {
                ForEach(1...GreenhouseCatalog.tiers, id: \.self) { t in
                    page(t).tag(t)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 252)
            if let m = gh.nextMilestone {
                Text(LF("gh.next_reward", m.pages))
                    .font(Theme.font(13, .heavy))
                    .foregroundColor(Theme.inkSoft)
            }
            Text(L("gh.final_reward"))
                .font(Theme.font(12, .heavy))
                .foregroundColor(Theme.goldDark)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 18)
    }

    private func page(_ t: Int) -> some View {
        ZStack {
            // Plain parchment: the painted page art has its own slot frames that never lined up with the grid
            // (Igor: "криво"); every plant now gets one even card of its own.
            RoundedRectangle(cornerRadius: 10)
                .fill(LinearGradient(colors: [Color(hex: "#F8EED6"), Color(hex: "#EBDDB8")], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(hex: "#C9A45C"), lineWidth: 1.5))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(GreenhouseCatalog.plants(tier: t)) { p in
                    let done = gh.isPageDone(p)
                    let n = gh.harvests(p.id)
                    VStack(spacing: 2) {
                        GHPlantArt(plant: p, stage: n > 0 ? 3 : 2, size: 46)
                            .saturation(n > 0 ? 1 : 0)
                            .opacity(n > 0 ? 1 : 0.35)
                            .overlay(alignment: .topTrailing) {
                                if done { PaintedGlyph(systemName: "checkmark.seal.fill").foregroundColor(Theme.green).font(.system(size: 14)) }
                            }
                        let name = n > 0 ? L(p.nameKey) : "?"
                        Text(name)
                            .font(Theme.font(12, .heavy))
                            .foregroundColor(Theme.ink)
                            .labelLines(name, 2, minScale: 0.9)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 2)
                            .frame(minHeight: 32)
                        Text("\(min(n, gh.need(p)))/\(gh.need(p))")
                            .font(Theme.display(12))
                            .foregroundColor(done ? Theme.greenDark : Theme.inkSoft)
                    }
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, minHeight: 112, maxHeight: 112)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(done ? 0.55 : 0.35)))
                    .overlay(RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(done ? Theme.green.opacity(0.7) : Color(hex: "#C9A45C").opacity(0.6), lineWidth: done ? 1.5 : 1))
                }
            }
            .padding(10)
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal, 2)
    }
}

// MARK: - Gardener's kit (IAP greenhouse_kit)

/// The kit offer: painted seed art on a sunburst, what it holds and the App Store buy button.
struct GHKitOffer: View {
    let onBought: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                if UIKitArt.has("ui_sunburst") {
                    SoftGlow().frame(width: 150, height: 150).opacity(0.7)
                }
                if let art = ["gh_seed_t5", "gh_seed_gift", "gh_moonflower_4"].first(where: { UIKitArt.has($0) }) {
                    KitImage(name: art).frame(width: 92, height: 92)
                } else {
                    Image(systemName: "leaf.fill").font(.system(size: 56, weight: .bold)).foregroundColor(Theme.green)
                }
            }
            .frame(height: 120)
            .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
            Text(L("gh.kit_hint"))
                .font(Theme.font(15, .bold))
                .foregroundColor(Theme.ink)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
            RewardRow(reward: ProductID.greenhouseKit.contents, iconSize: 30)
            // The greenhouse is a fullScreenCover: no router reveal (it would open under it), a toast instead.
            BuyButton(product: .greenhouseKit, placement: "greenhouse", revealsReward: false, onSuccess: onBought)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 20)
    }
}

// MARK: - Petal exchange

/// Petal exchange: the balance on top, then a cream card per offer (pack art, name, what it gives) with a
/// petal price button; the last card turns nectar into a life.
struct GHPetalExchange: View {
    let onMessage: (String) -> Void
    @ObservedObject private var gh = Greenhouse.shared
    @ObservedObject private var economy = Economy.shared

    var body: some View {
        VStack(spacing: 8) {
            balance
            ForEach(gh.config.petalPacks) { o in
                let ok = gh.state.petals >= o.petals
                let short = o.petals - gh.state.petals
                GHActionRow(title: packTitle(o.pack), detail: L("gh.ex_pack_desc"),
                            hint: short > 0 ? LF("gh.short_by", short) : nil,
                            kind: .green, enabled: ok, action: {
                    if gh.exchangePetals(o) {
                        SoundEngine.shared.play(.packOpen)
                        Haptics.shared.success()
                        onMessage(L("gh.pack_added"))
                    }
                }) {
                    GHArtIcon(names: packArt(o.pack), symbol: "rectangle.stack.fill", size: 50)
                } price: {
                    GHIcon(kind: .petal, size: 22)
                    Text("\(o.petals)")
                }
            }
            lifeRow
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 16)
    }

    /// "You have": petals (pack price) and nectar (life price).
    private var balance: some View {
        HStack(spacing: 10) {
            let you = L("gh.you_have")
            Text(you)
                .font(Theme.font(14, .heavy))
                .foregroundColor(Theme.ink)
                .labelLines(you, 1, minScale: 0.86)
            chip(.petal, gh.state.petals)
            chip(.nectar, gh.state.nectar)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func chip(_ k: GHIcon.Kind, _ n: Int) -> some View {
        HStack(spacing: 4) {
            GHIcon(kind: k, size: 22)
            Text(CoinLabel.grouped(n))
                .font(Theme.display(16))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.4), radius: 0, x: 0, y: 1)
                .monospacedDigit()
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(Capsule().fill(Color.black.opacity(0.45)))
        .overlay(Capsule().strokeBorder(Theme.goldFrameGradient, lineWidth: 1.5))
    }

    private var lifeRow: some View {
        let price = max(1, gh.config.nectarPerLife)
        let short = price - gh.state.nectar
        let full = economy.lives >= economy.maxLives
        return GHActionRow(title: L("gh.nectar_life"), detail: full ? L("gh.lives_full") : L("gh.ex_life_desc"),
                           hint: short > 0 ? LF("gh.short_by", short) : nil,
                           kind: .green, enabled: gh.canNectarLife, action: {
            if gh.nectarToLife() {
                SoundEngine.shared.play(.coin)
                onMessage(L("gh.life_added"))
            }
        }) {
            GHArtIcon(names: ["it_heart", "board_heart"], symbol: "heart.fill", size: 50)
        } price: {
            GHIcon(kind: .nectar, size: 22)
            Text("\(price)")
        }
    }

    private func packTitle(_ pack: String) -> String {
        PackType(rawValue: pack) != nil ? L("pack.\(pack).name") : L("gh.pack_short")
    }

    private func packArt(_ pack: String) -> [String] {
        var names: [String] = []
        if let t = PackType(rawValue: pack) { names.append(t.artName) }
        names += ["ui_pack_\(pack)", "it_pack_blue"]
        return names
    }
}
