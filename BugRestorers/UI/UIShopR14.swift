//
//  UIShopR14.swift
//  UI
//
//  Round 14 (meeting item 11): small shared pieces of the shop / VIP / fame / profile screens.
//  Everything here is built from ready PNGs (ui_btn_gray, it_frame_gold, bug sprites); nothing is drawn in code.
//

import SwiftUI

extension View {
    /// An unavailable control keeps its shape and colour family, only toned down: the old "0.5 opacity" and
    /// grayscale looks read as a broken grey button (round 14 art review). Still clearly not the live one.
    func mutedWhen(_ off: Bool) -> some View {
        self.saturation(off ? 0.35 : 1)
            .opacity(off ? 0.8 : 1)
    }
}

extension View {
    /// Round 14 replacement of `labelLines(minScale: 0.5)`: up to `lines` lines when the text can wrap (spaces,
    /// hyphens, soft hyphens, CJK / Thai), otherwise one line that shrinks no further than `minScale`
    /// (0.75 by default; pass 1 for 12 pt text, which must not shrink at all).
    func readableLines(_ text: String, _ lines: Int = 2, minScale: CGFloat = 0.75) -> some View {
        self.lineLimit(ReadableLines.breakable(text) ? lines : 1)
            .minimumScaleFactor(max(0.75, minScale))
            .allowsTightening(true)
    }
}

enum ReadableLines {
    /// `LabelLines.breakable` plus the soft hyphen (U+00AD) the catalog puts into long one-word names.
    static func breakable(_ text: String) -> Bool {
        LabelLines.breakable(text) || text.unicodeScalars.contains { $0.value == 0x00AD }
    }
}

/// Cream pill face: the kit's neutral pill tinted warm. The raw `ui_btn_gray` on a cream card looked like a
/// disabled control, so secondary actions on these screens ("Settings", "Manage", "Game Center") use this.
struct CreamPillArt: View {
    static let tint = Color(red: 1, green: 0.94, blue: 0.80)
    var body: some View {
        if UIKitArt.has("ui_btn_gray") {
            PillArt(name: "ui_btn_gray")
                .brightness(0.12)
                .contrast(1.3)
                .colorMultiply(Self.tint)
        } else {
            Capsule().fill(Theme.cream)
                .overlay(Capsule().strokeBorder(Theme.goldDark.opacity(0.6), lineWidth: 1.5))
        }
    }
}

/// Secondary (not disabled) pill button: same metrics as `BulgeButtonStyle`, cream face, ink text.
struct CreamPillButtonStyle: ButtonStyle {
    var fullWidth: Bool = false
    var fontSize: CGFloat = 18

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .font(Theme.display(fontSize))
            .foregroundColor(Theme.ink)
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.75)
            .allowsTightening(true)
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 50)
            .padding(.horizontal, 6)
            .padding(.bottom, 4)          // the art has a 3D lip at the bottom
            .background(CreamPillArt())
            .scaleEffect(pressed ? 0.95 : 1)
            .brightness(pressed ? -0.06 : 0)
            .animation(.easeOut(duration: 0.08), value: pressed)
    }
}

/// Secondary action with the click + light haptic of `PrimaryButton`.
struct CreamButton: View {
    let title: String
    var art: String? = nil
    var fullWidth: Bool = false
    var fontSize: CGFloat = 18
    let action: () -> Void

    init(_ title: String, art: String? = nil, fullWidth: Bool = false, fontSize: CGFloat = 18,
         action: @escaping () -> Void) {
        self.title = title
        self.art = art
        self.fullWidth = fullWidth
        self.fontSize = fontSize
        self.action = action
    }

    var body: some View {
        Button {
            ExitWatch.shared.crumb("tap \(title)")
            SoundEngine.shared.play(.click)
            Haptics.shared.tap()
            action()
        } label: {
            HStack(spacing: 8) {
                if let art, UIKitArt.has(art) {
                    KitImage(name: art)
                        .frame(width: fontSize * 1.4, height: fontSize * 1.4)
                        .accessibilityHidden(true)
                }
                Text(title)
            }
        }
        .buttonStyle(CreamPillButtonStyle(fullWidth: fullWidth, fontSize: fontSize))
    }
}

/// The VIP "golden frame" perk as a small framed portrait: the painted `it_frame_gold` with the ant inside.
/// The bare frame is an empty rectangle and read as a missing picture next to the other perk icons.
struct VIPFrameIcon: View {
    var height: CGFloat

    /// Source art: 159 x 224 px; the opening inside the moulding (measured on the PNG).
    static let aspect: CGFloat = 159.0 / 224.0
    static let opening = CGRect(x: 23.0 / 159.0, y: 23.0 / 224.0, width: 113.0 / 159.0, height: 178.0 / 224.0)

    var body: some View {
        let w = height * Self.aspect
        let hole = CGRect(x: w * Self.opening.minX, y: height * Self.opening.minY,
                          width: w * Self.opening.width, height: height * Self.opening.height)
        ZStack(alignment: .topLeading) {
            if UIKitArt.has("it_frame_gold") {
                // Canvas of the portrait (a flat tone behind the sprite, 1 pt under the moulding).
                Rectangle().fill(Color(hex: "#2E5B80"))
                    .frame(width: hole.width + 2, height: hole.height + 2)
                    .offset(x: hole.minX - 1, y: hole.minY - 1)
                if let bug = BugSprites.image("ant", pose: "master") {
                    bug.resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                        .frame(width: hole.width * 1.25, height: hole.width * 1.25)
                        .frame(width: hole.width, height: hole.height)
                        .clipped()
                        .offset(x: hole.minX, y: hole.minY)
                }
                KitImage(name: "it_frame_gold").frame(width: w, height: height)
            } else {
                SymbolArt("crown.fill", art: nil, size: height * 0.7, color: Theme.accentDark)
                    .frame(width: w, height: height)
            }
        }
        .frame(width: w, height: height, alignment: .topLeading)
        // The offsets are measured from the art's left edge: the stack must not mirror in Arabic.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}
