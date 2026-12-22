//
//  GoldenHallView.swift
//  UI
//
//  "Golden Hall" (doc 10 4.6): a museum wing that opens at 12 gold frames. Six decoration tasks paid with
//  blestki or gems (3 variants each), 12 wall slots for the player's best (gold-framed) restorations,
//  a pedestal for a legendary skin, special visitors, slow dust motes in the light and the celesta music
//  theme. Locked: the doors with the gold frame counter and how to get more (replay for 3 stars).
//

import SwiftUI

struct GoldenHallView: View {
    let onClose: () -> Void
    @ObservedObject private var hall = GoldenHall.shared
    @ObservedObject private var museum = Museum.shared
    /// Decoration task opened in the popup (by index).
    @State private var openTask: Int? = nil
    /// Legend picker for the pedestal (game popup, not a system sheet).
    @State private var choosingLegend = false
    /// Wall slot whose painting picker (game popup) is open.
    @State private var pickingSlot: Int? = nil
    /// Per-slot "just hung" counters (bounce + sparks in the slot).
    @State private var slotHung: [Int: Int] = [:]

    var body: some View {
        VStack(spacing: 10) {
            ScreenHeader(title: L("golden.title"), onBack: onClose)
                .padding(.horizontal, 16)
            if hall.isUnlocked {
                // One screen: the hall (with the pedestal), 12 wall slots in two rows, six decoration medallions.
                // Pinned to the screen width (Igor, iPhone 16: the hall, the slots and the decor tiles ran
                // past both edges when one child asked for more than the screen).
                GeometryReader { geo in
                    VStack(spacing: 12) {
                        GoldenHallStage(choosingLegend: $choosingLegend)
                            .frame(minHeight: 120, maxHeight: .infinity)
                        GoldenSlotsGrid(picking: $pickingSlot, hung: $slotHung)
                        GoldenTasksGrid(openTask: $openTask)
                    }
                    .frame(width: max(0, geo.size.width - 28), height: geo.size.height)
                    .frame(width: geo.size.width, height: geo.size.height)
                }
                .padding(.bottom, 10)
            } else {
                GoldenHallLocked()
            }
        }
        .background(
            ZStack {
                LinearGradient(colors: [Theme.backgroundLift, Theme.backgroundDeep], startPoint: .top, endPoint: .bottom)
                if let ui = UIKitArt.image("hall_baroque_restored") {
                    GeometryReader { geo in
                        Image(uiImage: ui).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                    }
                    .opacity(0.28)
                }
                LinearGradient(colors: [Color.black.opacity(0.35), .clear, Color.black.opacity(0.5)],
                               startPoint: .top, endPoint: .bottom)
                DustMotes()
            }
            .ignoresSafeArea()
        )
        .overlay {
            if let i = openTask, let task = hall.tasks.first(where: { $0.index == i }) {
                // Ribbon: the short section name; the full task name wraps inside the body (never "...").
                Popup(title: L("golden.tasks"), onClose: { openTask = nil }) {
                    GoldenTaskRow(task: task) { openTask = nil }
                        .padding(.horizontal, 4)
                        .padding(.bottom, 6)
                }
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
        }
        .overlay {
            if choosingLegend {
                GoldenLegendPicker(onClose: { choosingLegend = false })
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
        }
        .overlay {
            if let i = pickingSlot {
                GoldenPaintingPicker(slot: i, onPick: { p in
                    hall.setSlot(i, paintingId: p.id)
                    slotHung[i, default: 0] += 1
                    SoundEngine.shared.play(.stamp)
                    Haptics.shared.success()
                    pickingSlot = nil
                }, onClose: { pickingSlot = nil })
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: openTask)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: choosingLegend)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: pickingSlot)
        .onAppear {
            SoundEngine.shared.setMusicTheme(.goldenHall)
            let days = OnboardingDirector.shared.secondsSinceInstall / 86_400
            Analytics.log(.goldenHallOpen(daysSinceInstall: days, goldFrames: museum.goldFrameCount))
            Story.goldenHall(.opened)
        }
        .onDisappear { SoundEngine.shared.setMusicTheme(.normal) }
    }
}

/// Slow golden dust in the light (static with Reduce Motion).
struct DustMotes: View {
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.decorFPSScale) private var decorFPSScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    /// Paused off screen and in the background (audit 13.2); 15 fps is enough for slow dust.
    @State private var onScreen = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / (15 * decorFPSScale), paused: reduceMotion || !onScreen || scenePhase != .active || decorPaused)) { tl in
            Canvas { ctx, size in
                let t = reduceMotion ? 0 : tl.date.timeIntervalSinceReferenceDate
                for i in 0..<36 {
                    let nx = BoardRenderer.noise(i, 3, 71), ny = BoardRenderer.noise(i, 5, 13)
                    let speed = 0.01 + 0.02 * Double(BoardRenderer.noise(i, 7, 29))
                    let y = (Double(ny) - t * speed).truncatingRemainder(dividingBy: 1)
                    let x = Double(nx) + 0.02 * sin(t * 0.4 + Double(i))
                    let p = CGPoint(x: CGFloat(x) * size.width, y: CGFloat(y < 0 ? y + 1 : y) * size.height)
                    let r = 1 + 2 * BoardRenderer.noise(i, 11, 3)
                    var g = ctx
                    g.opacity = 0.25 + 0.35 * Double(BoardRenderer.noise(i, 13, 17))
                    g.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)),
                           with: .color(Theme.goldLight))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
    }
}

struct GoldenHallLocked: View {
    @ObservedObject private var hall = GoldenHall.shared

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            HStack(spacing: 4) {
                ForEach(0..<2, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.goldFrameGradient)
                        .frame(width: 90, height: 190)
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.goldDark, lineWidth: 3))
                }
            }
            .overlay(lockArt)
            .shadow(color: Theme.goldLight.opacity(0.35), radius: 16)
            Text(LF("golden.progress", hall.progress.have, hall.progress.need))
                .font(Theme.display(20))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundColor(Theme.goldLight)
            ProgressBar(value: Double(hall.progress.have) / Double(max(1, hall.progress.need)), height: 16, tint: Theme.gold,
                        label: "\(hall.progress.have)/\(hall.progress.need)")
                .padding(.horizontal, 40)
            Text(L("golden.how"))
                .font(Theme.font(15, .semibold))
                .foregroundColor(Theme.textOnDark)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 30)
            Spacer()
        }
    }

    @ViewBuilder private var lockArt: some View {
        if UIKitArt.has("it_icon_lock") {
            KitImage(name: "it_icon_lock").frame(width: 64, height: 64)
        } else if UIKitArt.has("ic_lock") {
            KitImage(name: "ic_lock").frame(width: 56, height: 56)
        } else {
            PaintedGlyph(systemName: "lock.fill").font(.system(size: 34, weight: .bold)).foregroundColor(Theme.goldDark)
        }
    }
}

/// The hall itself: gilded walls, special visitors and the legend stand. Every finished decoration task changes
/// the picture at once, in its chosen material (gold leaf / rose gold): see GoldenHallDecorLayer.
struct GoldenHallStage: View {
    @Binding var choosingLegend: Bool
    @ObservedObject private var hall = GoldenHall.shared
    /// The decor state the player has already seen ("-" = not done, digit = variant per task).
    @AppStorage("golden.seen_decor") private var seenDecor = ""
    @State private var burst = 0
    @State private var flash: Double = 0

    private var decorKey: String { hall.tasks.map { $0.done ? String($0.variant ?? 0) : "-" }.joined() }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.goldDark, Theme.backgroundDeep], startPoint: .top, endPoint: .bottom))
                if let ui = UIKitArt.image(hall.isComplete ? "hall_masterpieces_restored" : "hall_baroque_restored") {
                    Image(uiImage: ui).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
                        .frame(width: size.width, height: size.height)
                        .clipped()
                        .overlay(LinearGradient(colors: [Color.black.opacity(0.05), Color.black.opacity(0.4)],
                                                startPoint: .top, endPoint: .bottom))
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                GoldenHallDecorLayer(tasks: hall.tasks, size: size)
                    .frame(width: size.width, height: size.height)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .allowsHitTesting(false)
                VisitorsLayer(count: max(2, min(8, 2 + hall.specialVisitors.count)), stops: [0.2, 0.4, 0.6, 0.8],
                              goldStops: [0, 1, 2, 3], benchStop: nil, royal: true)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                // Short warm highlight after a purchase (or the first visit after one).
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(RadialGradient(colors: [Theme.goldLight.opacity(0.7), Theme.goldLight.opacity(0.15), .clear],
                                         center: .center, startRadius: 4, endRadius: max(size.width, size.height) * 0.7))
                    .blendMode(.screen)
                    .opacity(flash)
                    .allowsHitTesting(false)
                SparkBurst(trigger: burst, count: 30, color: Theme.goldLight, speed: 170)
                    .allowsHitTesting(false)
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Theme.goldFrameGradient, lineWidth: 4)
                if hall.isComplete {
                    HStack(spacing: 6) {
                        if UIKitArt.has("it_icon_crown") {
                            KitImage(name: "it_icon_crown").frame(width: 24, height: 24)
                        }
                        Text(L("golden.complete"))
                            .font(Theme.heading(16))
                            .foregroundColor(Theme.goldLight)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.black.opacity(0.5)))
                    .overlay(Capsule().strokeBorder(Theme.goldFrameGradient, lineWidth: 1.5))
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, 10)
                }
                GoldenLegendStand(choosing: $choosingLegend, stageSize: size)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(.trailing, 8)
                    .padding(.bottom, 6)
            }
            .frame(width: size.width, height: size.height)
        }
        .onAppear { celebrateIfNew(onReturn: true) }
        .onChange(of: decorKey) { _ in celebrateIfNew(onReturn: false) }
    }

    /// Sparkles + a short highlight the first time the stage shows a new decor state (right after the purchase,
    /// or on the next visit for a purchase made before this screen existed).
    private func celebrateIfNew(onReturn: Bool) {
        let key = decorKey
        guard key != seenDecor else { return }
        let hadAny = seenDecor.contains(where: { $0 != "-" })
        let hasAny = key.contains(where: { $0 != "-" })
        seenDecor = key
        guard hasAny || hadAny else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            burst += 1
            flash = 1
            withAnimation(.easeOut(duration: 1.4)) { flash = 0 }
            if onReturn { Haptics.shared.success() }
        }
    }
}

/// What the finished decoration tasks add to the hall picture, tinted by the chosen material. Painted art
/// (the decor icons the variant popup shows) plus soft gradients: polished marble, gilded walls, a lit
/// chandelier, velvet ropes, a ceiling fresco and stage lights for the staircase and string quartet.
struct GoldenHallDecorLayer: View {
    let tasks: [GoldenTask]
    let size: CGSize

    /// Chosen variant of the task with this museum.json key (golden_floor, golden_walls...), nil = not done.
    private func variant(_ key: String) -> Int? {
        if let def = MuseumContent.shared.file?.goldenHall.first(where: { $0.key == key }) {
            return tasks.first(where: { $0.index == def.index })?.variant
        }
        return tasks.first(where: { $0.titleKey.hasSuffix(key) })?.variant
    }

    private func rose(_ key: String) -> Bool {
        guard let v = variant(key) else { return false }
        return GoldenHallDecorLayer.isRose(key: key, variant: v)
    }

    /// Material of a variant: museum.json params["material"], else variant 0 = gold leaf, 1 = rose gold.
    static func isRose(key: String, variant v: Int) -> Bool {
        var material: String? = nil
        if let def = MuseumContent.shared.file?.goldenHall.first(where: { $0.key == key }), v >= 0, v < def.variants.count {
            material = def.variants[v].params["material"]
        }
        return (material ?? (v == 0 ? "gold_leaf" : "rose_gold")) == "rose_gold"
    }

    /// Light colour of a material.
    static func light(rose: Bool) -> Color { rose ? Color(hex: "#FFB7AE") : Color(hex: "#FFD772") }
    /// colorMultiply tint for painted decor art (the same as the variant previews).
    static func artTint(rose: Bool) -> Color { rose ? Color(hex: "#F2B8B0") : Color.white }

    var body: some View {
        let w = size.width, h = size.height
        ZStack(alignment: .topLeading) {
            if variant("golden_ceiling") != nil { ceiling(w, h, rose: rose("golden_ceiling")) }
            if variant("golden_walls") != nil { walls(w, h, rose: rose("golden_walls")) }
            if variant("golden_floor") != nil { floor(w, h, rose: rose("golden_floor")) }
            if variant("golden_pedestal") != nil { stageLights(w, h, rose: rose("golden_pedestal")) }
            if variant("golden_light") != nil { chandelier(w, h, rose: rose("golden_light")) }
            if variant("golden_benches") != nil { ropes(w, h, rose: rose("golden_benches")) }
        }
        .frame(width: w, height: h, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    private static let cloudX: [CGFloat] = [0.24, 0.52, 0.8]
    private static let cloudY: [CGFloat] = [0.09, 0.05, 0.1]

    // Ceiling fresco: a painted-sky tint and soft clouds in the top third, a gentle vignette at the rim.
    private func ceiling(_ w: CGFloat, _ h: CGFloat, rose: Bool) -> some View {
        let sky = rose ? Color(hex: "#E9B9D8") : Color(hex: "#9FC8EA")
        let rim = Self.light(rose: rose)
        return ZStack {
            LinearGradient(colors: [sky.opacity(0.75), sky.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom)
                .blendMode(.softLight)
            LinearGradient(colors: [sky.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom)
            ForEach(0..<3, id: \.self) { i in
                Ellipse()
                    .fill(RadialGradient(colors: [Color.white.opacity(0.55), .clear], center: .center,
                                         startRadius: 1, endRadius: w * 0.16))
                    .frame(width: w * 0.34, height: h * 0.12)
                    .position(x: w * Self.cloudX[i], y: h * Self.cloudY[i])
                    .blendMode(.screen)
            }
            RadialGradient(colors: [.clear, .clear, rim.opacity(0.35)], center: UnitPoint(x: 0.5, y: 0.6),
                           startRadius: 0, endRadius: max(w, h) * 0.75)
                .blendMode(.overlay)
        }
        .frame(width: w, height: h * 0.34)
        .mask(LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom))
        .overlay(alignment: .top) {
            if UIKitArt.has("golden_fresco") {
                let fw = min(w * 0.5, h * 0.5)
                KitImage(name: "golden_fresco")
                    .colorMultiply(Self.artTint(rose: rose))
                    .frame(width: fw, height: fw * 0.5)
                    .shadow(color: rim.opacity(0.6), radius: 6)
                    .padding(.top, 2)
            }
        }
    }

    // Gilded walls: a warm wash over the walls and a diagonal metal sheen.
    private func walls(_ w: CGFloat, _ h: CGFloat, rose: Bool) -> some View {
        let tint = Self.light(rose: rose)
        return ZStack {
            LinearGradient(colors: [tint.opacity(0.55), tint.opacity(0.3)], startPoint: .top, endPoint: .bottom)
                .blendMode(.softLight)
            LinearGradient(colors: [tint.opacity(0.22), tint.opacity(0.08)], startPoint: .top, endPoint: .bottom)
                .blendMode(.screen)
            LinearGradient(gradient: Gradient(stops: [
                .init(color: .clear, location: 0.25),
                .init(color: Color.white.opacity(0.32), location: 0.4),
                .init(color: .clear, location: 0.5),
                .init(color: Color.white.opacity(0.18), location: 0.62),
                .init(color: .clear, location: 0.7)
            ]), startPoint: .topLeading, endPoint: .bottomTrailing)
                .blendMode(.screen)
        }
        .frame(width: w, height: h * 0.8)
        .mask(LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom))
    }

    // Marble floor: a pale polished wash and a bright reflection band across the floor.
    private func floor(_ w: CGFloat, _ h: CGFloat, rose: Bool) -> some View {
        let marble = rose ? Color(hex: "#F6D3CC") : Color(hex: "#F4EBDD")
        let tint = Self.light(rose: rose)
        return ZStack {
            LinearGradient(colors: [.clear, marble.opacity(0.4), marble.opacity(0.55)], startPoint: .top, endPoint: .bottom)
                .blendMode(.screen)
            Ellipse()
                .fill(RadialGradient(colors: [Color.white.opacity(0.6), tint.opacity(0.2), .clear], center: .center,
                                     startRadius: 1, endRadius: w * 0.45))
                .frame(width: w * 0.95, height: h * 0.1)
                .position(x: w * 0.5, y: h * 0.17)
                .blendMode(.screen)
            Ellipse()
                .fill(RadialGradient(colors: [tint.opacity(0.45), .clear], center: .center, startRadius: 1, endRadius: w * 0.2))
                .frame(width: w * 0.4, height: h * 0.07)
                .position(x: w * 0.5, y: h * 0.06)
                .blendMode(.screen)
        }
        .frame(width: w, height: h * 0.3)
        .offset(y: h * 0.7)
    }

    // Staircase and string quartet: two warm stage lights from the upper corners.
    private func stageLights(_ w: CGFloat, _ h: CGFloat, rose: Bool) -> some View {
        let tint = Self.light(rose: rose)
        return ZStack {
            ForEach(0..<2, id: \.self) { i in
                LinearGradient(colors: [tint.opacity(0.55), tint.opacity(0.15), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(width: w * 0.2, height: h * 1.25)
                    .blur(radius: 10)
                    .rotationEffect(.degrees(i == 0 ? -28 : 28), anchor: .top)
                    .position(x: i == 0 ? w * 0.06 : w * 0.94, y: h * 0.6)
                    .blendMode(.screen)
            }
            if UIKitArt.has("golden_staircase") {
                let sh = h * 0.5
                KitImage(name: "golden_staircase")
                    .colorMultiply(Self.artTint(rose: rose))
                    .frame(width: sh * 0.9, height: sh)
                    .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
                    .position(x: w * 0.02 + sh * 0.45, y: h * 0.82 - sh / 2)
            }
            if UIKitArt.has("golden_quartet") {
                let qw = min(w * 0.3, h * 0.42)
                KitImage(name: "golden_quartet")
                    .colorMultiply(Self.artTint(rose: rose))
                    .frame(width: qw, height: qw)
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
                    .position(x: w * 0.5, y: h * 0.86 - qw / 2)
            }
        }
        .frame(width: w, height: h)
    }

    // Crystal chandelier: the painted chandelier at the top centre with candle glow around it.
    @ViewBuilder private func chandelier(_ w: CGFloat, _ h: CGFloat, rose: Bool) -> some View {
        let tint = Self.light(rose: rose)
        let ch = min(h * 0.32, w * 0.3)
        ZStack {
            RadialGradient(colors: [tint.opacity(0.75), tint.opacity(0.25), .clear], center: UnitPoint(x: 0.5, y: 0.14),
                           startRadius: 2, endRadius: max(w, h) * 0.42)
                .blendMode(.screen)
            if let art = DecorPainter.artName(template: "golden_light") {
                ZStack {
                    KitImage(name: art)
                        .colorMultiply(Self.artTint(rose: rose))
                        .shadow(color: tint.opacity(0.9), radius: 8)
                    // candle flames
                    RadialGradient(colors: [Color.white.opacity(0.9), tint.opacity(0.5), .clear], center: .center,
                                   startRadius: 1, endRadius: ch * 0.35)
                        .frame(width: ch * 0.8, height: ch * 0.35)
                        .offset(y: ch * 0.08)
                        .blendMode(.screen)
                }
                .frame(width: ch * 0.87, height: ch)
                .position(x: w * 0.5, y: 4 + ch / 2)
            }
        }
        .frame(width: w, height: h)
    }

    // Velvet ropes and benches: two rope barriers along the front of the floor (bottom left, clear of the stand).
    @ViewBuilder private func ropes(_ w: CGFloat, _ h: CGFloat, rose: Bool) -> some View {
        if UIKitArt.has("golden_bench_l") && UIKitArt.has("golden_rope") {
            let bw = min(w * 0.17, h * 0.28)
            let bh = bw * 0.7
            let y = h - 6 - bh / 2
            ZStack {
                KitImage(name: "golden_bench_l").colorMultiply(Self.artTint(rose: rose))
                    .frame(width: bw, height: bh).position(x: w * 0.04 + bw * 0.5, y: y)
                KitImage(name: "golden_rope").colorMultiply(Self.artTint(rose: rose))
                    .frame(width: bw, height: bh).position(x: w * 0.04 + bw * 1.45, y: y)
                KitImage(name: UIKitArt.has("golden_bench_r") ? "golden_bench_r" : "golden_bench_l")
                    .colorMultiply(Self.artTint(rose: rose))
                    .frame(width: bw, height: bh).position(x: w * 0.04 + bw * 2.4, y: y)
            }
            .shadow(color: .black.opacity(0.35), radius: 2, y: 2)
            .frame(width: w, height: h)
        } else if let art = DecorPainter.artName(template: "golden_rope") {
            let rw = min(w * 0.2, h * 0.32)
            let rh = rw * 0.75
            ZStack {
                ForEach(0..<2, id: \.self) { i in
                    KitImage(name: art)
                        .colorMultiply(Self.artTint(rose: rose))
                        .frame(width: rw, height: rh)
                        .shadow(color: .black.opacity(0.35), radius: 2, y: 2)
                        .position(x: w * 0.06 + rw * (0.5 + CGFloat(i) * 0.92), y: h - 6 - rh / 2)
                }
            }
            .frame(width: w, height: h)
        }
    }
}

/// 12 slots for gold-framed paintings: two rows of six.
struct GoldenSlotsGrid: View {
    @ObservedObject private var hall = GoldenHall.shared
    @ObservedObject private var museum = Museum.shared
    /// The slot whose painting picker is open (the popup lives in GoldenHallView, above the whole screen).
    @Binding var picking: Int?
    @Binding var hung: [Int: Int]

    private var goldPaintings: [Painting] {
        PaintingStore.shared.paintings.filter { museum.frameTier(paintingId: $0.id) == .gold }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("golden.slots"))
                .font(Theme.heading(16))
                .foregroundColor(Theme.goldLight)
                .shadow(color: .black.opacity(0.6), radius: 1, y: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            VStack(spacing: 6) {
                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: 6) {
                        ForEach(0..<6, id: \.self) { col in
                            slot(row * 6 + col)
                        }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black.opacity(0.4)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 1.5))
    }

    private func slot(_ i: Int) -> some View {
        let id = i < hall.slots.count ? hall.slots[i] : ""
        return GeometryReader { geo in
            let side = geo.size.width
            Button {
                guard !goldPaintings.isEmpty else {
                    Haptics.shared.warning()
                    AppRouter.shared.showToast(L("golden.no_gold"))
                    return
                }
                SoundEngine.shared.play(.click)
                picking = i
            } label: {
                ZStack {
                    if !id.isEmpty {
                        // MuseumFrame draws its frame ~1.16x the given size: fit it inside the slot.
                        // Round 14: one painted glint in the hall, on its first hung painting.
                        MuseumFrame(painting: PaintingStore.shared.painting(id: id), tier: .gold,
                                    legendaryFrame: Showcase.shared.frame(for: id), size: max(10, side / 1.16 - 1),
                                    glint: i == hall.slots.firstIndex(where: { !$0.isEmpty }))
                            .modifier(PopBounce(trigger: hung[i] ?? 0))
                    } else {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.black.opacity(0.25))
                            .overlay(RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(Theme.gold.opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [5, 4])))
                            .overlay(Text("+").font(Theme.display(side * 0.42)).foregroundColor(Theme.gold))
                    }
                    SparkBurst(trigger: hung[i] ?? 0, count: 14, color: Theme.goldLight, speed: 110)
                }
                .frame(width: side, height: side)
            }
            .buttonStyle(.plain)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// Game popup (not a system dialog): the gold-framed paintings as thumbnails in one grid sized to fit
/// the screen (no scroll); tap hangs the painting in the slot, the one already there is ticked.
struct GoldenPaintingPicker: View {
    let slot: Int
    let onPick: (Painting) -> Void
    let onClose: () -> Void
    @ObservedObject private var hall = GoldenHall.shared
    @ObservedObject private var museum = Museum.shared

    private var goldPaintings: [Painting] {
        PaintingStore.shared.paintings.filter { museum.frameTier(paintingId: $0.id) == .gold }
    }

    /// Popup body height: the screen minus the ribbon, margins and the dimmed border.
    private static var contentHeight: CGFloat {
        let h = UIScreen.main.bounds.height
        return min(620, max(340, h - 260))
    }

    /// Columns and cell side that give the biggest thumbnails with every painting on screen.
    private static func layout(count n: Int, width w: CGFloat, height h: CGFloat, gap: CGFloat) -> (cols: Int, side: CGFloat) {
        var best = (cols: 1, side: CGFloat(0))
        let count = max(1, n)
        for c in 1...12 {
            let rows = (count + c - 1) / c
            let byW = (w - gap * CGFloat(c - 1)) / CGFloat(c)
            let byH = (h - gap * CGFloat(rows - 1)) / CGFloat(rows)
            let side = min(byW, byH, 130)
            if side > best.side + 0.5 { best = (cols: c, side: side) }
        }
        return best
    }

    var body: some View {
        let list = goldPaintings
        let current = slot < hall.slots.count ? hall.slots[slot] : ""
        Popup(title: L("golden.pick_painting"), onClose: onClose) {
            GeometryReader { geo in
                let gap: CGFloat = 8
                let fit = Self.layout(count: list.count, width: geo.size.width, height: geo.size.height, gap: gap)
                VStack(spacing: gap) {
                    ForEach(Array(stride(from: 0, to: list.count, by: fit.cols)), id: \.self) { start in
                        HStack(spacing: gap) {
                            ForEach(list[start..<min(start + fit.cols, list.count)], id: \.id) { p in
                                thumb(p, side: fit.side, chosen: p.id == current)
                            }
                        }
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
            }
            .frame(height: min(Self.contentHeight, Self.neededHeight(count: list.count)))
            .padding(.horizontal, 4)
            .padding(.bottom, 8)
        }
    }

    /// A few paintings do not need the whole screen: about one tall row per three paintings.
    private static func neededHeight(count n: Int) -> CGFloat {
        let rows = CGFloat(max(1, (n + 2) / 3))
        return max(140, rows * 118)
    }

    private func thumb(_ p: Painting, side: CGFloat, chosen: Bool) -> some View {
        Button {
            onPick(p)
        } label: {
            MuseumFrame(painting: p, tier: .gold, legendaryFrame: Showcase.shared.frame(for: p.id),
                        size: max(10, side / 1.16 - 2))
                .frame(width: side, height: side)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(chosen ? Theme.green.opacity(0.25) : Color.black.opacity(0.06)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(chosen ? Theme.green : Color.clear, lineWidth: 3))
                .overlay(alignment: .topTrailing) {
                    if chosen {
                        PaintedGlyph(systemName: "checkmark.circle.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(Theme.green)
                            .background(Circle().fill(Color.white))
                            .offset(x: 5, y: -5)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(p.localizedTitle))
    }
}

/// The legend stand («Витрина легенды»): a marble column with a velvet cushion under a warm spotlight, on the
/// floor at the right of the hall; the chosen legendary / mythic skin stands on the cushion. Empty: a ghost
/// silhouette with "+" and a one-line hint on the label. Tap opens the legend popup, which explains where
/// legends come from.
struct GoldenLegendStand: View {
    @ObservedObject private var hall = GoldenHall.shared
    @Binding var choosing: Bool
    let stageSize: CGSize

    var body: some View {
        let h = stageSize.height
        // Sized from the stage height so the column stands on the floor plane at the right (clear of the
        // armchair in the middle) and the legend is about a visitor's size.
        let colH = min(max(h * 0.32, 40), 130)
        let colW = colH * 0.52
        let cushW = colW * 1.5
        let cushH = cushW / 1.28
        let bugSide = cushW
        let plaqueW = min(150, max(104, stageSize.width * 0.36))
        let skin = hall.pedestalSkinId.flatMap { SkinCatalog.skin($0) }
        Button {
            // Always the game popup: it explains where legends come from when there is none yet.
            SoundEngine.shared.play(.click)
            Haptics.shared.selection()
            choosing = true
        } label: {
            ZStack(alignment: .bottom) {
                VStack(spacing: 0) {
                    bugZone(skin: skin, side: bugSide, beamHeight: bugSide * 2.2)
                        .frame(width: bugSide, height: bugSide)
                        .padding(.bottom, -cushH * 0.32)
                        .zIndex(1)
                    cushion(width: cushW, height: cushH)
                    column(width: colW, height: colH)
                        .padding(.top, -2)
                }
                .background(alignment: .bottom) {
                    // contact shadow on the floor
                    Ellipse()
                        .fill(RadialGradient(colors: [Color.black.opacity(0.5), .clear], center: .center,
                                             startRadius: 1, endRadius: colW))
                        .frame(width: colW * 2.2, height: colW * 0.45)
                        .offset(y: colW * 0.12)
                }
                // the museum label on the plinth
                plaque(empty: skin == nil, width: plaqueW)
                    .padding(.bottom, colH * 0.08)
            }
            .frame(width: max(plaqueW, cushW * 1.4))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L("golden.legend_stand")))
        .accessibilityHint(Text(L("golden.legend_stand_hint")))
    }

    /// Spotlight from above, the skin (or a ghost silhouette with "+").
    private func bugZone(skin: SkinDef?, side: CGFloat, beamHeight: CGFloat) -> some View {
        ZStack {
            Ellipse()
                .fill(RadialGradient(colors: [Color.white.opacity(0.55), Theme.goldLight.opacity(0.3), .clear],
                                     center: .center, startRadius: 1, endRadius: side * 0.6))
                .frame(width: side * 1.4, height: side * 1.1)
                .blendMode(.screen)
            if let skin {
                // Review round 13: the walking visitors are the hall's life; the legend on its column stands still
                // (one living element per screen).
                SkinBugView(skin: skin, species: Species(rawValue: skin.species) ?? .ant, idle: false)
                    .frame(width: side, height: side)
                    .shadow(color: Theme.goldLight.opacity(0.8), radius: 6)
            } else {
                SpriteBugView(species: .ladybug, animated: false)
                    .frame(width: side * 0.85, height: side * 0.85)
                    .colorMultiply(Color.black)
                    .opacity(0.35)
                ZStack {
                    Circle().fill(Theme.goldGradient)
                    Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: 1.5)
                    Text("+")
                        .font(Theme.display(max(16, side * 0.3)))
                        .foregroundColor(.white)
                        .shadow(color: Theme.goldDark, radius: 1, y: 1)
                }
                .frame(width: max(24, side * 0.42), height: max(24, side * 0.42))
                .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
            }
        }
        .background(alignment: .bottom) {
            // soft spotlight beam falling on the cushion
            LinearGradient(colors: [Theme.goldLight.opacity(0.05), Theme.goldLight.opacity(0.32)],
                           startPoint: .top, endPoint: .bottom)
                .frame(width: side * 1.05, height: beamHeight)
                .mask(LinearGradient(gradient: Gradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.35),
                    .init(color: .black, location: 0.65),
                    .init(color: .clear, location: 1)
                ]), startPoint: .leading, endPoint: .trailing))
                .blur(radius: 4)
                .blendMode(.screen)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder private func cushion(width: CGFloat, height: CGFloat) -> some View {
        if UIKitArt.has("sc_cushion") {
            KitImage(name: "sc_cushion").frame(width: width, height: height)
        } else {
            PedestalShape(pedestalId: "throne").frame(width: width, height: height)
        }
    }

    @ViewBuilder private func column(width: CGFloat, height: CGFloat) -> some View {
        if UIKitArt.has("decor_column") {
            KitImage(name: "decor_column")
                .frame(width: width, height: height)
                .shadow(color: .black.opacity(0.35), radius: 2, x: 1, y: 2)
        } else {
            RoundedRectangle(cornerRadius: 3)
                .fill(LinearGradient(colors: [Theme.cream, Theme.creamDark], startPoint: .leading, endPoint: .trailing))
                .frame(width: width * 0.8, height: height)
        }
    }

    /// The museum label in front of the stand: «Витрина легенды», and the hint while it is empty.
    private func plaque(empty: Bool, width: CGFloat) -> some View {
        let title = L("golden.legend_stand")
        let hint = L("golden.legend_stand_hint")
        return VStack(spacing: 1) {
            Text(title)
                .font(Theme.heading(13))
                .foregroundColor(Theme.goldLight)
                .multilineTextAlignment(.center)
                .labelLines(title, 2, minScale: 0.93)
                .fixedSize(horizontal: false, vertical: true)
            if empty {
                Text(hint)
                    .font(Theme.font(12, .semibold))
                    .foregroundColor(Theme.textOnDark)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(width: width)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.black.opacity(0.62)))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 1.5))
        .shadow(color: .black.opacity(0.4), radius: 3, y: 2)
    }
}

/// The six decoration tasks as painted medallions (3 x 2); a tap opens the variants and prices.
struct GoldenTasksGrid: View {
    @Binding var openTask: Int?
    @ObservedObject private var hall = GoldenHall.shared

    private static let art = ["stamp_frame", "stamp_brush", "stamp_column", "stamp_star", "stamp_key", "stamp_crown"]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("golden.tasks"))
                .font(Theme.heading(16))
                .foregroundColor(Theme.goldLight)
                .shadow(color: .black.opacity(0.6), radius: 1, y: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(hall.tasks) { task in
                    tile(task)
                }
            }
        }
    }

    private func tile(_ task: GoldenTask) -> some View {
        let art = Self.art[wrapping: task.index]
        return Button {
            SoundEngine.shared.play(.click)
            Haptics.shared.selection()
            openTask = task.index
        } label: {
            VStack(spacing: 3) {
                ZStack {
                    if UIKitArt.has(art) {
                        KitImage(name: art)
                    } else {
                        Circle().fill(Theme.goldGradient)
                    }
                }
                .frame(width: 36, height: 36)
                .saturation(task.done ? 1 : 0.85)
                .overlay(alignment: .bottomTrailing) {
                    if task.done {
                        if UIKitArt.has("ui_badge_check") {
                            KitImage(name: "ui_badge_check").frame(width: 18, height: 18).offset(x: 5, y: 3)
                        } else {
                            Circle().fill(Theme.green).frame(width: 14, height: 14).offset(x: 4, y: 2)
                        }
                    }
                }
                Text(GoldenHall.shared.taskTitle(task))
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(Theme.ink)
                    .multilineTextAlignment(.center)
                    .labelLines(GoldenHall.shared.taskTitle(task), 2, minScale: 0.7)
                    .frame(maxWidth: .infinity)
                    .frame(height: 30)
                // What it adds to the hall (Igor: "does anything change if I buy decor?").
                if let effect = task.effectText {
                    Text(effect)
                        .font(Theme.font(12, .semibold))
                        .foregroundColor(task.done ? Theme.ink.opacity(0.8) : Theme.inkSoft)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .allowsTightening(true)
                        .frame(maxWidth: .infinity)
                        .frame(height: 45, alignment: .top)
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(task.done ? AnyShapeStyle(Theme.goldGradient)
                                    : AnyShapeStyle(LinearGradient(colors: [Theme.cream, Theme.creamDark],
                                                                   startPoint: .top, endPoint: .bottom)))
            )
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(task.done ? Color.white.opacity(0.8) : Theme.gold, lineWidth: task.done ? 2 : 1.5))
            .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
        }
        .buttonStyle(.plain)
    }
}

extension GoldenTask {
    /// One short line on what the task adds to the hall picture ("golden.effect.<key>"); nil when not localized.
    var effectText: String? {
        let key = titleKey.replacingOccurrences(of: "golden.task.", with: "golden.effect.")
        guard key != titleKey else { return nil }
        let text = L(key)
        return text == key ? nil : text
    }
}

// GoldenTaskRow (decoration variants with painted previews) lives in MuseumHallFix.swift.
