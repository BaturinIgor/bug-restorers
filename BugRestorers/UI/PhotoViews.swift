//
//  PhotoViews.swift
//  UI
//
//  "Restore your photo" (doc 09 1.3, feature `.photo` from level 22):
//  - PhotoStudioView (Collections -> Photo): weekly allowance, the player's photos with their progress;
//  - PhotoNewView: PhotosPicker (iOS 16) -> square crop (drag + zoom) -> difficulty -> a consent note ->
//    live pixelization preview (`PhotoPixelizer`) -> create (free this week, else gems);
//  - PhotoDetailView: the 4 fragments to play, the challenge link (ShareLink), hide;
//  - PhotoCompleteView: the restored photo, share the challenge;
//  - PhotoChallengeView: an incoming link (onOpenURL): sender, difficulty, a veiled preview, accept.
//  No photo leaves the device: the link carries only the 12-colour pixel grid (<= 280 bytes).
//

import SwiftUI
import PhotosUI
import UIKit

// MARK: - Bridge

/// SavedPhoto (GameCore) -> PhotoPainting (Game).
@MainActor
enum PhotoBridge {
    static func painting(_ saved: SavedPhoto) -> PhotoPainting? {
        guard let diff = PhotoDifficulty(rawValue: saved.difficulty), !saved.palette.isEmpty,
              saved.pixels.count == diff.size * diff.size else { return nil }
        return PhotoPainting(width: diff.size, height: diff.size, palette: saved.palette.map { RGB(hex: $0) },
                             pixels: saved.pixels, difficulty: diff, seed: saved.seed)
    }

    static func title(_ saved: SavedPhoto) -> String {
        if saved.fromChallenge, let name = saved.senderName, !name.isEmpty { return LF("photo.title_from", name) }
        return L("photo.my_photo")
    }

    static func difficultyName(_ d: PhotoDifficulty) -> String {
        switch d {
        case .easy: return L("photo.diff.easy")
        case .medium: return L("photo.diff.medium")
        case .hard: return L("photo.diff.hard")
        }
    }

    /// Name sent with a challenge (filtered; a preset nick when empty or not allowed).
    static var senderName: String {
        let raw = SaveStore.shared.state.settings.playerName
        let clean = NameFilter.sanitize(raw)
        if !clean.isEmpty && NameFilter.isAllowed(clean) { return clean }
        return NameFilter.presetNicks.first ?? "Restorer"
    }
}

/// Pixel grid of a photo painting; fragments not in `revealed` are shown under grey dust.
struct PhotoPixelsView: View {
    let painting: PhotoPainting
    var revealed: Set<Int>? = nil
    /// The saved photo itself: when present, restored fragments show the real picture instead of big pixels.
    var image: CGImage? = nil

    var body: some View {
        Canvas { ctx, size in
            let w = max(1, painting.width), h = max(1, painting.height)
            let cell = min(size.width / CGFloat(w), size.height / CGFloat(h))
            if let image {
                ctx.draw(Image(decorative: image, scale: 1),
                         in: CGRect(x: 0, y: 0, width: cell * CGFloat(w), height: cell * CGFloat(h)))
            }
            for y in 0..<h {
                for x in 0..<w {
                    let rgb = painting.color(x: x, y: y)
                    let frag = painting.fragment(x: x, y: y)
                    let rect = CGRect(x: CGFloat(x) * cell, y: CGFloat(y) * cell, width: cell + 0.4, height: cell + 0.4)
                    if revealed?.contains(frag) ?? true {
                        if image == nil { ctx.fill(Path(rect), with: .color(rgb.color)) }
                    } else {
                        let g = (rgb.r + rgb.g + rgb.b) / 3
                        ctx.fill(Path(rect), with: .color(Color(red: g * 0.6 + 0.2, green: g * 0.6 + 0.18, blue: g * 0.6 + 0.15)))
                    }
                }
            }
        }
        .aspectRatio(CGFloat(max(1, painting.width)) / CGFloat(max(1, painting.height)), contentMode: .fit)
        .accessibilityHidden(true)
    }
}

// MARK: - Studio (Collections segment)

struct PhotoStudioView: View {
    @ObservedObject private var studio = PhotoStudio.shared

    private var photos: [SavedPhoto] { studio.photos.filter { !$0.hidden }.sorted { $0.createdAt > $1.createdAt } }

    @State private var page = 0

    // Studio panel on top, the photos below as a paged grid (no endless scroll).
    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 8) {
                Text(L("photo.studio_text"))
                    .font(Theme.font(14, .semibold))
                    .foregroundColor(Theme.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                PrimaryButton(L("photo.new"), systemImage: "photo.on.rectangle.angled", art: "medal_frame", kind: .green, fullWidth: true) {
                    AppRouter.shared.push(.photoNew)
                }
                Text(studio.freeLeftThisWeek > 0 ? LF("photo.free_left", studio.freeLeftThisWeek)
                                                 : LF("photo.extra_price", studio.extraPriceGems))
                    .font(Theme.font(12, .bold))
                    .foregroundColor(Theme.inkSoft)
            }
            .creamPanel()
            if photos.isEmpty {
                Text(L("photo.none"))
                    .font(Theme.font(14, .semibold))
                    .foregroundColor(Theme.textOnDarkSoft)
                    .multilineTextAlignment(.center)
                Spacer(minLength: 0)
            } else {
                GeometryReader { geo in
                    grid(size: geo.size)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    private func grid(size: CGSize) -> some View {
        let spacing: CGFloat = 12
        let controlsH: CGFloat = 44
        let cols = size.width > 600 ? 3 : 2
        let areaH = max(160, size.height - controlsH)
        let cellW = (size.width - CGFloat(cols - 1) * spacing) / CGFloat(cols)
        // a tile is about its picture (square-ish) plus the title and the bar
        let rows = max(1, Int((areaH + spacing) / (min(cellW, 150) + 70 + spacing)))
        let pages = photos.collectionPages(of: cols * rows)
        let current = min(page, max(0, pages.count - 1))
        let cellH = (areaH - CGFloat(rows - 1) * spacing) / CGFloat(rows)
        return VStack(spacing: 6) {
            TabView(selection: Binding(get: { current }, set: { page = $0 })) {
                ForEach(Array(pages.enumerated()), id: \.offset) { idx, items in
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: cols), spacing: spacing) {
                        ForEach(items) { p in
                            PhotoTile(photo: p, maxPicture: max(60, cellH - 70))
                        }
                    }
                    .frame(width: size.width, height: areaH, alignment: .top)
                    .tag(idx)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: areaH)
            CollectionPageControl(page: Binding(get: { current }, set: { page = $0 }), count: pages.count)
                .frame(height: controlsH - 6)
        }
    }
}

struct PhotoTile: View {
    let photo: SavedPhoto
    /// Caps the picture's height so a page of tiles fits the screen (nil = natural size).
    var maxPicture: CGFloat? = nil

    var body: some View {
        Button {
            SoundEngine.shared.play(.click)
            AppRouter.shared.push(.photoDetail(photo.id))
        } label: {
            VStack(spacing: 6) {
                if let p = PhotoBridge.painting(photo) {
                    PhotoPixelsView(painting: p, revealed: Set(photo.fragmentsDone), image: ArtImages.photo(photo.id))
                        .padding(4)
                        .background(Theme.goldFrameGradient)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .frame(maxHeight: maxPicture)
                }
                Text(PhotoBridge.title(photo))
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                ProgressBar(value: Double(photo.fragmentsDone.count) / Double(max(1, PhotoStudio.shared.fragmentCount(photo))),
                            height: 10, tint: Theme.green,
                            label: "\(photo.fragmentsDone.count)/\(PhotoStudio.shared.fragmentCount(photo))")
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.creamGradient))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - New photo

struct PhotoNewView: View {
    let onClose: () -> Void
    @ObservedObject private var studio = PhotoStudio.shared
    @State private var item: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var zoom: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var dragStart: CGSize = .zero
    @State private var difficulty: PhotoDifficulty = .easy
    @State private var preview: PhotoPainting?
    @State private var loading = false

    var body: some View {
        VStack(spacing: 10) {
            ScreenHeader(title: L("photo.new"), onBack: onClose)
                .padding(.horizontal, 16)
            ScrollView {
                VStack(spacing: 14) {
                    PhotosPicker(selection: $item, matching: .images) {
                        Label(L(image == nil ? "photo.pick" : "photo.pick_other"), systemImage: "photo.fill")
                            .font(Theme.font(17, .heavy))
                            .foregroundColor(Theme.ink)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(RoundedRectangle(cornerRadius: Theme.cornerRadius).fill(Theme.goldGradient))
                    }
                    if loading { ProgressView().tint(Theme.goldLight) }
                    if let image {
                        PhotoCropper(image: image, zoom: $zoom, offset: $offset, dragStart: $dragStart) { refresh() }
                            .frame(width: 260, height: 260)
                        difficultyPicker
                        previewBlock
                    }
                    Text(L("photo.consent"))
                        .font(Theme.font(12, .semibold))
                        .foregroundColor(Theme.textOnDarkSoft)
                        .multilineTextAlignment(.center)
                    if preview != nil { createButton }
                }
                .padding(16)
            }
        }
        .museumBackground()
        .onChange(of: item) { newItem in load(newItem) }
        .onAppear { Analytics.screen("photo_new") }
    }

    private var difficultyPicker: some View {
        HStack(spacing: 8) {
            ForEach(PhotoDifficulty.allCases, id: \.rawValue) { d in
                Button {
                    difficulty = d
                    Haptics.shared.selection()
                    refresh()
                } label: {
                    VStack(spacing: 2) {
                        Text(PhotoBridge.difficultyName(d)).font(Theme.font(14, .heavy))
                        Text("\(d.size)x\(d.size)").font(Theme.font(11, .bold))
                    }
                    .foregroundColor(difficulty == d ? Theme.ink : Theme.textOnDarkSoft)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 12)
                        .fill(difficulty == d ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.black.opacity(0.35))))
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder private var previewBlock: some View {
        if let preview {
            VStack(spacing: 6) {
                Text(L("photo.preview"))
                    .font(Theme.font(13, .heavy))
                    .foregroundColor(Theme.textOnDarkSoft)
                PhotoPixelsView(painting: preview)
                    .frame(width: 180, height: 180)
                    .padding(5)
                    .background(Theme.goldFrameGradient)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private var createButton: some View {
        Group {
            if studio.freeLeftThisWeek > 0 {
                PrimaryButton(L("photo.create_free"), systemImage: "wand.and.stars", kind: .green, fullWidth: true) {
                    create(source: "free")
                }
            } else {
                GemPriceButton(price: studio.extraPriceGems, kind: .blue, fontSize: 17, fullWidth: true, title: L("photo.create")) {
                    guard Economy.shared.canAfford(.gems, studio.extraPriceGems) else { return false }
                    create(source: "gems")
                    return true
                }
            }
        }
    }

    private func load(_ newItem: PhotosPickerItem?) {
        guard let newItem else { return }
        loading = true
        Task { @MainActor in
            defer { loading = false }
            guard let data = try? await newItem.loadTransferable(type: Data.self), let img = UIImage(data: data) else {
                AppRouter.shared.showToast(L("photo.load_failed"))
                return
            }
            image = PhotoCropper.downscaled(img, maxSide: 900)
            zoom = 1
            offset = .zero
            dragStart = .zero
            refresh()
        }
    }

    /// Re-pixelizes the visible square (crop + zoom) at the chosen difficulty.
    private func refresh() {
        guard let image, let square = PhotoCropper.crop(image, zoom: zoom, offset: offset, viewSide: 260) else { return }
        preview = PhotoPixelizer.pixelize(image: square, difficulty: difficulty)
    }

    private func create(source: String) {
        guard let preview, let saved = studio.create(preview, source: source) else {
            AppRouter.shared.showToast(L("photo.create_failed"))
            return
        }
        if let image, let square = PhotoCropper.crop(image, zoom: zoom, offset: offset, viewSide: 260) {
            ArtImages.savePhoto(saved.id, image: square)   // the real photo under the board cells
        }
        studio.markConsentNoteShown()
        SoundEngine.shared.play(.stamp)
        Haptics.shared.success()
        AppRouter.shared.replace(.photoNew, with: .photoDetail(saved.id))
    }
}

/// Square crop: drag to move, pinch (iOS 16 MagnificationGesture) or slider to zoom.
struct PhotoCropper: View {
    let image: UIImage
    @Binding var zoom: CGFloat
    @Binding var offset: CGSize
    @Binding var dragStart: CGSize
    let onChange: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { geo in
                let side = geo.size.width
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: side * zoom, height: side * zoom)
                    .offset(offset)
                    .frame(width: side, height: side)
                    .clipped()
                    .overlay(Rectangle().strokeBorder(Theme.goldLight, lineWidth: 3))
                    .overlay(grid)
                    .gesture(
                        DragGesture()
                            .onChanged { v in
                                offset = clamp(CGSize(width: dragStart.width + v.translation.width,
                                                      height: dragStart.height + v.translation.height), side: side)
                            }
                            .onEnded { _ in
                                dragStart = offset
                                onChange()
                            }
                    )
                    .simultaneousGesture(
                        MagnificationGesture()
                            .onChanged { s in zoom = max(1, min(4, s)) }
                            .onEnded { _ in
                                offset = clamp(offset, side: side)
                                dragStart = offset
                                onChange()
                            }
                    )
            }
            Slider(value: $zoom, in: 1...4) { editing in
                if !editing { onChange() }
            }
            .tint(Theme.gold)
        }
    }

    private var grid: some View {
        Canvas { ctx, size in
            for k in 1..<3 {
                let x = size.width * CGFloat(k) / 3, y = size.height * CGFloat(k) / 3
                var p = Path()
                p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: size.height))
                p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y))
                ctx.stroke(p, with: .color(Color.white.opacity(0.35)), lineWidth: 1)
            }
        }
        .allowsHitTesting(false)
    }

    private func clamp(_ o: CGSize, side: CGFloat) -> CGSize {
        let limit = side * (zoom - 1) / 2 + side * 0.25
        return CGSize(width: max(-limit, min(limit, o.width)), height: max(-limit, min(limit, o.height)))
    }

    static func downscaled(_ img: UIImage, maxSide: CGFloat) -> UIImage {
        let s = img.size
        let k = min(1, maxSide / max(s.width, s.height))
        guard k < 1 else { return img }
        let size = CGSize(width: s.width * k, height: s.height * k)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
    }

    /// The square the player sees in a `viewSide` frame (scaledToFill x zoom, moved by `offset`).
    static func crop(_ img: UIImage, zoom: CGFloat, offset: CGSize, viewSide: CGFloat) -> UIImage? {
        let s = img.size
        guard s.width > 0, s.height > 0 else { return nil }
        let fill = max(viewSide / s.width, viewSide / s.height) * zoom
        let drawn = CGSize(width: s.width * fill, height: s.height * fill)
        let origin = CGPoint(x: (viewSide - drawn.width) / 2 + offset.width, y: (viewSide - drawn.height) / 2 + offset.height)
        let out = CGSize(width: 256, height: 256)
        let k = out.width / viewSide
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: out, format: format).image { _ in
            img.draw(in: CGRect(x: origin.x * k, y: origin.y * k, width: drawn.width * k, height: drawn.height * k))
        }
    }
}

// MARK: - Detail

struct PhotoDetailView: View {
    let photoId: String
    let onClose: () -> Void
    @ObservedObject private var studio = PhotoStudio.shared

    private var photo: SavedPhoto? { studio.photos.first { $0.id == photoId } }

    var body: some View {
        VStack(spacing: 10) {
            ScreenHeader(title: photo.map { PhotoBridge.title($0) } ?? L("photo.title"), onBack: onClose)
                .padding(.horizontal, 16)
            if let photo, let painting = PhotoBridge.painting(photo) {
                CollectionsFit {
                    VStack(spacing: 14) {
                        PhotoPixelsView(painting: painting, revealed: Set(photo.fragmentsDone), image: ArtImages.photo(photo.id))
                            .frame(width: 240, height: 240)
                            .padding(6)
                            .background(Theme.goldFrameGradient)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        PhotoFragmentsGrid(photo: photo)
                        PhotoShareButton(photoId: photo.id)
                        Button(L("photo.hide")) {
                            studio.hide(photoId: photo.id)
                            onClose()
                        }
                        .font(Theme.font(14, .bold))
                        .foregroundColor(Theme.textOnDarkSoft)
                    }
                    .padding(16)
                }
            } else {
                Spacer()
                Text(L("photo.missing")).foregroundColor(Theme.textOnDarkSoft)
                Spacer()
            }
        }
        .museumBackground()
        .onAppear { Analytics.screen("photo_detail") }
    }
}

struct PhotoFragmentsGrid: View {
    let photo: SavedPhoto

    var body: some View {
        let n = PhotoStudio.shared.fragmentCount(photo)
        let side = max(1, Int(Double(n).squareRoot().rounded()))
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: side), spacing: 8) {
            ForEach(0..<n, id: \.self) { f in
                fragmentButton(f)
            }
        }
    }

    private func fragmentButton(_ f: Int) -> some View {
        let done = photo.fragmentsDone.contains(f)
        let mine = f < photo.moves.count ? photo.moves[f] : 0
        let theirs = photo.senderMoves.flatMap { f < $0.count ? $0[f] : nil }
        return Button {
            AppRouter.shared.requestLevel(.photo(photoId: photo.id, fragment: f))
        } label: {
            VStack(spacing: 3) {
                HStack(spacing: 4) {
                    Image(systemName: done ? "checkmark.seal.fill" : "play.fill")
                    Text("\(f + 1)")
                }
                .font(Theme.font(14, .heavy))
                if done && mine > 0 {
                    Text(LF("photo.moves", mine)).font(Theme.font(11, .bold))
                }
                if let theirs, theirs > 0 {
                    Text(LF("photo.sender_moves", theirs)).font(Theme.font(11, .bold))
                }
            }
            .foregroundColor(done ? Theme.greenDark : Theme.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 12).fill(done ? AnyShapeStyle(Theme.creamDark) : AnyShapeStyle(Theme.goldGradient)))
        }
        .buttonStyle(.plain)
    }
}

/// Challenge link. A UIActivityViewController bridge (ShareLink has no completion on iOS 16) so that
/// photo_shared is logged only when the share sheet reports a completed share (impl_ui_v2_requests 2).
struct PhotoShareButton: View {
    let photoId: String
    @State private var shareItem: ShareURLItem?

    var body: some View {
        Button {
            shareItem = PhotoStudio.shared.challengeURL(photoId: photoId, senderName: PhotoBridge.senderName)
                .map { ShareURLItem(url: $0) }
        } label: {
            Label(L("photo.share_challenge"), systemImage: "square.and.arrow.up")
                .font(Theme.font(16, .heavy))
                .foregroundColor(Theme.ink)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: Theme.cornerRadius).fill(Theme.goldGradient))
        }
        .buttonStyle(.plain)
        .sheet(item: $shareItem) { item in
            ActivityShareSheet(items: [L("photo.share_message"), item.url]) { completed in
                if completed { PhotoStudio.shared.logPhotoShared(photoId: photoId) }
                shareItem = nil
            }
            .ignoresSafeArea()
        }
    }
}

/// Identifiable wrapper for `.sheet(item:)`.
struct ShareURLItem: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

/// UIActivityViewController with a completion callback (true = the user shared, false = cancelled).
struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    let onDone: (Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        vc.completionWithItemsHandler = { _, completed, _, _ in
            DispatchQueue.main.async { onDone(completed) }
        }
        return vc
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - Complete

struct PhotoCompleteView: View {
    let photoId: String
    let onClose: () -> Void
    @State private var shown = false
    @State private var burst = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var photo: SavedPhoto? { PhotoStudio.shared.photos.first { $0.id == photoId } }

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Text(L("photo.complete_title"))
                .font(Theme.heading(30))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundColor(Theme.goldLight)
            if let photo, let p = PhotoBridge.painting(photo) {
                PhotoPixelsView(painting: p, image: ArtImages.photo(photo.id))
                    .frame(width: 260, height: 260)
                    .padding(8)
                    .background(Theme.goldFrameGradient)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .scaleEffect(shown || reduceMotion ? 1 : 0.7)
                    .overlay(SparkBurst(trigger: burst, count: 40, color: Theme.goldLight, speed: 240, confetti: true))
                if photo.fromChallenge, let theirs = photo.senderMoves {
                    let mine = photo.moves.reduce(0, +), other = theirs.reduce(0, +)
                    Text(mine <= other ? LF("photo.beat_sender", photo.senderName ?? "") : LF("photo.lost_sender", photo.senderName ?? ""))
                        .font(Theme.font(16, .heavy))
                        .foregroundColor(Theme.textOnDark)
                        .multilineTextAlignment(.center)
                }
            }
            PhotoShareButton(photoId: photoId)
                .padding(.horizontal, 30)
            Button(L("common.close"), action: onClose)
                .font(Theme.font(16, .bold))
                .foregroundColor(Theme.textOnDarkSoft)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .museumBackground()
        .onAppear {
            SoundEngine.shared.play(.fanfare)
            Haptics.shared.play(.win)
            withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { shown = true }
            burst += 1
        }
    }
}

// MARK: - Incoming challenge

struct PhotoChallengeView: View {
    let link: String
    let onClose: () -> Void
    @State private var challenge: PhotoChallenge?
    @State private var savedId: String?
    @State private var checked = false

    var body: some View {
        Popup(title: L("photo.challenge_title"), onClose: onClose) {
            VStack(spacing: 14) {
                if let ch = challenge {
                    Text(LF("photo.challenge_from", ch.senderName))
                        .font(Theme.font(18, .heavy))
                        .foregroundColor(Theme.ink)
                        .multilineTextAlignment(.center)
                    PhotoPixelsView(painting: ch.painting, revealed: [])
                        .frame(width: 180, height: 180)
                        .padding(5)
                        .background(Theme.goldFrameGradient)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    Text(LF("photo.challenge_info", PhotoBridge.difficultyName(ch.difficulty), ch.senderMoves.reduce(0, +)))
                        .font(Theme.font(14, .semibold))
                        .foregroundColor(Theme.inkSoft)
                        .multilineTextAlignment(.center)
                    PrimaryButton(L("photo.challenge_accept"), systemImage: "flag.checkered", kind: .green, fullWidth: true) {
                        accept(ch)
                    }
                } else if checked {
                    Text(PhotoStudio.shared.acceptChallenges ? L("photo.challenge_bad") : L("photo.challenge_off"))
                        .font(Theme.bodyFont)
                        .foregroundColor(Theme.ink)
                        .multilineTextAlignment(.center)
                    PrimaryButton(L("common.ok"), kind: .primary, fullWidth: true, action: onClose)
                }
            }
        }
        .onAppear {
            guard !checked else { return }
            checked = true
            // openChallenge saves the photo (fromChallenge, sender) and logs challenge_opened.
            guard let url = URL(string: link), let ch = PhotoStudio.shared.openChallenge(url: url) else { return }
            challenge = ch
            savedId = PhotoStudio.shared.photos.last { $0.fromChallenge && $0.pixels == ch.pixels }?.id
        }
    }

    private func accept(_ ch: PhotoChallenge) {
        guard let id = savedId else {
            AppRouter.shared.showToast(L("photo.create_failed"))
            return
        }
        SoundEngine.shared.play(.stamp)
        AppRouter.shared.replace(.photoChallenge(link), with: .photoDetail(id))
    }
}
