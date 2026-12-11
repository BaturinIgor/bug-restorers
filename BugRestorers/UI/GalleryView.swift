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
    @State private var page = 0
    /// Hall list popup (game popup instead of a system menu).
    @State private var pickingHall = false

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
                    .font(Theme.heading(24))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(Theme.textOnDark)
                    .shadow(color: .black.opacity(0.7), radius: 2, y: 1)
                Spacer()
                InfoPill(systemImage: "photo.artframe",
                         text: "\(store.state.completedPaintings.count)/\(PaintingStore.shared.paintings.count)",
                         art: "medal_frame")
            }
            .padding(.horizontal, 16)

            hallPicker
                .padding(.horizontal, 16)

            // The hall's paintings as a paged wall of framed pictures (2x2 on iPhone SE, more on bigger
            // screens): no endless scroll.
            GeometryReader { geo in
                wall(size: geo.size)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        .padding(.top, 6)
        .overlay {
            if pickingHall {
                hallPopup
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: pickingHall)
        .onAppear(perform: claimHalls)
    }

    // MARK: Hall picker (arrows + menu instead of a sideways-scrolling chip strip)

    private var hallIndex: Int { halls.firstIndex(of: selected) ?? 0 }

    private func select(_ h: GalleryHall) {
        Haptics.shared.selection()
        withAnimation(.easeInOut(duration: 0.2)) {
            selected = h
            page = 0
        }
    }

    private var hallPicker: some View {
        let total = paintings(selected).count
        return HStack(spacing: 8) {
            hallArrow(back: true)
            Button {
                SoundEngine.shared.play(.click)
                Haptics.shared.selection()
                pickingHall = true
            } label: {
                HStack(spacing: 8) {
                    VStack(spacing: 0) {
                        Text(selected.title)
                            .font(Theme.heading(19))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.55)
                            .shadow(color: Color(hex: "#5A1420"), radius: 0, x: 0, y: 1.5)
                        Text(verbatim: total > 0 ? "\(done(selected))/\(total)" : "-")
                            .font(Theme.display(13))
                            .foregroundColor(Theme.goldLight)
                    }
                    .frame(maxWidth: .infinity)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundColor(Theme.goldLight)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(Capsule().fill(LinearGradient(colors: [Color(hex: "#9C2C3A"), Color(hex: "#6A1724")],
                                                          startPoint: .top, endPoint: .bottom)))
                .overlay(Capsule().strokeBorder(Theme.goldLight, lineWidth: 2))
                .shadow(color: .black.opacity(0.35), radius: 4, x: 0, y: 2)
            }
            .buttonStyle(.plain)
            hallArrow(back: false)
        }
    }

    /// Every hall as an equal tile (title + done/total), the current one ticked; tap selects and closes.
    private var hallPopup: some View {
        GeometryReader { geo in
            let list = halls
            let cols = geo.size.width > 600 ? 3 : 2
            let rows = (list.count + cols - 1) / cols
            let gap: CGFloat = 8
            // The panel body: what is left of this screen area after the ribbon, the X and the margins.
            let bodyH = max(200, geo.size.height - 140)
            let rowH = max(44, min(64, (bodyH - gap * CGFloat(rows - 1)) / CGFloat(max(1, rows))))
            Popup(title: L("museum.halls"), onClose: { pickingHall = false }) {
                VStack(spacing: gap) {
                    ForEach(Array(stride(from: 0, to: list.count, by: cols)), id: \.self) { start in
                        HStack(spacing: gap) {
                            ForEach(start..<(start + cols), id: \.self) { k in
                                if k < list.count {
                                    hallTile(list[k], height: rowH)
                                } else {
                                    Color.clear.frame(maxWidth: .infinity).frame(height: rowH)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 4)
                .padding(.bottom, 8)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private func hallTile(_ h: GalleryHall, height: CGFloat) -> some View {
        let t = paintings(h).count
        let current = h == selected
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button {
            select(h)
            pickingHall = false
        } label: {
            VStack(spacing: 1) {
                Text(h.title)
                    .font(Theme.heading(14))
                    .foregroundColor(Theme.ink)
                    .multilineTextAlignment(.center)
                    .labelLines(h.title, 2, minScale: 0.86)
                Text(verbatim: t > 0 ? "\(done(h))/\(t)" : "-")
                    .font(Theme.display(13))
                    .foregroundColor(current ? Theme.greenDark : Theme.inkSoft)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(shape.fill(current ? Theme.green.opacity(0.22) : Theme.cream))
            .overlay(shape.strokeBorder(current ? Theme.green : Theme.goldDark.opacity(0.5), lineWidth: current ? 3 : 1.5))
            .overlay(alignment: .topTrailing) {
                if current {
                    PaintedGlyph(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(Theme.green)
                        .background(Circle().fill(Color.white))
                        .offset(x: 4, y: -4)
                }
            }
            .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: t > 0 ? "\(h.title) \(done(h))/\(t)" : h.title))
    }

    private func hallArrow(back: Bool) -> some View {
        let i = hallIndex
        let target = back ? i - 1 : i + 1
        let enabled = halls.indices.contains(target)
        return Button {
            guard enabled else { return }
            select(halls[target])
        } label: {
            ZStack {
                if UIKitArt.has("ui_round_back") {
                    KitImage(name: "ui_round_back")
                        .scaleEffect(x: back ? 1 : -1, y: 1)
                } else {
                    Circle().fill(Theme.goldGradient)
                    Image(systemName: back ? "chevron.left" : "chevron.right")
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundColor(Theme.ink)
                }
            }
            .frame(width: 40, height: 40)
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.35)
        .disabled(!enabled)
    }

    // MARK: Wall

    @ViewBuilder private func wall(size: CGSize) -> some View {
        let list = paintings(selected)
        if list.isEmpty {
            VStack(spacing: 12) {
                SymbolArt("photo.on.rectangle.angled", art: "medal_frame", size: 50, color: Theme.gold)
                Text(L("gallery.empty"))
                    .font(Theme.bodyFont)
                    .foregroundColor(Theme.textOnDark)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(24)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.black.opacity(0.35)))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let spacing: CGFloat = 12
            let controlsH: CGFloat = 44
            let cols = size.width > 700 ? 4 : (size.width > 500 ? 3 : 2)
            let areaH = max(160, size.height - controlsH)
            let rows = max(1, min(3, Int((areaH + spacing) / (175 + spacing))))
            let pages = list.collectionPages(of: cols * rows)
            let cellW = (size.width - CGFloat(cols - 1) * spacing) / CGFloat(cols)
            let cellH = (areaH - CGFloat(rows - 1) * spacing) / CGFloat(rows)
            let current = min(page, max(0, pages.count - 1))
            let masterpiece = selected == .masterpieces
            VStack(spacing: 6) {
                TabView(selection: Binding(get: { current }, set: { page = $0 })) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { idx, items in
                        VStack(spacing: spacing) {
                            ForEach(Array(items.collectionPages(of: cols).enumerated()), id: \.offset) { _, row in
                                HStack(spacing: spacing) {
                                    ForEach(row) { p in
                                        paintingCell(p, masterpiece: masterpiece, size: CGSize(width: cellW, height: cellH))
                                    }
                                    if row.count < cols {
                                        ForEach(0..<(cols - row.count), id: \.self) { _ in
                                            Color.clear.frame(width: cellW, height: cellH)
                                        }
                                    }
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(width: size.width, height: areaH, alignment: .top)
                        .tag(idx)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(height: areaH)
                .id(selected.id)
                CollectionPageControl(page: Binding(get: { current }, set: { page = $0 }), count: pages.count)
                    .frame(height: controlsH - 6)
            }
        }
    }

    private func paintingCell(_ p: Painting, masterpiece: Bool, size: CGSize) -> some View {
        let frags = masterpiece ? Set([0, 1, 2, 3]) : Set(economy.fragmentsDone(paintingId: p.id))
        let textH: CGFloat = 40
        let boxW = size.width, boxH = max(60, size.height - textH - 4)
        let frameName = masterpiece ? "it_frame_rainbow" : (frags.count == 4 ? "it_frame_gold" : (frags.isEmpty ? "it_frame_wood" : "it_frame_bronze"))
        let frameRef = min(boxW, boxH) * 0.62
        let border = UIKitArt.has(frameName) ? CardFrameArt.border(width: frameRef) * 0.85 : 6
        let innerW = max(1, boxW - border * 2), innerH = max(1, boxH - border * 2)
        // fill the frame's opening with the painting (cropped, centred), whatever its proportions
        let r = CGFloat(max(1, p.width)) / CGFloat(max(1, p.height))
        let fillW = innerW / innerH > r ? innerW : innerH * r
        let fillH = innerW / innerH > r ? innerW / r : innerH
        return Button {
            guard !frags.isEmpty else {
                AppRouter.shared.showToast(L("map.painting_hidden"))
                return
            }
            SoundEngine.shared.play(.click)
            AppRouter.shared.push(.paintingDetail(p.id))
        } label: {
            VStack(spacing: 4) {
                PaintingThumb(painting: p, revealed: frags)
                    .frame(width: fillW, height: fillH)
                    .frame(width: innerW, height: innerH)
                    .clipped()
                    .overlay {
                        if frags.isEmpty {
                            SymbolArt("lock.fill", art: "ic_lock", size: min(innerW, innerH) * 0.22, color: Theme.cream)
                        }
                    }
                    .padding(border)
                    .background(Theme.backgroundDeep)
                    .overlay {
                        if UIKitArt.has(frameName) {
                            PaintedFrame(name: frameName, width: frameRef)
                        } else {
                            Rectangle().strokeBorder(Theme.goldFrameGradient, lineWidth: 6)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if frags.count == 4 && !masterpiece {
                            TodayCheckBadge(size: 24).padding(4) // inside the frame: the page clips overflow
                        }
                    }
                    .shadow(color: .black.opacity(0.5), radius: 6, x: 0, y: 4)
                VStack(spacing: 1) {
                    Text(frags.isEmpty ? L("gallery.unknown") : p.localizedTitle)
                        .font(Theme.font(13, .heavy))
                        .foregroundColor(Theme.textOnDark)
                        .multilineTextAlignment(.center)
                        .labelLines(frags.isEmpty ? L("gallery.unknown") : p.localizedTitle)
                    Group {
                        if frags.count == 4 {
                            Text(verbatim: "\(p.localizedAuthor), \(String(p.year))")
                        } else {
                            Text(LF("map.painting_progress", frags.count, 4))
                        }
                    }
                    .font(Theme.font(12, .bold))
                    .foregroundColor(Theme.textOnDarkSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                }
                .shadow(color: .black.opacity(0.8), radius: 1.5, y: 1)
                .frame(width: boxW, height: textH, alignment: .top)
            }
            .frame(width: size.width, height: size.height, alignment: .top)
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
            GeometryReader { geo in
              // Fits without a scroll: the framed painting takes what the text panel leaves.
              CollectionsFit {
                VStack(spacing: 14) {
                    FramedPainting(painting: p, revealed: shown, frame: 14)
                        .frame(maxWidth: 300, maxHeight: max(180, geo.size.height - (complete ? 330 : 220)))
                        .overlay(alignment: .bottom) {
                            // Painted «Restored» ribbon over the bottom rail of a finished painting's frame.
                            if complete && UIKitArt.has("ribbon_restored") {
                                RestoredRibbon(text: L("complete.stamp"), width: 230)
                                    .offset(y: 10)
                                    .allowsHitTesting(false)
                            }
                        }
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
                .padding(.bottom, 20)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
              }
            }
        }
        .museumBackground("bg_collections")
        .onAppear { Analytics.screen("collection") }
    }
}
