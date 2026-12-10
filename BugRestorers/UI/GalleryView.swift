//
//  GalleryView.swift
//  UI
//
//  collection = Gallery: museum halls (horizontal chips), paintings of the hall in a 2-column
//  grid with fragment progress 0/4, a special "Masterpieces" hall for finished weekly events.
//  A full hall grants a gold pack once (Economy.completeHall).
//

import SwiftUI

/// Painting: the real picture (Resources/Paintings) when bundled, flat pixel colours otherwise.
/// Fragments (2x2 quadrants) not in `revealed` look like an old dirty canvas: blurred, faded, under grime.
struct PaintingThumb: View {
    let painting: Painting
    var revealed: Set<Int> = [0, 1, 2, 3]

    var body: some View {
        let real = ArtImages.painting(painting.id)
        Canvas { ctx, size in
            let full = CGRect(origin: .zero, size: size)
            if let real {
                ctx.draw(Image(decorative: real, scale: 1), in: full)
            } else {
                let w = max(1, painting.width), h = max(1, painting.height)
                let cw = size.width / CGFloat(w), ch = size.height / CGFloat(h)
                for y in 0..<h {
                    for x in 0..<w {
                        let rect = CGRect(x: CGFloat(x) * cw, y: CGFloat(y) * ch, width: cw + 0.4, height: ch + 0.4)
                        ctx.fill(Path(rect), with: .color(painting.color(x: x, y: y).color))
                    }
                }
            }
            for q in 0..<4 where !revealed.contains(q) {
                let rect = CGRect(x: CGFloat(q % 2) * size.width / 2, y: CGFloat(q / 2) * size.height / 2,
                                  width: size.width / 2 + 0.4, height: size.height / 2 + 0.4)
                var dirty = ctx
                dirty.clip(to: Path(rect))
                if let real {
                    var blurred = dirty
                    blurred.addFilter(.blur(radius: max(3, size.width * 0.03)))
                    blurred.addFilter(.saturation(0.25))
                    blurred.draw(Image(decorative: real, scale: 1), in: full.insetBy(dx: -8, dy: -8))
                }
                let grime = Theme.grimeColors[wrapping: (q + 1)]
                dirty.fill(Path(rect), with: .color(grime.opacity(real == nil ? 1 : 0.62)))
                dirty.fill(Path(rect), with: .linearGradient(Gradient(colors: [Color.white.opacity(0.10), Color.black.opacity(0.30)]),
                                                             startPoint: CGPoint(x: rect.minX, y: rect.minY),
                                                             endPoint: CGPoint(x: rect.maxX, y: rect.maxY)))
            }
            if revealed.count < 4 {
                // seams between cleaned and dirty parts
                ctx.stroke(Path { p in
                    p.move(to: CGPoint(x: size.width / 2, y: 0)); p.addLine(to: CGPoint(x: size.width / 2, y: size.height))
                    p.move(to: CGPoint(x: 0, y: size.height / 2)); p.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                }, with: .color(Color.black.opacity(0.18)), lineWidth: 1)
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
                    .font(Theme.heading(26))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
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
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .fixedSize(horizontal: false, vertical: true)
                if frags.count == 4 {
                    VStack(spacing: 0) {
                        Text(verbatim: p.localizedAuthor).lineLimit(1).minimumScaleFactor(0.65)
                        Text(verbatim: String(p.year)).opacity(0.8)
                    }
                    .font(Theme.font(11, .bold))
                    .foregroundColor(Theme.textOnDarkSoft)
                } else {
                    Text(LF("map.painting_progress", frags.count, 4))
                        .font(Theme.font(11, .bold))
                        .foregroundColor(Theme.textOnDarkSoft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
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
                            .font(Theme.heading(24))
                            .fixedSize(horizontal: false, vertical: true)
                            .foregroundColor(Theme.ink)
                            .multilineTextAlignment(.center)
                        Text(verbatim: "\(p.localizedAuthor), \(String(p.year))")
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
        .museumBackground("bg_collections")
        .onAppear { Analytics.screen("collection") }
    }
}
