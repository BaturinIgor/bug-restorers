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
            Image(systemName: "lock.fill").font(.system(size: 34, weight: .bold)).foregroundColor(Theme.goldDark)
        }
    }
}

/// The hall itself: gilded walls, special visitors and the pedestal with a legendary skin.
struct GoldenHallStage: View {
    @Binding var choosingLegend: Bool
    @ObservedObject private var hall = GoldenHall.shared

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [Theme.goldDark, Theme.backgroundDeep], startPoint: .top, endPoint: .bottom))
            if let ui = UIKitArt.image(hall.isComplete ? "hall_masterpieces_restored" : "hall_baroque_restored") {
                GeometryReader { geo in
                    Image(uiImage: ui).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .overlay(LinearGradient(colors: [Color.black.opacity(0.05), Color.black.opacity(0.4)],
                                                startPoint: .top, endPoint: .bottom))
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            VisitorsLayer(count: max(2, min(8, 2 + hall.specialVisitors.count)), stops: [0.2, 0.4, 0.6, 0.8],
                          goldStops: [0, 1, 2, 3], benchStop: nil, royal: true)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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
                        .minimumScaleFactor(0.6)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.black.opacity(0.5)))
                .overlay(Capsule().strokeBorder(Theme.goldFrameGradient, lineWidth: 1.5))
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.top, 10)
            }
            GoldenPedestalCard(choosing: $choosingLegend)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(8)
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
                        MuseumFrame(painting: PaintingStore.shared.painting(id: id), tier: .gold,
                                    legendaryFrame: Showcase.shared.frame(for: id), size: max(10, side / 1.16 - 1))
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
                        Image(systemName: "checkmark.circle.fill")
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

/// The pedestal: one owned legendary / mythic skin on show (tap to choose).
struct GoldenPedestalCard: View {
    @ObservedObject private var hall = GoldenHall.shared
    @ObservedObject private var economy = Economy.shared
    @Binding var choosing: Bool

    private var candidates: [SkinDef] { economy.ownedSkinDefs.filter { $0.rarity >= .legendary } }

    var body: some View {
        Button {
            // Always the game popup: with no legend yet it shows where to get them.
            SoundEngine.shared.play(.click)
            Haptics.shared.selection()
            choosing = true
        } label: {
            VStack(spacing: 2) {
                ZStack {
                    PedestalShape(pedestalId: Showcase.shared.pedestalId)
                        .frame(width: 78, height: 78)
                    if let id = hall.pedestalSkinId, let skin = SkinCatalog.skin(id) {
                        SkinBugView(skin: skin, species: Species(rawValue: skin.species) ?? .ant)
                            .frame(width: 56, height: 56)
                            .offset(y: -16)
                    }
                }
                Text(L(hall.pedestalSkinId == nil && !candidates.isEmpty ? "golden.pedestal_choose" : "golden.pedestal"))
                    .font(Theme.display(12))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Theme.goldGradient))
                    .overlay(Capsule().strokeBorder(Theme.goldDark, lineWidth: 1))
                    .frame(maxWidth: 110)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L("golden.pedestal")))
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
                .minimumScaleFactor(0.6)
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
                .frame(width: 40, height: 40)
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

// GoldenTaskRow (decoration variants with painted previews) lives in MuseumHallFix.swift.
