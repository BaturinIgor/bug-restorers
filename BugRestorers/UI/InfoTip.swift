//
//  InfoTip.swift
//  BugRestorers
//
//  Tap-to-explain tooltip (owner: «пояснение при тапе»). Any icon or number that is not self-explanatory
//  gets `.infoTip(text, title:)`: a tap (or a long press on elements that already have a tap action) shows a
//  cream bubble with a gold frame and a small arrow pointing at the element. The bubble wraps to as many
//  lines as it needs (never "…"), is at most min(screen - 32, 300) pt wide, is clamped to the screen edges
//  and opens below the element, or above it when there is more room there. It hides after ~3.5 s (longer
//  texts stay a bit longer) or on the next tap anywhere.
//
//  One `InfoTipHost` is installed at the app root (RootView); screens shown in a fullScreenCover add their
//  own `.overlay(InfoTipHost())` so the bubble is drawn above them.
//

import SwiftUI

// MARK: - Model

struct InfoTipItem: Equatable {
    let uid = UUID()
    let id: String
    let title: String?
    let text: String
    /// The element's frame in global coordinates.
    let anchor: CGRect
}

/// The single tip on screen (one at a time).
@MainActor
final class InfoTipCenter: ObservableObject {
    static let shared = InfoTipCenter()

    @Published private(set) var current: InfoTipItem?
    private var hideTask: Task<Void, Never>?

    func show(id: String, title: String?, text: String, anchor: CGRect) {
        let item = InfoTipItem(id: id, title: title, text: text, anchor: anchor)
        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { current = item }
        Haptics.shared.light()
        Analytics.log(name: "tip_shown", params: ["id": id])
        hideTask?.cancel()
        // ~3.5 s; long explanations get time to be read (at most 7 s).
        let chars = text.count + (title?.count ?? 0)
        let seconds = min(7.0, max(3.5, Double(chars) / 22.0))
        let uid = item.uid
        hideTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.hide(uid: uid)
        }
    }

    /// Hides the tip (only the one with `uid` when given, so an old timer never closes a newer tip).
    func hide(uid: UUID? = nil) {
        guard let c = current else { return }
        if let uid, c.uid != uid { return }
        hideTask?.cancel()
        withAnimation(.easeOut(duration: 0.18)) { current = nil }
    }
}

// MARK: - Modifier

/// Frame holder that does not re-render the view when the frame changes.
private final class InfoTipFrameBox {
    var rect: CGRect = .zero
}

struct InfoTipModifier: ViewModifier {
    let id: String
    let title: String?
    let text: String
    let longPress: Bool
    @State private var box = InfoTipFrameBox()

    @ViewBuilder
    func body(content: Content) -> some View {
        let tracked = content
            .background(
                GeometryReader { g in
                    Color.clear
                        .onAppear { box.rect = g.frame(in: .global) }
                        .onChange(of: g.frame(in: .global)) { r in box.rect = r }
                }
            )
        if longPress {
            // Elements with their own tap (top bar counters): the tap keeps working, a hold explains.
            tracked.onLongPressGesture(minimumDuration: 0.4) {
                InfoTipCenter.shared.show(id: id, title: title, text: text, anchor: box.rect)
            }
        } else {
            tracked
                .contentShape(Rectangle())
                .onTapGesture {
                    InfoTipCenter.shared.show(id: id, title: title, text: text, anchor: box.rect)
                }
        }
    }
}

extension View {
    /// Tap-to-explain bubble. `id` is the analytics id (`tip_shown`); `longPress` for elements that already
    /// react to a tap (the tap stays theirs, a hold shows the tip).
    func infoTip(_ text: String, title: String? = nil, id: String, longPress: Bool = false) -> some View {
        modifier(InfoTipModifier(id: id, title: title, text: text, longPress: longPress))
    }
}

// MARK: - Host

/// Draws the current tip over everything below it. Empty (no hit testing) while there is no tip.
struct InfoTipHost: View {
    @ObservedObject private var center = InfoTipCenter.shared
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        ZStack {
            if let tip = center.current {
                // The next tap anywhere closes the tip (and does nothing else).
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { center.hide() }
                GeometryReader { g in
                    bubbleLayer(tip, in: g)
                }
                .allowsHitTesting(false)
                .id(tip.uid)
                .transition(.opacity)
            }
        }
    }

    private func bubbleLayer(_ tip: InfoTipItem, in g: GeometryProxy) -> some View {
        let origin = g.frame(in: .global).origin
        let size = g.size
        var a = tip.anchor.offsetBy(dx: -origin.x, dy: -origin.y)
        if tip.anchor == .zero {
            a = CGRect(x: size.width / 2, y: size.height / 2, width: 0, height: 0)
        }
        let margin: CGFloat = 16
        let maxWidth = max(160, min(size.width - margin * 2, 300))
        let width = InfoTipBubble.width(for: tip, limit: maxWidth)
        // Open where there is more room (below by default).
        let below = (size.height - a.maxY) >= a.minY
        let left = min(max(a.midX - width / 2, margin), max(margin, size.width - margin - width))
        let arrowX = min(max(a.midX - left, 18), width - 18)
        let y = below ? a.maxY + 2 : -(size.height - a.minY + 2)
        return ZStack(alignment: below ? .topLeading : .bottomLeading) {
            Color.clear
            InfoTipBubble(tip: tip, width: width, arrowX: arrowX, arrowUp: below, direction: direction)
                .offset(x: left, y: y)
                .transition(.scale(scale: 0.85, anchor: below ? .top : .bottom).combined(with: .opacity))
        }
        .frame(width: size.width, height: size.height, alignment: below ? .topLeading : .bottomLeading)
        // Positions are absolute: lay out left-to-right; the text inside follows the app's direction.
        .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: - Bubble

struct InfoTipBubble: View {
    let tip: InfoTipItem
    let width: CGFloat
    let arrowX: CGFloat
    let arrowUp: Bool
    let direction: LayoutDirection

    private static let arrowSize = CGSize(width: 18, height: 9)

    /// Rough width for the text (~7.3 pt per character at 14 pt), between 150 pt and `limit`; a text that
    /// needs more simply wraps to more lines (the bubble grows down, never truncates).
    static func width(for tip: InfoTipItem, limit: CGFloat) -> CGFloat {
        let longest = max(Double(tip.text.count), Double(tip.title?.count ?? 0) * 1.25)
        let estimate = CGFloat(longest) * 7.3 + 30
        return min(max(estimate, 150), limit)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let title = tip.title, !title.isEmpty {
                Text(title)
                    .font(Theme.font(15, .heavy))
                    .foregroundColor(Theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(tip.text)
                .font(Theme.font(14, .semibold))
                .foregroundColor(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.leading)
        .environment(\.layoutDirection, direction)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(width: width)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.creamGradient))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 2))
        .overlay(alignment: arrowUp ? .topLeading : .bottomLeading) {
            arrow
                .rotationEffect(.degrees(arrowUp ? 0 : 180))
                .offset(x: arrowX - Self.arrowSize.width / 2,
                        y: arrowUp ? -(Self.arrowSize.height - 1) : (Self.arrowSize.height - 1))
        }
        .shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 4)
        .padding(arrowUp ? .top : .bottom, Self.arrowSize.height)
        .accessibilityElement(children: .combine)
    }

    /// Gold triangle with a cream inside that covers the frame line under it (pointing up).
    private var arrow: some View {
        ZStack(alignment: .bottom) {
            InfoTipArrow().fill(Theme.gold)
                .frame(width: Self.arrowSize.width, height: Self.arrowSize.height)
            InfoTipArrow().fill(Color(hex: "#FBF4E8"))
                .frame(width: Self.arrowSize.width - 6, height: Self.arrowSize.height - 3)
                .offset(y: 2)
        }
        .frame(width: Self.arrowSize.width, height: Self.arrowSize.height)
    }
}

/// Upward triangle.
private struct InfoTipArrow: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
