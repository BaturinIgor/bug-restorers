//
//  GoldPagerFix.swift
//  UI
//
//  Review round 9 (build 76): the pager arrows were flat blue SF-style circles ("the cheapest element left").
//  One painted gold arrow (ui_round_gold disc + a chevron drawn in a gold gradient with a dark rim) and gold
//  dots, shared by every pager that remains (events / fame / collections / shop). At the first / last page the
//  arrow is hidden (its space kept so the dots never jump) instead of showing a greyed, disabled-looking arrow.
//

import SwiftUI

/// The chevron of the gold pager arrow ("›"), drawn as a thick rounded stroke; mirror it for "‹".
struct GoldChevronShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + rect.width * 0.30, y: rect.minY + rect.height * 0.14))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.72, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.30, y: rect.maxY - rect.height * 0.14))
        return p
    }
}

/// Gold disc with a gold-gradient chevron on its cream face. `back`: points to the previous page
/// (flips in right-to-left languages, like the pages themselves).
struct GoldPagerArrowFace: View {
    let back: Bool
    var size: CGFloat = 36

    var body: some View {
        let line = size * 0.15
        let chevron = GoldChevronShape()
        ZStack {
            if UIKitArt.has("ui_round_gold") {
                KitImage(name: "ui_round_gold")
            } else {
                Circle().fill(Theme.goldGradient)
                    .overlay(Circle().inset(by: size * 0.14).fill(Theme.cream))
                    .overlay(Circle().strokeBorder(Color(hex: "#5A2A12").opacity(0.8), lineWidth: 1.5))
            }
            ZStack {
                // dark rim under the gold stroke so the chevron reads on the cream face
                chevron.stroke(Color(hex: "#5A2A12"), style: StrokeStyle(lineWidth: line + 3, lineCap: .round, lineJoin: .round))
                chevron.stroke(LinearGradient(colors: [Color(hex: "#FFF1B8"), Theme.goldLight, Theme.gold, Color(hex: "#B8651A")],
                                              startPoint: .top, endPoint: .bottom),
                               style: StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round))
            }
            .frame(width: size * 0.40, height: size * 0.44)
            .offset(x: size * 0.02)
            .scaleEffect(x: back ? -1 : 1, y: 1)
            .shadow(color: .black.opacity(0.3), radius: 0.5, y: 1)
        }
        .frame(width: size, height: size)
        .flipsForRightToLeftLayoutDirection(true)
        .shadow(color: .black.opacity(0.35), radius: 2, y: 1.5)
    }
}

/// Pager arrow button: the painted gold face, a 44 pt hit area, hidden (space kept) when there is no page
/// that way.
struct GoldPagerArrow: View {
    let back: Bool
    let enabled: Bool
    var size: CGFloat = 36
    let action: () -> Void

    var body: some View {
        Button {
            guard enabled else { return }
            action()
        } label: {
            GoldPagerArrowFace(back: back, size: size)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0)
        .disabled(!enabled)
        .accessibilityHidden(!enabled)
    }
}

/// Gold page dots: the current page a long gold-gradient capsule, the others small dark dots with a gold rim.
struct GoldPagerDots: View {
    let count: Int
    let page: Int
    var onTap: ((Int) -> Void)? = nil

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { i in
                let on = i == page
                Capsule()
                    .fill(on ? AnyShapeStyle(LinearGradient(colors: [Color(hex: "#FFF1B8"), Theme.goldLight, Theme.gold],
                                                           startPoint: .top, endPoint: .bottom))
                             : AnyShapeStyle(Color.black.opacity(0.45)))
                    .overlay(Capsule().strokeBorder(on ? Color(hex: "#7A4A16") : Theme.goldLight.opacity(0.75), lineWidth: 1))
                    .frame(width: on ? 22 : 9, height: 9)
                    .shadow(color: on ? Theme.gold.opacity(0.6) : .clear, radius: 3)
                    .contentShape(Rectangle().inset(by: -6))
                    .onTapGesture { onTap?(i) }
            }
        }
    }
}

/// "‹ ••• ›" with the gold arrows and dots; nothing for a single page.
struct GoldPagerBar: View {
    @Binding var page: Int
    let count: Int
    var arrowSize: CGFloat = 36

    var body: some View {
        if count > 1 {
            HStack(spacing: 8) {
                GoldPagerArrow(back: true, enabled: page > 0, size: arrowSize) { go(page - 1) }
                GoldPagerDots(count: count, page: page) { go($0) }
                GoldPagerArrow(back: false, enabled: page < count - 1, size: arrowSize) { go(page + 1) }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: page)
        }
    }

    private func go(_ target: Int) {
        let t = min(max(0, target), count - 1)
        guard t != page else { return }
        SoundEngine.shared.play(.click)
        Haptics.shared.selection()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { page = t }
    }
}
