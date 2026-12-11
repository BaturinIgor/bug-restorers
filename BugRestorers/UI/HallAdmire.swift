//
//  HallAdmire.swift
//  UI
//
//  "Admire the hall" mode on the home museum screen: a small round button next to the hall name hides all the
//  chrome (top bar, medallion rails, task panel, Play, tab bar, banners) over 0.35 s; the painted hall, its decor
//  and the walking visitors stay and keep animating. In the mode: one "Take a photo" button (renders the hall with
//  ImageRenderer and opens the share sheet via ShareRenderer.present) and a "Tap to go back" hint that fades after
//  2 s. A tap anywhere else brings the chrome back.
//

import SwiftUI
import UIKit

/// Shared flag: HomeView hides the top bar and the tab bar, MuseumView hides its controls.
@MainActor
final class HallAdmire: ObservableObject {
    static let shared = HallAdmire()
    @Published private(set) var active = false

    static let fade: Double = 0.35

    func enter(hall: String) {
        guard !active else { return }
        Analytics.log(name: "hall_admire", params: ["hall": hall])
        withAnimation(.easeInOut(duration: Self.fade)) { active = true }
    }

    func exit() {
        guard active else { return }
        withAnimation(.easeInOut(duration: Self.fade)) { active = false }
    }

    /// Leaves the mode at once (screen gone, tab switched).
    func reset() {
        if active { active = false }
    }
}

/// Small round painted button next to the hall name. Eye art when present (missing in the kit for now),
/// else the painted magnifier.
struct HallAdmireButton: View {
    let hall: String
    var size: CGFloat = 36

    static var iconArt: String? {
        ["ic_eye", "it_boost_magnifier", "medal_magnifier"].first { UIKitArt.has($0) }
    }

    var body: some View {
        Button {
            SoundEngine.shared.play(.click)
            Haptics.shared.tap()
            HallAdmire.shared.enter(hall: hall)
        } label: {
            ZStack {
                if UIKitArt.has("ui_round_gold") {
                    KitImage(name: "ui_round_gold")
                } else {
                    Circle().fill(Color.black.opacity(0.35))
                }
                if let art = Self.iconArt {
                    KitImage(name: art)
                        .padding(size * 0.18)
                        .shadow(color: .black.opacity(0.35), radius: 1, x: 0, y: 1)
                } else {
                    PaintedGlyph(systemName: "eye.fill")
                        .font(.system(size: size * 0.42, weight: .heavy))
                        .foregroundColor(Theme.goldLight)
                }
            }
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.5), radius: 2)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L("museum.admire")))
    }
}

/// Over the hall in admire mode: a full-size tap catcher (back to the chrome), the photo button at the bottom and
/// the hint that fades after 2 s.
struct HallAdmireOverlay: View {
    let onPhoto: () -> Void
    @State private var hintVisible = true

    /// Painted camera art when present (missing in the kit for now), else the painted photo frame.
    static var photoArt: String? {
        ["ic_camera", "medal_frame"].first { UIKitArt.has($0) }
    }

    var body: some View {
        ZStack {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    SoundEngine.shared.play(.click)
                    HallAdmire.shared.exit()
                }
            VStack(spacing: 12) {
                Spacer(minLength: 0)
                Text(L("museum.admire_hint"))
                    .font(Theme.font(15, .heavy))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .shadow(color: .black.opacity(0.7), radius: 2)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.black.opacity(0.35)))
                    .opacity(hintVisible ? 1 : 0)
                    .allowsHitTesting(false)
                PrimaryButton(L("museum.admire_photo"), systemImage: Self.photoArt == nil ? "camera.fill" : nil,
                              art: Self.photoArt, kind: .primary, fontSize: 20) {
                    onPhoto()
                }
                .frame(maxWidth: 300)
                .padding(.horizontal, 32)
                .padding(.bottom, 28)
            }
        }
        .onAppear {
            hintVisible = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                withAnimation(.easeOut(duration: 0.5)) { hintVisible = false }
            }
        }
    }
}

/// Renders the current hall (built by MuseumView: backdrop + decor + paintings, no chrome) and opens the share sheet.
@MainActor
enum HallPhoto {
    static func image<V: View>(_ hall: V, size: CGSize) -> UIImage? {
        guard size.width > 1, size.height > 1 else { return nil }
        let renderer = ImageRenderer(content: hall.frame(width: size.width, height: size.height).clipped())
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }

    static func share<V: View>(hallId: String, _ hall: V, size: CGSize) {
        Analytics.log(name: "hall_photo", params: ["hall": hallId])
        Analytics.log(.shareTap(content: "hall", itemId: hallId))
        var items: [Any] = [L("museum.admire_share_text")]
        if let img = image(hall, size: size) { items.insert(img, at: 0) }
        ShareRenderer.present(items: items, content: "hall")
    }
}
