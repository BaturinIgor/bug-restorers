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
                background
                VStack(spacing: compact ? 8 : 12) {
                    header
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
        }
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
            Text(L("gh.title"))
                .font(Theme.heading(24))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.5), radius: 0, x: 0, y: 2)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 4)
            HStack(spacing: 6) {
                counter(.nectar, gh.state.nectar).ghFrame("nectar")
                counter(.petal, gh.state.petals).ghFrame("petals")
            }
        }
    }

    private func counter(_ k: GHIcon.Kind, _ n: Int) -> some View {
        HStack(spacing: 3) {
            GHIcon(kind: k, size: 20)
            Text("\(n)")
                .font(Theme.display(15))
                .monospacedDigit()
                .foregroundColor(.white)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.horizontal, 8)
        .frame(height: 30)
        .background(Capsule().fill(Color.black.opacity(0.45)))
        .overlay(Capsule().strokeBorder(Theme.goldFrameGradient, lineWidth: 1.2))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("\(k == .nectar ? L("gh.nectar") : L("gh.petals")): \(n)"))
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
                            .minimumScaleFactor(0.7)   // shrinks next to the reward note instead of "Herba…"
                        Spacer(minLength: 4)
                        if let m = gh.nextMilestone {
                            Text(LF("gh.next_reward", m.pages))
                                .font(Theme.font(12, .heavy))
                                .foregroundColor(Theme.goldLight)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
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
            Image(systemName: "gift.fill").font(.system(size: 22)).foregroundColor(Theme.goldLight)
        }
    }

    // MARK: Grid

    private func grid(width: CGFloat, compact: Bool, now: Date) -> some View {
        let maxSlots = gh.config.maxPlots
        let cols = 3
        let rows = Int((Double(maxSlots) / Double(cols)).rounded(.up))
        let cell = width / CGFloat(cols)
        return GeometryReader { g in
            let h = min(cell * 1.15, g.size.height / CGFloat(max(1, rows)))
            let size = min(cell, h / 1.15)
            VStack(spacing: 0) {
                ForEach(0..<rows, id: \.self) { r in
                    HStack(spacing: 0) {
                        ForEach(0..<cols, id: \.self) { c in
                            let i = r * cols + c
                            if i < maxSlots {
                                plotCell(i, size: size, now: now)
                                    .frame(width: cell, height: h)
                            }
                        }
                    }
                }
            }
            .frame(width: g.size.width, height: g.size.height)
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
                        Image(systemName: "plus")
                            .font(.system(size: size * 0.16, weight: .heavy))
                            .foregroundColor(.white.opacity(0.85))
                            .frame(width: size * 0.32, height: size * 0.32)
                            .background(Circle().fill(Theme.green.opacity(0.85)))
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.8), lineWidth: 1.5))
                            .offset(y: -size * 0.42)
                            .juicePulse(i == firstEmpty && !reduceMotion, amount: 0.05, period: 1.4)
                    }
                    statusPill(i, plot: plot, plant: p, ready: ready, now: now)
                        .offset(y: size * 0.04)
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

    @ViewBuilder private func statusPill(_ i: Int, plot: GreenhousePlot, plant: GreenhousePlant?, ready: Bool, now: Date) -> some View {
        if ready {
            pill(L("gh.harvest"), fill: Theme.green)
        } else if plant != nil, let r = plot.readyAt {
            pill(TimeFormat.short(Int(max(0, r.timeIntervalSince(now)).rounded(.up))), fill: Color.black.opacity(0.6),
                 drop: !plot.watered)
        } else {
            pill(L("gh.plant_action"), fill: Color(hex: "#8C5A2B"))
        }
    }

    private func pill(_ text: String, fill: Color, drop: Bool = false) -> some View {
        HStack(spacing: 3) {
            if drop { Image(systemName: "drop.fill").font(.system(size: 10, weight: .bold)).foregroundColor(Color(hex: "#9FD8FF")) }
            Text(text)
                .font(Theme.display(13))
                .monospacedDigit()
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 8)
        .frame(height: 22)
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
                GHPot(ready: false, size: size * 0.62).saturation(0).opacity(0.45)
                Group {
                    if UIKitArt.has("ui_lock") { KitImage(name: "ui_lock") } else {
                        Image(systemName: "lock.fill").resizable().scaledToFit().foregroundColor(Theme.goldLight).padding(4)
                    }
                }
                .frame(width: size * 0.26, height: size * 0.26)
                .offset(y: -size * 0.42)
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
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 8)
                    .frame(height: 22)
                    .background(Capsule().fill(levelOK ? Theme.greenDark : Color.black.opacity(0.55)))
                    .overlay(Capsule().strokeBorder(Theme.goldLight.opacity(0.8), lineWidth: 1))
                    .offset(y: size * 0.04)
                }
            }
            .frame(width: size, height: size * 1.1)
            .opacity(isNext ? 1 : 0.6)
        }
        .buttonStyle(GHPressStyle())
        .disabled(!isNext)
        .accessibilityLabel(Text(L("gh.plot_buy")))
    }

    // MARK: Bottom row

    private var bottomRow: some View {
        HStack(spacing: 8) {
            bottomTile(art: "gh_seed_gift", symbol: "gift.fill", title: L("gh.daily_gift"),
                       active: gh.dailyGiftAvailable) {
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
                       active: gh.config.petalPacks.contains { gh.state.petals >= $0.petals }) {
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

    private func bottomTile(art: String, symbol: String, title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            SoundEngine.shared.play(.click)
            Haptics.shared.tap()
            action()
        } label: {
            VStack(spacing: 4) {
                Group {
                    if UIKitArt.has(art) { KitImage(name: art) } else {
                        Image(systemName: symbol).font(.system(size: 22, weight: .bold)).foregroundColor(Theme.goldLight)
                    }
                }
                .frame(width: 34, height: 34)
                Text(title)
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black.opacity(0.5)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(active ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.white.opacity(0.25)), lineWidth: active ? 2 : 1))
            .overlay(alignment: .topTrailing) { if active { BadgeMark(value: .dot).offset(x: 3, y: -3) } }
            .juicePulse(active && !reduceMotion, amount: 0.03, period: 1.5)
        }
        .buttonStyle(.plain)
    }

    // MARK: Actions

    private func tapPlot(_ i: Int) {
        Haptics.shared.tap()
        if gh.isReady(i) {
            harvest(i)
        } else if gh.plots[i].isEmpty {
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
        guard let plant else { return LF("gh.a11y_empty", i + 1) }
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
                    lockedTier.frame(maxHeight: .infinity)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 20)
    }

    private static var fullestTier: Int {
        (1...GreenhouseCatalog.tiers).max(by: { GreenhouseCatalog.plants(tier: $0).count < GreenhouseCatalog.plants(tier: $1).count }) ?? 1
    }

    private func grid(_ t: Int) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(GreenhouseCatalog.plants(tier: t)) { p in seedTile(p) }
        }
    }

    private var lockedTier: some View {
        VStack(spacing: 8) {
            Image(systemName: "lock.fill").font(.system(size: 30, weight: .bold)).foregroundColor(Theme.goldDark)
            Text(LF("gh.tier_locked", gh.config.tier(tier).unlockPages, L("gh.tier.\(tier - 1)")))
                .font(Theme.font(14, .heavy))
                .foregroundColor(Theme.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 160)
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
                        Image(systemName: "checkmark.seal.fill").font(.system(size: 14)).foregroundColor(Theme.green)
                            .background(Circle().fill(Color.white).padding(2))
                    }
                }
                // A one-word name ("Колокольчик", "Одуванчик") stays on one line and shrinks; it used to
                // break mid-word ("Колокольч/ик"). Names with a space may take two lines.
                let name = L(p.nameKey)
                Text(name)
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(Theme.ink)
                    .lineLimit(name.contains(" ") ? 2 : 1)
                    .minimumScaleFactor(0.6)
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
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 6)
                .frame(height: 20)
                .background(Capsule().fill(free > 0 ? Theme.green : (afford ? Theme.goldDark : Color.gray)))
                Text(TimeFormat.short(Int(GreenhouseRules.growSeconds(p, config: gh.config))))
                    .font(Theme.font(12, .bold))
                    .minimumScaleFactor(0.8)
                    .foregroundColor(Theme.inkSoft)
                    .lineLimit(1)
            }
            .padding(6)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.55)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.goldDark.opacity(0.5), lineWidth: 1))
            .opacity(afford ? 1 : 0.6)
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
            HStack(spacing: 3) {
                if !gh.isTierOpen(t) { Image(systemName: "lock.fill").font(.system(size: 10, weight: .bold)) }
                Text(L("gh.tier.\(t)"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .font(Theme.font(13, .heavy))
            .foregroundColor(t == tier ? .white : Theme.ink)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 32)
            .background(Capsule().fill(t == tier ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.white.opacity(0.5))))
            .overlay(Capsule().strokeBorder(Theme.goldDark.opacity(t == tier ? 0 : 0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Plot actions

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
        VStack(spacing: 12) {
            if let p {
                GHPlantArt(plant: p, stage: max(1, gh.stage(index)), size: 96)
                    .modifier(GHSway(active: true, seed: index))
                if let r = plot.readyAt {
                    TimerLabel(until: r, prefix: L("gh.ready_in"), font: Theme.display(16), color: Theme.ink)
                }
                Text(LF("gh.page_progress", min(gh.harvests(p.id), gh.need(p)), gh.need(p)))
                    .font(Theme.font(13, .heavy))
                    .foregroundColor(Theme.inkSoft)
            }
            VStack(spacing: 8) {
                PrimaryButton(L("gh.water"), systemImage: "drop.fill", art: "gh_watering_can", kind: .green, fullWidth: true, fontSize: 18) {
                    onWater()
                }
                .disabled(!gh.canWater(index))
                .saturation(gh.canWater(index) ? 1 : 0)
                .opacity(gh.canWater(index) ? 1 : 0.6)
                HStack(spacing: 8) {
                    PrimaryButton(LF("gh.ad_skip", gh.config.adSkipMin), systemImage: "play.rectangle.fill", art: "it_icon_ad_clapper",
                                  kind: .primary, fullWidth: true, fontSize: 16) {
                        AdsService.shared.showRewarded(.greenhouseGrow) { ok in
                            if ok, gh.adSkip(index) { onDone(nil) }
                        }
                    }
                    .disabled(!adOK)
                    .saturation(adOK ? 1 : 0)
                    .opacity(adOK ? 1 : 0.6)
                    PrimaryButton("\(gh.config.nectarPerSkip)", art: "gh_icon_nectar", kind: .gold, fullWidth: true, fontSize: 16) {
                        if gh.nectarSkip(index) { onDone(LF("gh.nectar_used", gh.config.nectarSkipMin)) }
                    }
                    .disabled(!gh.canNectarSkip)
                    .saturation(gh.canNectarSkip ? 1 : 0)
                    .opacity(gh.canNectarSkip ? 1 : 0.6)
                }
                PrimaryButton("\(L("gh.finish")) · \(CoinLabel.grouped(gh.gemCost(index)))", systemImage: "bolt.fill", art: "it_gem", kind: .blue,
                              fullWidth: true, fontSize: 16) {
                    if gh.finishWithGems(index) { onDone(nil) } else { onDone(L("gh.no_gems")) }
                }
                Text(LF("gh.ads_left", gh.adSkipsLeft))
                    .font(Theme.font(12, .bold))
                    .foregroundColor(Theme.inkSoft)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
    }

    private var adOK: Bool { gh.adSkipsLeft > 0 && ads.canOfferRewarded(.greenhouseGrow) }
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
            .frame(height: 250)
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
            if UIKitArt.has("gh_herbarium_page") {
                Color.clear.overlay(KitImage(name: "gh_herbarium_page").scaledToFill()).clipped()
            } else {
                RoundedRectangle(cornerRadius: 10).fill(Color(hex: "#F6EBD0"))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(hex: "#C9A45C"), lineWidth: 1.5))
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(GreenhouseCatalog.plants(tier: t)) { p in
                    let done = gh.isPageDone(p)
                    let n = gh.harvests(p.id)
                    VStack(spacing: 2) {
                        GHPlantArt(plant: p, stage: n > 0 ? 3 : 2, size: 50)
                            .saturation(n > 0 ? 1 : 0)
                            .opacity(n > 0 ? 1 : 0.35)
                            .overlay(alignment: .topTrailing) {
                                if done { Image(systemName: "checkmark.seal.fill").foregroundColor(Theme.green).font(.system(size: 14)) }
                            }
                        let name = n > 0 ? L(p.nameKey) : "?"
                        Text(name)
                            .font(Theme.font(12, .heavy))
                            .foregroundColor(Theme.ink)
                            .labelLines(name)
                            .multilineTextAlignment(.center)
                            .frame(height: 26)
                        Text("\(min(n, gh.need(p)))/\(gh.need(p))")
                            .font(Theme.display(12))
                            .foregroundColor(done ? Theme.greenDark : Theme.inkSoft)
                    }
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
                    KitImage(name: "ui_sunburst").frame(width: 150, height: 150).opacity(0.7)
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

struct GHPetalExchange: View {
    let onMessage: (String) -> Void
    @ObservedObject private var gh = Greenhouse.shared
    @ObservedObject private var economy = Economy.shared

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                ForEach(gh.config.petalPacks) { o in
                    let ok = gh.state.petals >= o.petals
                    Button {
                        if gh.exchangePetals(o) {
                            SoundEngine.shared.play(.packOpen)
                            Haptics.shared.success()
                            onMessage(L("gh.pack_added"))
                        }
                    } label: {
                        VStack(spacing: 6) {
                            Group {
                                if UIKitArt.has("ui_pack_\(o.pack)") { KitImage(name: "ui_pack_\(o.pack)") } else {
                                    Image(systemName: "rectangle.stack.fill").font(.system(size: 30)).foregroundColor(Theme.goldDark)
                                }
                            }
                            .frame(width: 60, height: 60)
                            HStack(spacing: 3) {
                                GHIcon(kind: .petal, size: 16)
                                Text("\(o.petals)").font(Theme.display(15)).foregroundColor(.white)
                            }
                            .padding(.horizontal, 10)
                            .frame(height: 26)
                            .background(Capsule().fill(ok ? Theme.green : Color.gray))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.55)))
                        .opacity(ok ? 1 : 0.6)
                    }
                    .buttonStyle(GHPressStyle())
                    .disabled(!ok)
                }
            }
            PrimaryButton("\(L("gh.nectar_life")) · \(gh.config.nectarPerLife)", art: "gh_icon_nectar", kind: .green, fullWidth: true, fontSize: 17) {
                if gh.nectarToLife() {
                    SoundEngine.shared.play(.coin)
                    onMessage(L("gh.life_added"))
                }
            }
            .disabled(!gh.canNectarLife)
            .saturation(gh.canNectarLife ? 1 : 0)
            .opacity(gh.canNectarLife ? 1 : 0.6)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 20)
    }
}
