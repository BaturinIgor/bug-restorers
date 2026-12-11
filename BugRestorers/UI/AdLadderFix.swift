//
//  AdLadderFix.swift
//  UI
//
//  The "Watch and earn" popup frame (owner on build 76: "it goes past the frame"). The shared Popup keeps
//  content only 3 pt inside the painted rim of ui_panel_popup and lets the title ribbon run under the close
//  button; this frame follows docs/15:
//  - rim measured from the PNG: 72 px of 512; drawn at 3.0 px/pt -> 24 pt, so content sits 36 pt in
//    (rim + 12), 44 pt at the top where the ribbon hangs over the edge;
//  - panel = screen width - 2 x 16 (at most 440 pt), centred;
//  - the ribbon is at most panel width - 2 x 44, so it never runs under the close button, and the close
//    button stays at least 10 pt from the screen edge.
//  Same dim, ribbon, close button and transition as Popup; falls back to the kit panel when the art is missing.
//

import SwiftUI

struct LadderPopup<Content: View>: View {
    let title: String
    var onClose: (() -> Void)? = nil
    let content: Content

    /// ui_panel_popup: 96 px corner caps, 72 px rim (measured), 3.0 px per pt.
    private static var artScale: CGFloat { 3.0 }
    private static var rim: CGFloat { 72 / artScale }
    static var sideInset: CGFloat { rim + 12 }
    static var topInset: CGFloat { rim + 20 }
    static var screenMargin: CGFloat { 16 }
    static var maxPanelWidth: CGFloat { 440 }

    init(title: String, onClose: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.onClose = onClose
        self.content = content()
    }

    var body: some View {
        GeometryReader { geo in
            // Clamped to the screen (PopupMetrics): in round 10 the capture laid this popup out over a home screen
            // wider than the window and the frame ran to both screen edges although it computed width - 2 x 16.
            let panelWidth = PopupMetrics.panelWidth(geo.size.width, max: Self.maxPanelWidth)
            ZStack {
                Theme.dim.ignoresSafeArea()
                    .onTapGesture { onClose?() }
                panel(width: panelWidth)
                    .frame(width: panelWidth)
                    // Room above for the ribbon's overhang so it never leaves the screen.
                    .padding(.top, 26)
                    // iPhone SE: the ladder (5 tiers + button + note) was taller than the screen and the frame's
                    // bottom ran off it (review round 12); the whole popup now shrinks to fit.
                    .shrinkToFit(height: geo.size.height, margin: 16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .transition(.scale(scale: 0.85).combined(with: .opacity))
    }

    @ViewBuilder private func panel(width: CGFloat) -> some View {
        let framed = content
            .padding(.horizontal, Self.sideInset)
            .padding(.top, Self.topInset)
            .padding(.bottom, Self.sideInset)
            .frame(maxWidth: .infinity)
        Group {
            if UIKitArt.has(KitPanel.popup.name) {
                framed
                    .background(SlicedArt(name: KitPanel.popup.name, caps: KitPanel.popup.caps, scale: Self.artScale))
                    .shadow(color: Color.black.opacity(0.35), radius: 6, x: 0, y: 4)
            } else {
                framed.creamPanel(padding: 0)
            }
        }
        .overlay(alignment: .top) {
            KitRibbon(title: title, fontSize: 20)
                .frame(maxWidth: max(220, width - 40))
                .offset(y: -24)
        }
        .overlay(alignment: .topTrailing) {
            if let onClose {
                IconButton("xmark", size: 36, kind: .red, action: onClose)
                    // 6 pt past the panel corner: 10 pt from the screen edge with the 16 pt margin.
                    .offset(x: 6, y: -12)
            }
        }
    }
}
