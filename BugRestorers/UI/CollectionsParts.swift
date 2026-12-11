//
//  CollectionsParts.swift
//  UI
//
//  Shared pieces of the Collections screens (album, set page, card detail, gallery): painted card frames by
//  rarity, a progress ring, the big set chest, page dots with arrows and a fit-or-scroll wrapper.
//

import SwiftUI

/// Painted card frame (it_frame_*) per rarity: wood, bronze, silver, gold, rainbow.
enum CardFrameArt {
    static func name(rarity: Int) -> String {
        switch rarity {
        case ..<2: return "it_frame_wood"
        case 2: return "it_frame_bronze"
        case 3: return "it_frame_silver"
        case 4: return "it_frame_gold"
        default: return "it_frame_rainbow"
        }
    }

    /// Border thickness of the frame drawn at `width` (the art's border is 23 px of 159, drawn at 200 px = width).
    static func border(width: CGFloat) -> CGFloat { width * 0.115 }
}

/// A painted frame (9-slice so the ornamented corners never stretch), sized by the view it backs.
struct PaintedFrame: View {
    let name: String
    /// Width the 200 px art maps to (decides the border thickness).
    let width: CGFloat

    var body: some View {
        let scale = max(0.5, 200 / max(1, width))
        SlicedArt(name: name, caps: EdgeInsets(top: 44, leading: 44, bottom: 44, trailing: 44), scale: scale)
            .allowsHitTesting(false)
    }
}

/// Round progress ring with the count in the middle.
struct CollectionRing: View {
    let value: Double
    var color: Color = Theme.green
    var size: CGFloat = 54
    var label: String

    var body: some View {
        let v = CGFloat(min(1, max(0, value)))
        let line = max(4, size * 0.12)
        ZStack {
            Circle().fill(Color.black.opacity(0.55))
            Circle()
                .stroke(Color.white.opacity(0.18), lineWidth: line)
                .padding(line / 2)
            Circle()
                .trim(from: 0, to: v)
                .stroke(v >= 1 ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(color),
                        style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(line / 2)
            Text(label)
                .font(Theme.display(size * 0.28))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.7), radius: 0, x: 0, y: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, line * 1.3)
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(Theme.goldLight, lineWidth: max(1.5, size * 0.035)))
        .shadow(color: .black.opacity(0.35), radius: 3, x: 0, y: 2)
    }
}

/// The set reward chest: gold chest (open once the set is done) on a soft sunburst; SF box fallback.
struct SetChestArt: View {
    let open: Bool
    var size: CGFloat = 90
    var rays = true

    var body: some View {
        let name = open ? "ui_chest_gold_open" : "ui_chest_gold"
        ZStack {
            if rays, UIKitArt.has("ui_sunburst") {
                KitImage(name: "ui_sunburst")
                    .frame(width: size * 1.45, height: size * 1.45)
                    .opacity(open ? 0.85 : 0.55)
            }
            if UIKitArt.has(name) {
                KitImage(name: name)
                    .frame(width: size, height: size)
                    .shadow(color: .black.opacity(0.4), radius: 4, x: 0, y: 3)
            } else {
                Image(systemName: open ? "shippingbox.circle.fill" : "shippingbox.fill")
                    .font(.system(size: size * 0.6, weight: .bold))
                    .foregroundColor(Theme.gold)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Page dots with round arrows either side (paged album / gallery walls).
struct CollectionPageControl: View {
    @Binding var page: Int
    let count: Int

    var body: some View {
        if count > 1 {
            HStack(spacing: 12) {
                arrow(back: true)
                HStack(spacing: 6) {
                    ForEach(0..<count, id: \.self) { i in
                        Capsule()
                            .fill(i == page ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.white.opacity(0.4)))
                            .frame(width: i == page ? 20 : 8, height: 8)
                            .overlay(Capsule().strokeBorder(Color.black.opacity(0.25), lineWidth: 1))
                    }
                }
                arrow(back: false)
            }
            .animation(.easeInOut(duration: 0.2), value: page)
        }
    }

    private func arrow(back: Bool) -> some View {
        let enabled = back ? page > 0 : page < count - 1
        return Button {
            Haptics.shared.selection()
            withAnimation(.easeInOut(duration: 0.25)) { page = max(0, min(count - 1, page + (back ? -1 : 1))) }
        } label: {
            ZStack {
                if UIKitArt.has("ui_round_back") {
                    KitImage(name: "ui_round_back")
                        .scaleEffect(x: back ? 1 : -1, y: 1)
                } else {
                    Circle().fill(Theme.goldGradient)
                    Image(systemName: back ? "chevron.left" : "chevron.right")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundColor(Theme.ink)
                }
            }
            .frame(width: 34, height: 34)
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.35)
        .disabled(!enabled)
    }
}

/// Lays the content out to fit the screen; only when it truly cannot (huge Dynamic Type, iPad split view)
/// does it fall back to a vertical scroll.
struct CollectionsFit<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            content()
            ScrollView(showsIndicators: false) { content() }
        }
    }
}

extension Array {
    /// Splits into pages of `size` items.
    func collectionPages(of size: Int) -> [[Element]] {
        let n = Swift.max(1, size)
        return stride(from: 0, to: count, by: n).map { Array(self[$0..<Swift.min($0 + n, count)]) }
    }
}
