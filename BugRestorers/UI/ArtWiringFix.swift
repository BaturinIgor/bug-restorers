//
//  ArtWiringFix.swift
//  UI
//
//  Painted art 344-356 wired into existing screens (each with the old code-drawn look as the fallback):
//    • `RestoredRibbon`: ribbon_restored with the «Отреставрировано» / "Restored" title on its front band
//      (painting complete, painting detail); RestoredStamp when the art is missing.
//    • `UnknownSeal`: the red wax "?" seal (seal_unknown) on cards not found yet; a drawn "?" disc otherwise.
//

import SwiftUI

/// Red ribbon with a title on its front band. `width` is the ribbon's full width (tails included).
struct RestoredRibbon: View {
    let text: String
    var width: CGFloat = 240

    /// ribbon_restored is 616 x 145; the front band spans ~11-89% of the width and ~7-72% of the height.
    private static let aspect: CGFloat = 145.0 / 616.0

    var body: some View {
        if UIKitArt.has("ribbon_restored") {
            let h = width * Self.aspect
            KitImage(name: "ribbon_restored")
                .frame(width: width, height: h)
                .overlay {
                    Text(text)
                        .font(Theme.heading(max(12, h * 0.36)))
                        .foregroundColor(.white)
                        .shadow(color: Color(hex: "#4A0E12").opacity(0.9), radius: 0, x: 0, y: 1.5)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(width: width * 0.66, height: h * 0.5)
                        .offset(y: -h * 0.1)
                }
                .shadow(color: .black.opacity(0.4), radius: 3, x: 0, y: 2)
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(text))
        } else {
            RestoredStamp(text: text)
        }
    }
}

/// "Not found yet" mark: painted wax seal with a "?", or the drawn dark disc with a "?".
struct UnknownSeal: View {
    let size: CGFloat

    var body: some View {
        if UIKitArt.has("seal_unknown") {
            KitImage(name: "seal_unknown")
                .frame(width: size * 1.25, height: size * 1.25)
                .shadow(color: .black.opacity(0.45), radius: 1.5, x: 0, y: 1)
                .accessibilityHidden(true)
        } else {
            Text(verbatim: "?")
                .font(Theme.display(size * 0.64))
                .foregroundColor(Theme.cream)
                .frame(width: size, height: size)
                .background(Circle().fill(Color.black.opacity(0.55)))
                .accessibilityHidden(true)
        }
    }
}
