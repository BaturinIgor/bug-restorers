//
//  PhotoFix.swift
//  UI
//
//  Owner build 76 (Collections -> Photo: "тут тоже пока слабо"): the studio is rebuilt as
//  - `PhotoHeroStage`: a gold card with a painted before -> after example (a museum scene as dusty pixels in a
//    wooden frame, a gold play arrow, the same scene restored in a gold frame with sparkles), one short line,
//    the green "New photo" button and a price pill beside it (gift + "Free", or gem + 90), not a sentence;
//  - `PhotoGallery`: the player's photos as big gilded frames centred in the space left (1 photo = one large
//    frame in the middle), a progress ring on each, paged (gold pager) only when they do not fit. No scroll.
//    With no photo yet: three empty gilded frames that open "New photo".
//  - `PhotoDustyPicture`: the saved photo itself; fragments not restored yet are shown blurred, sepia and
//    veiled (dust) rather than as big grey blocks ("pixelated preview").
//  No new strings.
//

import SwiftUI
import UIKit

// MARK: - Dusty picture

/// The player's photo with not-yet-restored fragments under a blurred sepia veil. Falls back to the pixel
/// grid (`PhotoPixelsView`) for a challenge photo, which carries no picture.
struct PhotoDustyPicture: View {
    let photo: SavedPhoto
    let painting: PhotoPainting

    var body: some View {
        if let cg = ArtImages.photo(photo.id) {
            let done = Set(photo.fragmentsDone)
            let split = max(1, painting.split)
            GeometryReader { geo in
                let side = min(geo.size.width, geo.size.height)
                ZStack {
                    Image(decorative: cg, scale: 1)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: side, height: side)
                    // dust over the fragments still to restore
                    Image(decorative: cg, scale: 1)
                        .resizable()
                        .interpolation(.medium)
                        .frame(width: side, height: side)
                        .blur(radius: side * 0.035)
                        .saturation(0.1)
                        .colorMultiply(Color(hex: "#E2C79C"))
                        .overlay(Color(hex: "#F3E6CC").opacity(0.32))
                        .overlay(fragmentLines(split: split, side: side))
                        .mask { dustMask(split: split, side: side, done: done) }
                }
                .frame(width: side, height: side)
                .clipped()
                .frame(width: geo.size.width, height: geo.size.height)
            }
            .aspectRatio(1, contentMode: .fit)
            .accessibilityHidden(true)
        } else {
            PhotoPixelsView(painting: painting, revealed: Set(photo.fragmentsDone))
        }
    }

    private func dustMask(split: Int, side: CGFloat, done: Set<Int>) -> some View {
        Canvas { ctx, _ in
            let cell = side / CGFloat(split)
            for f in 0..<(split * split) where !done.contains(f) {
                let r = CGRect(x: CGFloat(f % split) * cell, y: CGFloat(f / split) * cell, width: cell + 0.5, height: cell + 0.5)
                ctx.fill(Path(r), with: .color(.black))
            }
        }
        .frame(width: side, height: side)
    }

    /// Faint seams between the fragments (the player sees how many pieces are left).
    private func fragmentLines(split: Int, side: CGFloat) -> some View {
        Canvas { ctx, _ in
            guard split > 1 else { return }
            var p = Path()
            for k in 1..<split {
                let v = side * CGFloat(k) / CGFloat(split)
                p.move(to: CGPoint(x: v, y: 0)); p.addLine(to: CGPoint(x: v, y: side))
                p.move(to: CGPoint(x: 0, y: v)); p.addLine(to: CGPoint(x: side, y: v))
            }
            ctx.stroke(p, with: .color(Color(hex: "#7A5A32").opacity(0.45)), lineWidth: 1.5)
        }
        .frame(width: side, height: side)
        .allowsHitTesting(false)
    }
}

// MARK: - Hero

/// Example scene used for the before -> after art.
private enum PhotoExampleArt {
    static let name: String? = ["card_bg_garden", "card_bg_meadow", "card_bg_pond"].first { UIKitArt.has($0) }

    /// The example squeezed to 12 x 12 px (drawn with .none interpolation = big "photo pixels").
    static let pixelated: UIImage? = {
        guard let name, let img = UIKitArt.image(name) else { return nil }
        let px = CGSize(width: 12, height: 12)
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = 1
        return UIGraphicsImageRenderer(size: px, format: fmt).image { _ in
            let s = img.size
            let k = max(px.width / max(1, s.width), px.height / max(1, s.height))
            let w = s.width * k, h = s.height * k
            img.draw(in: CGRect(x: (px.width - w) / 2, y: (px.height - h) / 2, width: w, height: h))
        }
    }()
}

struct PhotoHeroStage: View {
    /// Side of each example picture (the stage scales to the room it has).
    let art: CGFloat
    let freeLeft: Int
    let price: Int
    let onNew: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                before
                arrow
                after
            }
            Text(L("photo.studio_text"))
                .font(Theme.font(13, .bold))
                .foregroundColor(Theme.ink)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                PrimaryButton(L("photo.new"), systemImage: "photo.on.rectangle.angled", art: "medal_frame", kind: .green,
                              fullWidth: true, fontSize: 20, action: onNew)
                    .juicePulse(freeLeft > 0, amount: 0.035, period: 1.5)
                pricePill
            }
        }
        .frame(maxWidth: 520)
        .colorPanel("panel_gold", padding: 12)
    }

    private var before: some View {
        framed("it_frame_wood") {
            ZStack {
                if let px = PhotoExampleArt.pixelated {
                    Image(uiImage: px).resizable().interpolation(.none)
                        .saturation(0.15)
                        .colorMultiply(Color(hex: "#E2C79C"))
                } else {
                    LinearGradient(colors: [Color(hex: "#B9A58A"), Color(hex: "#7E6B55")], startPoint: .top, endPoint: .bottom)
                }
            }
        }
    }

    private var after: some View {
        framed("it_frame_gold") {
            ZStack {
                if let name = PhotoExampleArt.name, let ui = UIKitArt.image(name) {
                    Image(uiImage: ui).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
                } else {
                    LinearGradient(colors: [Color(hex: "#8FD18B"), Color(hex: "#3E8E5E")], startPoint: .top, endPoint: .bottom)
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            if UIKitArt.has("it_sparkle") {
                KitImage(name: "it_sparkle")
                    .frame(width: art * 0.34, height: art * 0.34)
                    .offset(x: art * 0.06, y: -art * 0.06)
                    .allowsHitTesting(false)
            }
        }
        .shadow(color: Theme.goldLight.opacity(0.7), radius: 6)
    }

    private var arrow: some View {
        Group {
            if UIKitArt.has("ui_round_play") {
                KitImage(name: "ui_round_play")
            } else {
                Image(systemName: "arrow.right.circle.fill")
                    .resizable()
                    .foregroundColor(Theme.accent)
            }
        }
        .frame(width: max(28, art * 0.34), height: max(28, art * 0.34))
        .accessibilityHidden(true)
    }

    private func framed<C: View>(_ frame: String, @ViewBuilder content: () -> C) -> some View {
        let border = UIKitArt.has(frame) ? CardFrameArt.border(width: art) : 4
        return content()
            .frame(width: art - border * 1.4, height: art - border * 1.4)
            .clipped()
            .frame(width: art, height: art)
            .background(Theme.backgroundDeep)
            .overlay {
                if UIKitArt.has(frame) {
                    PaintedFrame(name: frame, width: art)
                } else {
                    Rectangle().strokeBorder(Theme.goldFrameGradient, lineWidth: 4)
                }
            }
            .accessibilityHidden(true)
    }

    /// Price of the next photo: "Free" with a gift, or the gem price; a pill, not a sentence.
    private var pricePill: some View {
        HStack(spacing: 5) {
            if freeLeft > 0 {
                SymbolArt("gift.fill", art: "it_icon_gift", size: 24, color: Theme.accent)
                Text(L("common.free"))
                    .font(Theme.display(15))
                    .foregroundColor(Theme.greenDark)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            } else {
                SymbolArt("diamond.fill", art: "it_gem", size: 24, color: Theme.blue)
                Text(CoinLabel.grouped(price))
                    .font(Theme.display(18))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 44)
        .frame(maxWidth: 130)
        .background(Capsule().fill(Theme.cream))
        .overlay(Capsule().strokeBorder(Theme.goldDark, lineWidth: 2))
        .layoutPriority(1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(freeLeft > 0 ? LF("photo.free_left", freeLeft) : LF("photo.extra_price", price)))
    }
}

// MARK: - Gallery

/// Grid that fits: as large tiles as possible, every photo on one page when they can be >= 96 pt,
/// otherwise as many per page as fit (with the pager under them).
enum PhotoGalleryLayout {
    struct Fit { let cols: Int; let rows: Int; let side: CGFloat }

    static func fit(count n: Int, width: CGFloat, height: CGFloat, spacing: CGFloat, label: CGFloat,
                    maxSide: CGFloat = 230, minSide: CGFloat = 96) -> Fit? {
        var all: Fit?
        var paged: Fit?
        for cols in 1...4 {
            for rows in 1...3 {
                let side = min((width - CGFloat(cols - 1) * spacing) / CGFloat(cols),
                               (height - CGFloat(rows - 1) * spacing) / CGFloat(rows) - label, maxSide)
                let cap = cols * rows
                guard side >= minSide || cap == 1 else { continue }
                if cap >= n {
                    // fewest empty seats first, then the biggest tiles
                    if let a = all {
                        let better = side > a.side + 0.5 || (abs(side - a.side) <= 0.5 && cap < a.cols * a.rows)
                        if better { all = Fit(cols: cols, rows: rows, side: side) }
                    } else {
                        all = Fit(cols: cols, rows: rows, side: side)
                    }
                } else if paged.map({ cap > $0.cols * $0.rows || (cap == $0.cols * $0.rows && side > $0.side) }) ?? true {
                    paged = Fit(cols: cols, rows: rows, side: side)
                }
            }
        }
        return all ?? paged
    }
}

struct PhotoGallery: View {
    let photos: [SavedPhoto]
    let size: CGSize
    @Binding var page: Int
    let onNew: () -> Void

    private let spacing: CGFloat = 12
    private let label: CGFloat = 24
    private let controlsH: CGFloat = 44

    var body: some View {
        if photos.isEmpty {
            emptyWall
        } else {
            let first = PhotoGalleryLayout.fit(count: photos.count, width: size.width, height: size.height,
                                               spacing: spacing, label: label)
            let needsPages = first.map { $0.cols * $0.rows < photos.count } ?? true
            let areaH = needsPages ? max(100, size.height - controlsH) : size.height
            let fit = (needsPages ? PhotoGalleryLayout.fit(count: photos.count, width: size.width, height: areaH,
                                                           spacing: spacing, label: label) : first)
                ?? PhotoGalleryLayout.Fit(cols: 1, rows: 1, side: max(60, min(size.width, areaH - label)))
            let pages = photos.collectionPages(of: fit.cols * fit.rows)
            let current = min(page, max(0, pages.count - 1))
            VStack(spacing: 4) {
                TabView(selection: Binding(get: { current }, set: { page = $0 })) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { idx, items in
                        pageView(items, fit: fit)
                            .frame(width: size.width, height: areaH)
                            .tag(idx)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(height: areaH)
                if pages.count > 1 {
                    CollectionPageControl(page: Binding(get: { current }, set: { page = $0 }), count: pages.count)
                        .frame(height: controlsH - 4)
                }
            }
            .frame(width: size.width, height: size.height)
        }
    }

    /// Rows centred both ways (a lone photo is one big frame in the middle).
    private func pageView(_ items: [SavedPhoto], fit: PhotoGalleryLayout.Fit) -> some View {
        VStack(spacing: spacing) {
            ForEach(Array(items.collectionPages(of: fit.cols).enumerated()), id: \.offset) { _, row in
                HStack(spacing: spacing) {
                    ForEach(row) { p in
                        PhotoFrameTile(photo: p, side: fit.side)
                    }
                }
            }
        }
    }

    /// No photo yet: three empty gilded frames (the middle one bigger) with a "+", any opens "New photo".
    private var emptyWall: some View {
        let side = max(70, min(150, (size.width - 2 * spacing) / 3.3, size.height - label - 8))
        return VStack(spacing: 8) {
            HStack(alignment: .center, spacing: spacing) {
                emptyFrame(side * 0.8).opacity(0.75)
                emptyFrame(side)
                emptyFrame(side * 0.8).opacity(0.75)
            }
            Text(L("photo.none"))
                .font(Theme.font(14, .heavy))
                .foregroundColor(Theme.textOnDark)
                .shadow(color: .black.opacity(0.6), radius: 0, x: 0, y: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(width: size.width, height: size.height)
    }

    private func emptyFrame(_ side: CGFloat) -> some View {
        Button {
            SoundEngine.shared.play(.click)
            onNew()
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 4).fill(Color.black.opacity(0.35))
                if UIKitArt.has("medal_frame") {
                    KitImage(name: "medal_frame").frame(width: side * 0.42, height: side * 0.42).opacity(0.85)
                } else {
                    Image(systemName: "plus").font(.system(size: side * 0.3, weight: .heavy)).foregroundColor(Theme.goldLight)
                }
            }
            .padding(UIKitArt.has("it_frame_gold") ? CardFrameArt.border(width: side) * 0.7 : 4)
            .frame(width: side, height: side)
            .overlay {
                if UIKitArt.has("it_frame_gold") {
                    PaintedFrame(name: "it_frame_gold", width: side)
                } else {
                    Rectangle().strokeBorder(Theme.goldFrameGradient, lineWidth: 5)
                }
            }
            .shadow(color: .black.opacity(0.4), radius: 5, x: 0, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L("photo.new")))
    }
}

/// One photo in a gilded frame: the picture (dust over fragments to restore), a progress ring in the corner,
/// a check once restored, and its title on a small plaque under the frame.
struct PhotoFrameTile: View {
    let photo: SavedPhoto
    let side: CGFloat

    var body: some View {
        let total = max(1, PhotoStudio.shared.fragmentCount(photo))
        let done = photo.fragmentsDone.count
        let complete = done >= total
        let frame = complete ? "it_frame_gold" : "it_frame_bronze"
        let border = UIKitArt.has(frame) ? CardFrameArt.border(width: side) : 5
        let ring = max(30, min(48, side * 0.24))
        return Button {
            SoundEngine.shared.play(.click)
            AppRouter.shared.push(.photoDetail(photo.id))
        } label: {
            VStack(spacing: 4) {
                ZStack {
                    Theme.backgroundDeep
                    if let p = PhotoBridge.painting(photo) {
                        PhotoDustyPicture(photo: photo, painting: p)
                    }
                }
                .frame(width: side - border * 1.4, height: side - border * 1.4)
                .clipped()
                .frame(width: side, height: side)
                .overlay {
                    if UIKitArt.has(frame) {
                        PaintedFrame(name: frame, width: side)
                    } else {
                        Rectangle().strokeBorder(Theme.goldFrameGradient, lineWidth: 5)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    Group {
                        if complete {
                            TodayCheckBadge(size: ring * 0.8)
                        } else {
                            CollectionRing(value: Double(done) / Double(total), size: ring, label: "\(done)/\(total)")
                        }
                    }
                    .padding(border * 0.8)
                }
                .shadow(color: complete ? Theme.gold.opacity(0.6) : .black.opacity(0.4), radius: complete ? 7 : 5, x: 0, y: 3)
                Text(PhotoBridge.title(photo))
                    .font(Theme.heading(14))
                    .foregroundColor(Theme.textOnDark)
                    .shadow(color: .black.opacity(0.7), radius: 0, x: 0, y: 1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: side, height: 20)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(PhotoBridge.title(photo)), \(done)/\(total)"))
        .accessibilityAddTraits(.isButton)
    }
}
