//
//  DigEventView.swift
//  UI
//
//  event_dig "Storeroom Secrets" (LiveEventsDigBoard.swift, art 286-291): a 6x6 dusty floor. Tap a tile to
//  brush one dust layer off (1 brush); exhibits and small finds hide underneath. Golden brush (3x3),
//  bellows (one exhibit outline) and a free magnifier per floor. Every image falls back to a drawn shape.
//

import SwiftUI

struct DigEventView: View {
    let event: LiveEventDef
    let onClose: () -> Void
    @ObservedObject private var events = LiveEvents.shared
    @State private var goldenMode = false
    /// Crumble puffs: cell -> trigger id.
    @State private var puffs: [Int: Int] = [:]
    @State private var sparkle = 0
    @State private var floorBanner = false

    @State private var popup: MinigamePopup? = nil
    /// Sparks / ring where an exhibit or a find was uncovered (cell index).
    @State private var burstCell = 0
    @State private var findBurst = 0

    private var canBuy: Bool {
        event.isActive(at: events.now) && !events.digFinished(event) && events.tokenPacksLeft(event) > 0
    }

    var body: some View {
        let floors = DigRules.floors(event)
        let state = events.digState(event)
        let finished = events.digFinished(event)
        VStack(spacing: 8) {
            EventHeader(event: event, onClose: onClose)
            // One screen: HUD, exhibits to find, the dusty floor as big as it fits, tools, floor chests.
            VStack(spacing: 10) {
                MinigameHUD(event: event, canBuy: canBuy, popup: $popup) {
                    MinigamePill(text: finished ? L("dig.all_done") : LF("dig.floor", min(state.floor + 1, floors), floors),
                                 art: "dig_crate")
                }
                if !finished {
                    exhibitStrip(state: state)
                    field(state: state)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    tools(state: state)
                } else {
                    finishedPanel
                        .frame(maxHeight: .infinity)
                }
                MinigameRewardTrack(event: event, popup: $popup)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
        .eventBackground(event)
        .minigamePopups(event: event, popup: $popup, howKey: "dig.how",
                        buyTitle: LF("dig.buy", events.tokenPackSize(event)), canBuy: canBuy, shopSource: "dig_gems",
                        tierTitle: { LF("dig.floor", $0.threshold, floors) },
                        grand: { MinigameGrandSkin(skin: DigRules.grandSkin) })
        .onAppear {
            SoundEngine.shared.playEventMusic(theme: "dig")
            events.startTokenEvent(event)
        }
        .onDisappear { SoundEngine.shared.playEventMusic(theme: nil) }
    }

    /// The exhibits of this floor: silhouettes until found, each with its name (round 11: nameless black
    /// silhouettes said nothing). The "Exhibits:" caption is dropped when 4 names need the whole width.
    private func exhibitStrip(state: DigProgress) -> some View {
        let layout = events.digLayout(event)
        return ViewThatFits(in: .horizontal) {
            exhibitRow(layout: layout, state: state, caption: true)
            exhibitRow(layout: layout, state: state, caption: false)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .frame(minHeight: 68)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.black.opacity(0.5)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 1.5))
    }

    private func exhibitRow(layout: DigFloorLayout, state: DigProgress, caption: Bool) -> some View {
        HStack(spacing: 8) {
            if caption {
                Text(L("dig.exhibits"))
                    .font(Theme.heading(15))
                    .foregroundColor(Theme.goldLight)
                    .shadow(color: .black.opacity(0.7), radius: 1.5, y: 1)
                    .lineLimit(1)
                    .fixedSize()
                Spacer(minLength: 0)
            }
            ForEach(Array(layout.exhibits.enumerated()), id: \.offset) { i, ex in
                exhibitBadge(ex.exhibit, found: state.found.contains(i))
            }
            if caption { Spacer(minLength: 0) }
        }
    }

    private func exhibitBadge(_ exhibit: DigExhibit, found: Bool) -> some View {
        let name = L("dig.exhibit.\(exhibit.rawValue)")
        // Round 14: the goal sits on a light painted medallion (ui_round_gold: cream disc, gold rim). Not found
        // yet: a dark sepia silhouette, clear on the cream (it was near-black on a dark brown strip); found:
        // the exhibit in full colour with a tick.
        let medallion = UIKitArt.has("ui_round_gold")
        return VStack(spacing: 1) {
            ZStack {
                if medallion {
                    KitImage(name: "ui_round_gold")
                        .shadow(color: found ? Theme.goldLight.opacity(0.9) : .black.opacity(0.35), radius: found ? 4 : 1.5, y: found ? 0 : 1)
                } else {
                    Circle()
                        .fill(RadialGradient(colors: [found ? Theme.goldLight.opacity(0.9) : Color.white.opacity(0.18), .clear],
                                             center: .center, startRadius: 2, endRadius: 20))
                }
                DigArt(name: exhibit.art, fallback: "questionmark.circle.fill", tint: Theme.gold)
                    .frame(width: medallion ? 27 : 34, height: medallion ? 27 : 34)
                    .saturation(found || !medallion ? 1 : 0)
                    .colorMultiply(found ? .white : (medallion ? Color(red: 0.36, green: 0.25, blue: 0.16) : Color(white: 0.12)))
                    .opacity(found ? 1 : (medallion ? 0.9 : 0.75))
                    .shadow(color: found || medallion ? .clear : Theme.gold.opacity(0.55), radius: 2)
            }
            .frame(width: medallion ? 42 : 38, height: medallion ? 42 : 38)
            .overlay(alignment: .bottomTrailing) {
                if found {
                    if UIKitArt.has("ui_badge_check") {
                        KitImage(name: "ui_badge_check").frame(width: 16, height: 16)
                    } else {
                        Circle().fill(Theme.green).frame(width: 13, height: 13)
                            .overlay(Circle().strokeBorder(Color.white, lineWidth: 2))
                    }
                }
            }
            Text(name)
                .font(Theme.font(12, .heavy))
                .foregroundColor(found ? Theme.goldLight : .white)
                .shadow(color: .black.opacity(0.7), radius: 1, y: 1)
                .multilineTextAlignment(.center)
                .labelLines(name, 2, minScale: 0.9)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(minWidth: 52, maxWidth: 84)
        .modifier(PopBounce(trigger: found ? 1 : 0))
        .accessibilityElement(children: .combine)
    }

    // MARK: Field

    private func field(state: DigProgress) -> some View {
        let layout = events.digLayout(event)
        let w = DigRules.width, h = DigRules.height
        return GeometryReader { geo in
            let cell = min(geo.size.width / CGFloat(w), geo.size.height / CGFloat(h))
            ZStack(alignment: .topLeading) {
                // 1. Clean parquet
                ForEach(0..<(w * h), id: \.self) { c in
                    DigArt(name: "dig_clean", fallback: nil, tint: Theme.creamDark)
                        .frame(width: cell, height: cell)
                        .position(x: (CGFloat(c % w) + 0.5) * cell, y: (CGFloat(c / w) + 0.5) * cell)
                }
                // 2. Exhibits (under the dust: only cleared cells show their parts). The dust tiles are
                //    isometric art with transparent corners, so the exhibit is masked to its cleared cells:
                //    a buried helmet / vase must not peek through the gaps between unrevealed tiles.
                ForEach(Array(layout.exhibits.enumerated()), id: \.offset) { i, ex in
                    let found = state.found.contains(i)
                    DigArt(name: ex.exhibit.art, fallback: "shippingbox.fill", tint: Theme.gold)
                        .padding(cell * 0.08)
                        .frame(width: CGFloat(ex.w) * cell, height: CGFloat(ex.h) * cell)
                        .mask(exhibitMask(ex, found: found, state: state, layout: layout, cell: cell))
                        .position(x: (CGFloat(ex.x) + CGFloat(ex.w) / 2) * cell, y: (CGFloat(ex.y) + CGFloat(ex.h) / 2) * cell)
                        .scaleEffect(found ? 1.0 : 0.96)
                }
                // 3. Finds on cleared cells (crates stay open)
                ForEach(Array(layout.finds.keys.sorted()), id: \.self) { c in
                    if let f = layout.finds[c], DigEngine.isCleared(c, state, layout) {
                        DigArt(name: f == .crate ? "dig_crate_open" : f.art, fallback: "star.fill", tint: Theme.gold)
                            .padding(cell * 0.15)
                            .frame(width: cell, height: cell)
                            .opacity(f == .crate ? 1 : 0.45)
                            .position(x: (CGFloat(c % w) + 0.5) * cell, y: (CGFloat(c / w) + 0.5) * cell)
                    }
                }
                // 4. Dust
                ForEach(0..<(w * h), id: \.self) { c in
                    let left = layout.depth[c] - state.layers(c)
                    if left > 0 {
                        DigArt(name: "dig_dust_\(min(3, left))", fallback: nil, tint: Color(hex: "#9C8A78").opacity(0.5 + 0.15 * Double(left)))
                            .frame(width: cell, height: cell)
                            .position(x: (CGFloat(c % w) + 0.5) * cell, y: (CGFloat(c / w) + 0.5) * cell)
                            .onTapGesture { tap(c) }
                            .accessibilityLabel(Text(LF("dig.tile_a11y", left)))
                            .accessibilityAddTraits(.isButton)
                    }
                }
                // 5. Outlines of exhibits seen but not complete
                ForEach(Array(layout.exhibits.enumerated()), id: \.offset) { i, ex in
                    if state.outlined.contains(i) && !state.found.contains(i) {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(Theme.goldLight, style: StrokeStyle(lineWidth: 3, dash: [6, 4]))
                            .frame(width: CGFloat(ex.w) * cell, height: CGFloat(ex.h) * cell)
                            .position(x: (CGFloat(ex.x) + CGFloat(ex.w) / 2) * cell, y: (CGFloat(ex.y) + CGFloat(ex.h) / 2) * cell)
                            .allowsHitTesting(false)
                    }
                }
                // 6. Magnifier hint
                if let hint = state.hintCell {
                    DigArt(name: "dig_magnifier", fallback: "magnifyingglass", tint: Theme.blue)
                        .frame(width: cell * 0.8, height: cell * 0.8)
                        // Round 14: the screen's one pulse, in short series with a rest (before `position`,
                        // so the magnifier breathes around its own centre).
                        .claimPulse(true, amount: 0.12)
                        .position(x: (CGFloat(hint % w) + 0.5) * cell, y: (CGFloat(hint / w) + 0.5) * cell)
                        .allowsHitTesting(false)
                }
                // 7. Crumble puffs
                ForEach(Array(puffs.keys), id: \.self) { c in
                    DustPuff(trigger: puffs[c] ?? 0)
                        .frame(width: cell, height: cell)
                        .position(x: (CGFloat(c % w) + 0.5) * cell, y: (CGFloat(c / w) + 0.5) * cell)
                        .allowsHitTesting(false)
                }
                // Decor: cobwebs in two corners
                Group {
                    DigArt(name: "dig_cobweb", fallback: nil, tint: .clear)
                        .frame(width: cell * 1.1, height: cell * 1.1)
                        .position(x: cell * 0.45, y: cell * 0.45)
                    DigArt(name: "dig_cobweb", fallback: nil, tint: .clear)
                        .frame(width: cell * 1.1, height: cell * 1.1)
                        .scaleEffect(x: -1, y: 1)
                        .position(x: CGFloat(w) * cell - cell * 0.45, y: cell * 0.45)
                }
                .opacity(0.8)
                .allowsHitTesting(false)
                // Exhibit found: sparkle burst (+ dig_sparkle flash when a floor is cleared)
                Group {
                    let bx = (CGFloat(burstCell % w) + 0.5) * cell, by = (CGFloat(burstCell / w) + 0.5) * cell
                    SparkBurst(trigger: sparkle, count: 28, color: Theme.goldLight, speed: 190, confetti: true)
                        .frame(width: cell * 2, height: cell * 2)
                        .position(x: bx, y: by)
                    RingFlash(trigger: sparkle, color: Theme.goldLight)
                        .frame(width: cell * 2.6, height: cell * 2.6)
                        .position(x: bx, y: by)
                    SparkBurst(trigger: findBurst, count: 10, color: Theme.coin, speed: 110)
                        .frame(width: cell, height: cell)
                        .position(x: bx, y: by)
                    if sparkle > 0 {
                        DigArt(name: "dig_sparkle", fallback: "sparkles", tint: Theme.goldLight)
                            .frame(width: cell * 2, height: cell * 2)
                            .position(x: CGFloat(w) * cell / 2, y: CGFloat(h) * cell / 2)
                            .opacity(floorBanner ? 1 : 0)
                    }
                }
                .allowsHitTesting(false)
            }
            .frame(width: cell * CGFloat(w), height: cell * CGFloat(h))
            .frame(maxWidth: .infinity)
        }
        .aspectRatio(CGFloat(w) / CGFloat(h), contentMode: .fit)
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: "#3B2A1E").opacity(0.85), Color(hex: "#1E140D").opacity(0.85)],
                                     startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(goldenMode ? AnyShapeStyle(Theme.goldLight) : AnyShapeStyle(Theme.goldFrameGradient),
                          lineWidth: goldenMode ? 4 : 2.5))
        .shadow(color: goldenMode ? Theme.goldLight.opacity(0.7) : .black.opacity(0.35), radius: goldenMode ? 10 : 6, y: 3)
    }

    /// Visible part of an exhibit: the whole piece once found, otherwise only its cleared cells.
    private func exhibitMask(_ ex: DigPlacedExhibit, found: Bool, state: DigProgress, layout: DigFloorLayout,
                             cell: CGFloat) -> some View {
        let w = DigRules.width
        let open: [Int] = found ? ex.cells : ex.cells.filter { DigEngine.isCleared($0, state, layout) }
        return ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(open, id: \.self) { c in
                Rectangle()
                    .frame(width: cell, height: cell)
                    .position(x: (CGFloat(c % w - ex.x) + 0.5) * cell, y: (CGFloat(c / w - ex.y) + 0.5) * cell)
            }
        }
        .frame(width: CGFloat(ex.w) * cell, height: CGFloat(ex.h) * cell)
    }

    private func tools(state: DigProgress) -> some View {
        HStack(spacing: 10) {
            toolButton(art: "dig_brush_gold", symbol: "wand.and.stars", title: L("dig.golden"), count: state.goldenBrushes,
                       active: goldenMode) {
                guard state.goldenBrushes > 0 else { AppRouter.shared.showToast(L("dig.golden_none")); return }
                goldenMode.toggle()
                if goldenMode { AppRouter.shared.showToast(L("dig.golden_hint")) }
            }
            toolButton(art: "dig_bellows", symbol: "wind", title: L("dig.bellows"), count: state.bellows, active: false) {
                if events.digUseBellows(event) != nil {
                    SoundEngine.shared.play(.whoosh)
                    Haptics.shared.medium()
                } else {
                    Haptics.shared.warning()
                }
            }
            toolButton(art: "dig_magnifier", symbol: "magnifyingglass", title: L("dig.magnifier"), count: state.hintUsed ? 0 : 1,
                       active: false) {
                if events.digUseMagnifier(event) != nil {
                    SoundEngine.shared.play(.sparkle)
                    Haptics.shared.light()
                } else {
                    Haptics.shared.warning()
                }
            }
        }
    }

    private func toolButton(art: String, symbol: String, title: String, count: Int, active: Bool,
                            action: @escaping () -> Void) -> some View {
        Button {
            SoundEngine.shared.play(.click)
            action()
        } label: {
            HStack(spacing: 6) {
                DigArt(name: art, fallback: symbol, tint: Theme.accentDark)
                    .frame(width: 44, height: 44)
                    // Empty tool: only the icon greys out; the title stays full-contrast ink.
                    .saturation(count > 0 ? 1 : 0.2)
                    .opacity(count > 0 ? 1 : 0.6)
                    .shadow(color: .black.opacity(0.3), radius: 1.5, y: 1.5)
                    .overlay(alignment: .topTrailing) {
                        Text("\(count)")
                            .font(Theme.display(12))
                            .foregroundColor(.white)
                            .monospacedDigit()
                            .frame(minWidth: 18, minHeight: 18)
                            .background(Circle().fill(count > 0 ? Theme.red : Theme.inkSoft))
                            .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.5))
                            .offset(x: 6, y: -4)
                    }
                Text(title)
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(Theme.ink)
                    .multilineTextAlignment(.leading)
                    .labelLines(title)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.leading, 6)
            .padding(.trailing, 4)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(LinearGradient(colors: active ? [Theme.goldLight, Theme.gold]
                                                        : (count > 0 ? [Theme.cream, Theme.creamDark] : [Theme.creamDark, Theme.creamDark]),
                                         startPoint: .top, endPoint: .bottom))
            )
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(active ? Color.white : Theme.gold, lineWidth: active ? 3 : 1.5))
            // The armed tool is marked by its gold fill, white rim and glow (no second pulse on the screen).
            .shadow(color: active ? Theme.goldLight.opacity(0.8) : .black.opacity(0.25), radius: active ? 8 : 2, y: 2)
        }
        .buttonStyle(TodayPressStyle())
    }

    private var finishedPanel: some View {
        VStack(spacing: 8) {
            if BugSprites.has(DigRules.grandSkin), let img = BugSprites.image(DigRules.grandSkin, pose: "master") {
                ZStack {
                    if UIKitArt.has("ui_sunburst") {
                        SoftGlow().frame(width: 220, height: 220).opacity(0.7)
                    }
                    img.resizable().aspectRatio(contentMode: .fit).frame(height: 150)
                }
                .frame(height: 170)
            }
            Text(L("dig.all_done"))
                .font(Theme.font(18, .heavy))
                .foregroundColor(Theme.ink)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .creamPanel()
    }

    // MARK: Actions

    private func tap(_ cell: Int) {
        let outcome: DigOutcome?
        if goldenMode {
            outcome = events.digGolden(event, cell: cell)
            goldenMode = false
            if outcome != nil {
                for c in DigEngine.area3x3(cell) { puffs[c, default: 0] += 1 }
                SoundEngine.shared.play(.whoosh)
                Haptics.shared.heavy()
            }
        } else {
            if events.eventTokenCount(event) < 1 {
                Haptics.shared.warning()
                AppRouter.shared.showToast(L("dig.no_brushes"))
                return
            }
            outcome = events.digTap(event, cell: cell)
            if outcome != nil {
                puffs[cell, default: 0] += 1
                SoundEngine.shared.play(event: .digCrumble, volume: 0.8)
                Haptics.shared.light()
            }
        }
        guard let o = outcome else { return }
        burstCell = cell
        if !o.finds.isEmpty {
            findBurst += 1
            SoundEngine.shared.play(.coin)
            Haptics.shared.medium()
        }
        if !o.exhibitsFound.isEmpty {
            sparkle += 1
            SoundEngine.shared.play(event: .digReveal)
            Haptics.shared.success()
        }
        if o.floorCompleted {
            SoundEngine.shared.play(.fanfare)
            Haptics.shared.play(.win)
            AppRouter.shared.showToast(events.digFinished(event) ? L("dig.all_done") : L("dig.floor_done"))
            withAnimation(.easeOut(duration: 0.4)) { floorBanner = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                withAnimation(.easeIn(duration: 0.3)) { floorBanner = false }
            }
            puffs = [:]
            let floors = DigRules.floors(event)
            let k = events.digState(event).floor
            if k >= 1, k <= floors, DigRules.floorReward(k, floors: floors).packs.values.reduce(0, +) > 0 {
                AppRouter.shared.push(.packOpen)
            }
        }
    }
}

/// UIArt image with an SF-symbol / tinted fallback (nil fallback: a tinted rounded tile).
struct DigArt: View {
    let name: String
    let fallback: String?
    var tint: Color

    var body: some View {
        if UIKitArt.has(name) {
            KitImage(name: name)
        } else if let fallback {
            Image(systemName: fallback)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .foregroundColor(tint)
                .padding(4)
        } else {
            RoundedRectangle(cornerRadius: 4).fill(tint).padding(1)
        }
    }
}

/// Dust crumbling off a tile: a few specks flying out and fading.
struct DustPuff: View {
    let trigger: Int
    @State private var t: CGFloat = 1

    var body: some View {
        ZStack {
            ForEach(0..<6, id: \.self) { i in
                let a = Double(i) / 6 * 2 * .pi + Double(trigger)
                Circle()
                    .fill(Color(hex: "#B8A58F"))
                    .frame(width: 7 - CGFloat(i % 3), height: 7 - CGFloat(i % 3))
                    .offset(x: CGFloat(cos(a)) * 22 * t, y: CGFloat(sin(a)) * 22 * t - 6 * t)
                    .opacity(Double(1 - t))
            }
        }
        .onAppear { play() }
        .onChange(of: trigger) { _ in play() }
    }

    private func play() {
        guard !SnapshotMode.isActive else { return }
        t = 0
        withAnimation(.easeOut(duration: 0.45)) { t = 1 }
    }
}
