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

    var body: some View {
        VStack(spacing: 10) {
            ScreenHeader(title: L("golden.title"), onBack: onClose)
                .padding(.horizontal, 16)
            if hall.isUnlocked {
                ScrollView {
                    VStack(spacing: 14) {
                        GoldenHallStage()
                        GoldenSlotsGrid()
                        GoldenPedestalCard()
                        GoldenTasksList()
                    }
                    .padding(16)
                }
            } else {
                GoldenHallLocked()
            }
        }
        .background(
            ZStack {
                LinearGradient(colors: [Theme.backgroundLift, Theme.backgroundDeep], startPoint: .top, endPoint: .bottom)
                DustMotes()
            }
            .ignoresSafeArea()
        )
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduceMotion)) { tl in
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
            .overlay(Image(systemName: "lock.fill").font(.system(size: 34, weight: .bold)).foregroundColor(Theme.goldDark))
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
}

/// The hall itself: gilded walls, special visitors.
struct GoldenHallStage: View {
    @ObservedObject private var hall = GoldenHall.shared

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [Theme.goldDark, Theme.backgroundDeep], startPoint: .top, endPoint: .bottom))
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Theme.goldFrameGradient, lineWidth: 4)
            VisitorsLayer(count: max(2, min(8, 2 + hall.specialVisitors.count)), stops: [0.2, 0.4, 0.6, 0.8],
                          goldStops: [0, 1, 2, 3], benchStop: nil, royal: true)
            if hall.isComplete {
                Label(L("golden.complete"), systemImage: "crown.fill")
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.goldLight)
                    .padding(8)
                    .background(Capsule().fill(Color.black.opacity(0.4)))
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, 10)
            }
        }
        .frame(height: 170)
    }
}

/// 12 slots for gold-framed paintings.
struct GoldenSlotsGrid: View {
    @ObservedObject private var hall = GoldenHall.shared
    @ObservedObject private var museum = Museum.shared
    @State private var picking: Int?

    private var goldPaintings: [Painting] {
        PaintingStore.shared.paintings.filter { museum.frameTier(paintingId: $0.id) == .gold }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("golden.slots"))
                .font(Theme.font(17, .heavy))
                .foregroundColor(Theme.goldLight)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(0..<12, id: \.self) { i in
                    slot(i)
                }
            }
        }
        .confirmationDialog(L("golden.pick_painting"), isPresented: Binding(get: { picking != nil }, set: { if !$0 { picking = nil } }),
                            titleVisibility: .visible) {
            ForEach(goldPaintings, id: \.id) { p in
                Button(p.localizedTitle) {
                    if let i = picking { hall.setSlot(i, paintingId: p.id) }
                    picking = nil
                }
            }
            Button(L("common.cancel"), role: .cancel) {}
        }
    }

    @ViewBuilder private func slot(_ i: Int) -> some View {
        let id = i < hall.slots.count ? hall.slots[i] : ""
        Button {
            guard !goldPaintings.isEmpty else {
                AppRouter.shared.showToast(L("golden.no_gold"))
                return
            }
            picking = i
        } label: {
            if !id.isEmpty {
                MuseumFrame(painting: PaintingStore.shared.painting(id: id), tier: .gold,
                            legendaryFrame: Showcase.shared.frame(for: id), size: 64)
            } else {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(Theme.gold.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                    .frame(width: 64, height: 64)
                    .overlay(Image(systemName: "plus").foregroundColor(Theme.gold))
            }
        }
        .buttonStyle(.plain)
    }
}

/// The pedestal: one owned legendary / mythic skin on show.
struct GoldenPedestalCard: View {
    @ObservedObject private var hall = GoldenHall.shared
    @ObservedObject private var economy = Economy.shared
    @State private var choosing = false

    private var candidates: [SkinDef] { economy.ownedSkinDefs.filter { $0.rarity >= .legendary } }

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                PedestalShape(pedestalId: Showcase.shared.pedestalId)
                    .frame(width: 90, height: 90)
                if let id = hall.pedestalSkinId, let skin = SkinCatalog.skin(id) {
                    SkinBugView(skin: skin, species: Species(rawValue: skin.species) ?? .ant)
                        .frame(width: 64, height: 64)
                        .offset(y: -18)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(L("golden.pedestal"))
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.ink)
                Button(L(candidates.isEmpty ? "golden.pedestal_empty" : "golden.pedestal_choose")) {
                    if !candidates.isEmpty { choosing = true }
                }
                .buttonStyle(BulgeButtonStyle(kind: .gold, fontSize: 14))
                .disabled(candidates.isEmpty)
            }
            Spacer(minLength: 0)
        }
        .creamPanel(padding: 12)
        .confirmationDialog(L("golden.pedestal"), isPresented: $choosing, titleVisibility: .visible) {
            ForEach(candidates) { s in
                Button(s.name) { hall.pedestalSkinId = s.id }
            }
            Button(L("common.cancel"), role: .cancel) {}
        }
    }
}

/// The six decoration tasks with blestki / gems prices and 3 variants.
struct GoldenTasksList: View {
    @ObservedObject private var hall = GoldenHall.shared
    @ObservedObject private var showcase = Showcase.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("golden.tasks"))
                .font(Theme.font(17, .heavy))
                .foregroundColor(Theme.goldLight)
            ForEach(hall.tasks) { task in
                GoldenTaskRow(task: task)
            }
        }
    }
}

struct GoldenTaskRow: View {
    /// Variants per task in museum.json `golden_hall` (gold leaf / rose gold).
    static let variants = 2
    let task: GoldenTask
    @ObservedObject private var hall = GoldenHall.shared
    @ObservedObject private var showcase = Showcase.shared
    @State private var variant = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: task.done ? "checkmark.seal.fill" : "hammer.fill")
                    .foregroundColor(task.done ? Theme.green : Theme.goldDark)
                Text(GoldenHall.shared.taskTitle(task))
                    .font(Theme.font(15, .heavy))
                    .foregroundColor(Theme.ink)
                Spacer()
            }
            HStack(spacing: 6) {
                ForEach(0..<GoldenTaskRow.variants, id: \.self) { v in
                    let chosen = (task.done ? (task.variant ?? 0) : variant) == v
                    Button {
                        Haptics.shared.selection()
                        if task.done { hall.setVariant(taskIndex: task.index, variant: v) } else { variant = v }
                    } label: {
                        Text(LF("golden.variant", v + 1))
                            .font(Theme.font(12, .heavy))
                            .foregroundColor(chosen ? Theme.ink : Theme.inkSoft)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(chosen ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.creamDark)))
                    }
                    .buttonStyle(.plain)
                }
            }
            if !task.done {
                HStack(spacing: 8) {
                    if showcase.showBlestkiPrice {
                        Button {
                            pay(.blestki)
                        } label: {
                            HStack(spacing: 3) {
                                BlestkiIcon(size: 13, tint: .white)
                                Text("\(task.blestki)").monospacedDigit()
                            }
                        }
                        .buttonStyle(BulgeButtonStyle(kind: .green, fullWidth: true, fontSize: 14))
                    }
                    if showcase.showGemsPrice {
                        Button {
                            pay(.gems)
                        } label: {
                            HStack(spacing: 3) {
                                GemIcon(size: 15)
                                Text("\(task.gems)").monospacedDigit()
                            }
                        }
                        .buttonStyle(BulgeButtonStyle(kind: .blue, fullWidth: true, fontSize: 14))
                    }
                }
            }
        }
        .creamPanel(padding: 12)
    }

    private func pay(_ c: PayCurrency) {
        if hall.buy(taskIndex: task.index, variant: variant, currency: c) {
            SoundEngine.shared.play(.stamp)
            Haptics.shared.success()
        } else if c == .gems {
            GemsFeedback.notEnoughGems(openShop: true)
        } else {
            Haptics.shared.warning()
            AppRouter.shared.showToast(L("showcase.not_enough_blestki"))
        }
    }
}
