//
//  GalleryView.swift
//  UI
//
//  collection = Gallery: museum halls (horizontal chips), paintings of the hall in a 2-column
//  grid with fragment progress 0/4, a special "Masterpieces" hall for finished weekly events.
//  A full hall grants a gold pack once (Economy.completeHall).
//

import SwiftUI

/// Painting pixels; fragments (2x2 quadrants) not in `revealed` are covered with grime.
struct PaintingThumb: View {
    let painting: Painting
    var revealed: Set<Int> = [0, 1, 2, 3]

    var body: some View {
        Canvas { ctx, size in
            let w = max(1, painting.width), h = max(1, painting.height)
            let cw = size.width / CGFloat(w), ch = size.height / CGFloat(h)
            for y in 0..<h {
                for x in 0..<w {
                    let rect = CGRect(x: CGFloat(x) * cw, y: CGFloat(y) * ch, width: cw + 0.4, height: ch + 0.4)
                    ctx.fill(Path(rect), with: .color(painting.color(x: x, y: y).color))
                }
            }
            for q in 0..<4 where !revealed.contains(q) {
                let rect = CGRect(x: CGFloat(q % 2) * size.width / 2, y: CGFloat(q / 2) * size.height / 2,
                                  width: size.width / 2 + 0.4, height: size.height / 2 + 0.4)
                ctx.fill(Path(rect), with: .color(Theme.grimeColors[(q + 1) % Theme.grimeColors.count]))
                ctx.fill(Path(rect), with: .linearGradient(Gradient(colors: [Color.white.opacity(0.12), Color.black.opacity(0.25)]),
                                                           startPoint: CGPoint(x: rect.minX, y: rect.minY),
                                                           endPoint: CGPoint(x: rect.maxX, y: rect.maxY)))
                let step = rect.width / 5
                for i in 0..<5 { for j in 0..<5 {
                    let d = step * 0.28
                    ctx.fill(Path(ellipseIn: CGRect(x: rect.minX + (CGFloat(i) + 0.5) * step - d / 2,
                                                    y: rect.minY + (CGFloat(j) + 0.5) * step - d / 2, width: d, height: d)),
                             with: .color(Color.black.opacity(0.18)))
                } }
            }
        }
        .aspectRatio(CGFloat(max(1, painting.width)) / CGFloat(max(1, painting.height)), contentMode: .fit)
    }
}

/// Gold-framed painting.
struct FramedPainting: View {
    let painting: Painting
    var revealed: Set<Int> = [0, 1, 2, 3]
    var frame: CGFloat = 10

    var body: some View {
        PaintingThumb(painting: painting, revealed: revealed)
            .padding(frame * 0.35)
            .background(Theme.backgroundDeep)
            .padding(frame)
            .background(Theme.goldFrameGradient)
            .overlay(Rectangle().strokeBorder(Theme.goldDark, lineWidth: 2))
            .overlay(Rectangle().inset(by: frame - 2).strokeBorder(Theme.goldLight.opacity(0.7), lineWidth: 1.5))
            .shadow(color: .black.opacity(0.5), radius: 10, x: 0, y: 6)
    }
}

enum GalleryHall: Hashable, Identifiable {
    case hall(Hall)
    case masterpieces
    var id: String {
        switch self {
        case .hall(let h): return h.rawValue
        case .masterpieces: return "masterpieces"
        }
    }
    var title: String {
        switch self {
        case .hall(let h): return h.displayName
        case .masterpieces: return L("hall.masterpieces")
        }
    }
}

struct GalleryView: View {
    @ObservedObject private var economy = Economy.shared
    @ObservedObject private var store = SaveStore.shared
    @State private var selected: GalleryHall = .hall(.renaissance)

    private var halls: [GalleryHall] { Hall.allCases.map { GalleryHall.hall($0) } + [.masterpieces] }

    private func paintings(_ h: GalleryHall) -> [Painting] {
        switch h {
        case .hall(let hall): return PaintingStore.shared.paintings(in: hall)
        case .masterpieces: return MasterpieceGallery.completed(store.state)
        }
    }

    private func done(_ h: GalleryHall) -> Int {
        switch h {
        case .hall: return paintings(h).filter { economy.isPaintingComplete($0.id) }.count
        case .masterpieces: return paintings(h).count
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(L("gallery.title"))
                    .font(Theme.font(26, .heavy))
                    .foregroundColor(Theme.textOnDark)
                Spacer()
                InfoPill(systemImage: "photo.artframe",
                         text: "\(store.state.completedPaintings.count)/\(PaintingStore.shared.paintings.count)")
            }
            .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(halls) { h in
                        let isOn = h == selected
                        let total = paintings(h).count
                        Button {
                            Haptics.shared.selection()
                            withAnimation(.easeInOut(duration: 0.2)) { selected = h }
                        } label: {
                            VStack(spacing: 1) {
                                Text(h.title)
                                    .font(Theme.font(14, .heavy))
                                Text(total > 0 ? "\(done(h))/\(total)" : "-")
                                    .font(Theme.font(11, .bold))
                                    .opacity(0.8)
                            }
                            .foregroundColor(isOn ? Theme.ink : Theme.textOnDark)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(isOn ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.black.opacity(0.35))))
                            .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.7), lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }

            ScrollView {
                let list = paintings(selected)
                if list.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 44, weight: .bold))
                            .foregroundColor(Theme.gold)
                        Text(L("gallery.empty"))
                            .font(Theme.bodyFont)
                            .foregroundColor(Theme.textOnDarkSoft)
                            .multilineTextAlignment(.center)
                    }
                    .padding(40)
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 18) {
                        ForEach(list) { p in
                            paintingCell(p, masterpiece: selected == .masterpieces)
                        }
                    }
                    .padding(16)
                }
            }
        }
        .padding(.top, 6)
        .onAppear(perform: claimHalls)
    }

    private func paintingCell(_ p: Painting, masterpiece: Bool) -> some View {
        let frags = masterpiece ? Set([0, 1, 2, 3]) : Set(economy.fragmentsDone(paintingId: p.id))
        return Button {
            guard !frags.isEmpty else {
                AppRouter.shared.showToast(L("map.painting_hidden"))
                return
            }
            SoundEngine.shared.play(.click)
            AppRouter.shared.push(.paintingDetail(p.id))
        } label: {
            VStack(spacing: 6) {
                FramedPainting(painting: p, revealed: frags, frame: 7)
                Text(frags.isEmpty ? L("gallery.unknown") : p.localizedTitle)
                    .font(Theme.font(14, .heavy))
                    .foregroundColor(Theme.textOnDark)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(frags.count == 4 ? "\(p.localizedAuthor), \(p.year)" : LF("map.painting_progress", frags.count, 4))
                    .font(Theme.font(11, .bold))
                    .foregroundColor(Theme.textOnDarkSoft)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
    }

    private func claimHalls() {
        for hall in Hall.allCases {
            let list = PaintingStore.shared.paintings(in: hall)
            guard !list.isEmpty, list.allSatisfy({ economy.isPaintingComplete($0.id) }) else { continue }
            if economy.completeHall(hall.rawValue) {
                AppRouter.shared.showToast(LF("gallery.hall_complete", hall.displayName))
                SoundEngine.shared.play(.win)
            }
        }
    }
}

/// Detail of one painting: title, author, year, fact, progress, share.
struct PaintingDetailView: View {
    let paintingId: String
    let onClose: () -> Void
    @ObservedObject private var economy = Economy.shared
    @ObservedObject private var store = SaveStore.shared

    var body: some View {
        let p = PaintingStore.shared.painting(id: paintingId)
        let frags = Set(economy.fragmentsDone(paintingId: p.id))
        // Masterpieces are not recorded per fragment: complete once their weekly event is completed.
        let complete = economy.isPaintingComplete(p.id)
            || (p.isMasterpiece && MasterpieceGallery.isCompleted(p.id, state: store.state))
        let shown = complete ? Set([0, 1, 2, 3]) : frags
        VStack(spacing: 14) {
            ScreenHeader(title: p.hallName, onBack: onClose)
            ScrollView {
                VStack(spacing: 16) {
                    FramedPainting(painting: p, revealed: shown, frame: 14)
                        .frame(maxWidth: 300)
                    VStack(spacing: 6) {
                        Text(p.localizedTitle)
                            .font(Theme.font(24, .heavy))
                            .foregroundColor(Theme.ink)
                            .multilineTextAlignment(.center)
                        Text("\(p.localizedAuthor), \(p.year)")
                            .font(Theme.font(16, .bold))
                            .foregroundColor(Theme.inkSoft)
                        if complete {
                            Text(p.localizedFact)
                                .font(Theme.bodyFont)
                                .foregroundColor(Theme.ink)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 4)
                        }
                        ProgressBar(value: Double(shown.count) / 4, height: 18, tint: Theme.green,
                                    label: LF("map.painting_progress", shown.count, 4))
                            .padding(.top, 6)
                        if p.placeholder == true {
                            Text(L("gallery.placeholder_note"))
                                .font(Theme.captionFont)
                                .foregroundColor(Theme.inkSoft)
                        }
                    }
                    .creamPanel()
                    if complete {
                        PrimaryButton(L("common.share"), systemImage: "square.and.arrow.up", kind: .gold, fullWidth: true) {
                            ShareRenderer.sharePainting(p)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
        }
        .museumBackground()
        .onAppear { Analytics.screen("collection") }
    }
}
