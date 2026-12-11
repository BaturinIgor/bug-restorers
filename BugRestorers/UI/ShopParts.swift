//
//  ShopParts.swift
//  UI
//
//  Building blocks of the premium shop, VIP paywall and pass screens: a horizontal pager whose pages fit
//  the screen (a page falls back to a scroll only when it truly cannot fit, e.g. iPhone SE + XXL text),
//  glossy tinted tiles with sunburst art and corner ribbons, and a horizontal reward track
//  (step nodes on a rail, free / premium cells above and below, "you are here" marker).
//

import SwiftUI

// MARK: - Fit or scroll

/// Shows the content as is when it fits the height; only when it cannot, inside a vertical scroll.
struct FitOrScroll<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView(.vertical, showsIndicators: false) { content }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

// MARK: - Pager

/// Horizontal pager of screen-sized pages with round arrows and gold page dots (no endless vertical list).
/// `fixedPage`: pages that size themselves to the page height (e.g. the hero offer picks its own compact
/// layout with ViewThatFits) and must never fall back to a scroll that would hide their buy button.
struct ShopPager<Page: Hashable, Content: View>: View {
    let pages: [Page]
    let fixedPage: (Page) -> Bool
    let content: (Page) -> Content
    @State private var index = 0

    init(pages: [Page], fixedPage: @escaping (Page) -> Bool = { _ in false },
         @ViewBuilder content: @escaping (Page) -> Content) {
        self.pages = pages
        self.fixedPage = fixedPage
        self.content = content
    }

    var body: some View {
        VStack(spacing: 4) {
            TabView(selection: $index) {
                ForEach(Array(pages.enumerated()), id: \.element) { i, page in
                    Group {
                        if fixedPage(page) {
                            content(page)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        } else {
                            FitOrScroll { content(page) }
                        }
                    }
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            if pages.count > 1 {
                PagerDots(count: pages.count, index: $index)
            }
        }
        .onChange(of: pages.count) { n in
            if index >= n { index = max(0, n - 1) }
        }
    }
}

/// "‹ • • • ›": painted round arrows around gold dots; tapping a dot jumps to its page.
struct PagerDots: View {
    let count: Int
    @Binding var index: Int

    var body: some View {
        HStack(spacing: 10) {
            arrow(back: true)
            HStack(spacing: 6) {
                ForEach(0..<count, id: \.self) { i in
                    Capsule()
                        .fill(i == index ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.white.opacity(0.35)))
                        .frame(width: i == index ? 22 : 9, height: 9)
                        .overlay(Capsule().strokeBorder(Color.black.opacity(0.25), lineWidth: 1))
                        .onTapGesture { go(i) }
                }
            }
            arrow(back: false)
        }
        .frame(height: 30)
        .animation(.easeOut(duration: 0.2), value: index)
    }

    private func go(_ i: Int) {
        let t = min(max(0, i), count - 1)
        guard t != index else { return }
        Haptics.shared.selection()
        withAnimation(.easeOut(duration: 0.25)) { index = t }
    }

    private func arrow(back: Bool) -> some View {
        let enabled = back ? index > 0 : index < count - 1
        return Button { go(index + (back ? -1 : 1)) } label: {
            Group {
                if UIKitArt.has("ui_round_back") {
                    KitImage(name: "ui_round_back")
                        .scaleEffect(x: back ? 1 : -1, y: 1)
                } else {
                    Image(systemName: back ? "chevron.backward.circle.fill" : "chevron.forward.circle.fill")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(Theme.goldLight)
                }
            }
            .frame(width: 30, height: 30)
            .flipsForRightToLeftLayoutDirection(true)
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.3)
        .disabled(!enabled)
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
    }
}

// MARK: - Glossy tiles

enum ShopTint {
    case blue, gold, purple, green, cream

    var colors: [Color] {
        switch self {
        case .blue: return [Color(hex: "#8FD3FF"), Color(hex: "#3E8DE0"), Color(hex: "#21539E")]
        case .gold: return [Color(hex: "#FFE8A3"), Color(hex: "#F2B441"), Color(hex: "#B8651A")]
        case .purple: return [Color(hex: "#D9B5FF"), Color(hex: "#9A6CC2"), Color(hex: "#5A3685")]
        case .green: return [Color(hex: "#C8F09A"), Color(hex: "#7DB356"), Color(hex: "#3E7228")]
        case .cream: return [Color(hex: "#FBF4E8"), Theme.cream, Theme.creamDark]
        }
    }

    /// Text on the tile face.
    var text: Color { self == .cream || self == .gold ? Theme.ink : .white }
}

extension View {
    /// Juicy glossy card: tinted gradient, white gloss on the top half, gold rim and a soft drop shadow.
    func glossyTile(_ tint: ShopTint, cornerRadius: CGFloat = 18, highlight: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return self
            .background(
                shape.fill(LinearGradient(colors: tint.colors, startPoint: .top, endPoint: .bottom))
                    .overlay(
                        shape.fill(LinearGradient(colors: [Color.white.opacity(0.45), Color.white.opacity(0)],
                                                  startPoint: .top, endPoint: .center))
                            .padding(3)
                    )
            )
            .overlay(shape.strokeBorder(Theme.goldFrameGradient, lineWidth: highlight ? 3.5 : 2.5))
            .overlay(shape.strokeBorder(Color.white.opacity(0.35), lineWidth: 1).padding(3))
            .shadow(color: highlight ? Theme.goldLight.opacity(0.7) : Color.black.opacity(0.35),
                    radius: highlight ? 8 : 4, y: highlight ? 0 : 3)
    }
}

/// Painted sunburst (or a soft radial glow) behind product art.
struct ShopGlow: View {
    var color: Color = Color(hex: "#FFF3B0")

    var body: some View {
        ZStack {
            RadialGradient(colors: [color.opacity(0.9), color.opacity(0.25), .clear],
                           center: .center, startRadius: 2, endRadius: 60)
            if UIKitArt.has("ui_sunburst") {
                KitImage(name: "ui_sunburst")
                    .opacity(0.55)
                    .blendMode(.plusLighter)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Slanted ribbon across a tile's top corner ("Популярное" / "Выгоднее всего").
struct ShopCornerRibbon: View {
    let text: String
    var color: Color = Theme.red

    var body: some View {
        Text(text)
            .font(Theme.heading(12))
            .foregroundColor(.white)
            .shadow(color: .black.opacity(0.35), radius: 0, y: 1)
            .lineLimit(1)
            .minimumScaleFactor(0.55)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .frame(maxWidth: 120)
            .background(
                Capsule()
                    .fill(LinearGradient(colors: [color.opacity(0.85), color], startPoint: .top, endPoint: .bottom))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.85), lineWidth: 1.5))
                    .shadow(color: .black.opacity(0.35), radius: 2, y: 2)
            )
    }
}

/// Round value badge ("+25%", "x2"): a starburst stamp on a corner of a tile.
struct ShopValueBadge: View {
    let text: String
    var color: Color = Theme.green
    var size: CGFloat = 40

    var body: some View {
        Text(text)
            .font(Theme.display(size * 0.34))
            .foregroundColor(.white)
            .shadow(color: .black.opacity(0.4), radius: 0, y: 1)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(4)
            .frame(width: size, height: size)
            .background(
                ZStack {
                    StarburstShape(points: 12, inner: 0.8)
                        .fill(LinearGradient(colors: [color.opacity(0.8), color], startPoint: .top, endPoint: .bottom))
                    StarburstShape(points: 12, inner: 0.8)
                        .stroke(Color.white.opacity(0.9), lineWidth: 1.5)
                }
                .shadow(color: .black.opacity(0.35), radius: 2, y: 2)
            )
            .rotationEffect(.degrees(-10))
    }
}

/// Simple n-point star (value badge stamp).
struct StarburstShape: Shape {
    var points: Int
    var inner: CGFloat

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        var p = Path()
        let n = max(3, points) * 2
        for i in 0..<n {
            let a = Double(i) / Double(n) * 2 * .pi - .pi / 2
            let rr = i.isMultiple(of: 2) ? r : r * inner
            let pt = CGPoint(x: c.x + CGFloat(cos(a)) * rr, y: c.y + CGFloat(sin(a)) * rr)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

/// Section title on the dark shop background: small painted icon + Yeseva One title.
struct ShopSectionTitle: View {
    let text: String
    var art: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let art, UIKitArt.has(art) {
                KitImage(name: art).frame(width: 24, height: 24)
            }
            Text(text)
                .font(Theme.heading(18))
                .foregroundColor(Theme.goldLight)
                .shadow(color: .black.opacity(0.5), radius: 0, y: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Reward item icon

/// One reward item's painted icon (coins / gems / event tokens use their own icons).
struct RewardItemIcon: View {
    let item: RewardItem
    var size: CGFloat

    var body: some View {
        if item.id == "coins" {
            CoinIcon(size: size)
        } else if item.id == "gems" {
            GemIcon(size: size)
        } else if item.id == "tokens" {
            EventTokenIcon(size: size)
        } else {
            SymbolArt(item.systemImage, art: item.art ?? Self.fallbackArt(item.id), size: size, color: item.color)
        }
    }

    /// Painted art for items whose RewardItem has no art name.
    static func fallbackArt(_ id: String) -> String? {
        switch id {
        case "booster_random": return "it_icon_gift"
        case "card": return "medal_cards"
        case "skin": return "medal_brush"
        case "frame": return "it_frame_gold"
        case "decor": return "decor_lamp"
        case "seal": return "stamp_star"
        case "photo": return "medal_frame"
        case "joker": return "medal_cards"
        default: return nil
        }
    }
}

// MARK: - Horizontal reward track

enum TrackCellState { case locked, pending, claimable, claimed }

/// One reward cell of a track: big art of the first item, its amount, a "+N" for more items, a lock / tick badge.
struct TrackRewardCell: View {
    let reward: RewardBundle?
    let tint: ShopTint
    let state: TrackCellState
    var width: CGFloat = 76
    var height: CGFloat = 84
    let action: () -> Void

    var body: some View {
        let items = reward?.displayItems ?? []
        Button(action: action) {
            VStack(spacing: 2) {
                if let first = items.first {
                    RewardItemIcon(item: first, size: 28)
                        .frame(height: 40)
                    Text(first.amount)
                        .font(Theme.display(15))
                        .foregroundColor(tint.text)
                        .shadow(color: tint.text == .white ? .black.opacity(0.4) : .clear, radius: 0, y: 1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                    if items.count > 1 {
                        HStack(spacing: 2) {
                            RewardItemIcon(item: items[1], size: 11)
                            Text(items[1].amount)
                                .font(Theme.display(10))
                                .foregroundColor(tint.text)
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                        }
                    }
                }
            }
            .padding(.horizontal, 4)
            .frame(width: width, height: height)
            .glossyTile(tint, cornerRadius: 14, highlight: state == .claimable)
            .overlay {
                if state == .locked {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black.opacity(0.28))
                } else if state == .claimed {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black.opacity(0.18))
                }
            }
            .overlay(alignment: .topTrailing) { badge.offset(x: 6, y: -6) }
        }
        .buttonStyle(.plain)
        .disabled(state != .claimable)
    }

    @ViewBuilder private var badge: some View {
        switch state {
        case .locked: Self.badgeArt("ui_badge_lock", fallback: "lock.fill", color: Theme.inkSoft)
        case .claimed: Self.badgeArt("ui_badge_check", fallback: "checkmark.circle.fill", color: Theme.green)
        case .claimable: Self.badgeArt("ui_badge_sparkle", fallback: "gift.fill", color: Theme.accentDark)
        case .pending: EmptyView()
        }
    }

    static func badgeArt(_ name: String, fallback: String, color: Color) -> some View {
        Group {
            if UIKitArt.has(name) {
                KitImage(name: name)
            } else {
                Image(systemName: fallback)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(color)
                    .background(Circle().fill(Color.white).padding(1))
            }
        }
        .frame(width: 24, height: 24)
    }
}

/// Numbered step node on the track rail (green when reached, gold ring on the current step).
struct TrackNode: View {
    let step: Int
    let reached: Bool
    let current: Bool

    var body: some View {
        Text("\(step)")
            .font(Theme.display(15))
            .foregroundColor(reached ? .white : Theme.textOnDarkSoft)
            .shadow(color: .black.opacity(0.4), radius: 0, y: 1)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(width: 34, height: 34)
            .background(Circle().fill(reached ? AnyShapeStyle(LinearGradient(colors: ShopTint.green.colors, startPoint: .top, endPoint: .bottom))
                                              : AnyShapeStyle(Theme.backgroundLift)))
            .overlay(Circle().strokeBorder(current ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.gold.opacity(0.8)),
                                           lineWidth: current ? 4 : 2))
            .shadow(color: current ? Theme.goldLight.opacity(0.9) : .clear, radius: 6)
            .scaleEffect(current ? 1.15 : 1)
    }
}

/// Row label at the start of a track ("Бесплатно" / "Золото" ...), as a tinted plaque.
struct TrackRowLabel: View {
    let title: String
    let tint: ShopTint
    var art: String? = nil

    var body: some View {
        VStack(spacing: 2) {
            if let art, UIKitArt.has(art) {
                KitImage(name: art).frame(width: 30, height: 30)
            }
            Text(title)
                .font(Theme.heading(12))
                .foregroundColor(tint.text)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .padding(4)
        .frame(width: 64, height: 84)
        .glossyTile(tint, cornerRadius: 12)
    }
}

/// Horizontal reward track: one column per step (a cell per row, the step node on the rail between the first
/// row and the others); the rail fills up to the reached step; opens centred on `focus`.
struct HorizontalRewardTrack<Cell: View>: View {
    let steps: Int
    let reached: Int
    let focus: Int
    /// Rows from the top; the node rail sits after the first row (free on top, paid rows below).
    let rows: [(title: String, tint: ShopTint, art: String?)]
    let cell: (_ row: Int, _ step: Int) -> Cell

    init(steps: Int, reached: Int, focus: Int, rows: [(title: String, tint: ShopTint, art: String?)],
         @ViewBuilder cell: @escaping (_ row: Int, _ step: Int) -> Cell) {
        self.steps = steps
        self.reached = reached
        self.focus = focus
        self.rows = rows
        self.cell = cell
    }

    private let colWidth: CGFloat = 80

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            // Fixed row labels on the leading edge.
            VStack(spacing: 6) {
                ForEach(rows.indices, id: \.self) { r in
                    TrackRowLabel(title: rows[r].title, tint: rows[r].tint, art: rows[r].art)
                    if r == 0 { Color.clear.frame(height: 40) }
                }
            }
            .padding(.vertical, 8)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 6) {
                        ForEach(1...max(1, steps), id: \.self) { k in
                            column(k).id(k)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 8)
                }
                .onAppear { proxy.scrollTo(max(1, min(steps, focus)), anchor: .center) }
            }
        }
        .padding(.leading, 10)
        // Fixed height: a horizontal scroll view would otherwise take all the free vertical space.
        .frame(height: CGFloat(rows.count) * 90 + 40 + 16)
    }

    private func column(_ k: Int) -> some View {
        VStack(spacing: 6) {
            ForEach(rows.indices, id: \.self) { r in
                cell(r, k).frame(width: colWidth - 4)
                if r == 0 { rail(k) }
            }
        }
        .frame(width: colWidth)
    }

    /// Rail segment through the node: filled (gold) up to the reached step.
    private func rail(_ k: Int) -> some View {
        ZStack {
            HStack(spacing: 0) {
                Capsule().fill(k <= reached ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.black.opacity(0.35)))
                    .frame(height: 8)
                Capsule().fill(k < reached ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.black.opacity(0.35)))
                    .frame(height: 8)
            }
            .padding(.horizontal, -6)
            TrackNode(step: k, reached: k <= reached, current: k == max(1, min(steps, reached)))
            if k == max(1, min(steps, reached)), UIKitArt.has("ic_beetle") {
                // "You are here": the beetle sits on the current step.
                KitImage(name: "ic_beetle")
                    .frame(width: 22, height: 22)
                    .offset(x: 22, y: -14)
            }
        }
        .frame(height: 40)
    }
}
