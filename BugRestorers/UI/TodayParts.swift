//
//  TodayParts.swift
//  UI
//
//  Compact building blocks for the no-scroll Today hub and its sub-screens (daily tasks, ad ladder):
//  a small painted pill button, a vertical "quick tile" (tasks / puzzle / cash desk / parcel side by side)
//  and a "mini tile" for the video goals. All art falls back to code-drawn shapes when a PNG is missing.
//

import SwiftUI

/// Small painted pill (ui_btn_green / ui_btn_blue / ui_btn_orange) for buttons inside compact tiles.
/// BulgeButtonStyle is 50 pt tall with 26 pt side padding: too big for an 80 pt wide tile.
struct TodayPillStyle: ButtonStyle {
    var kind: ButtonKind = .green
    var fontSize: CGFloat = 14
    var height: CGFloat = 30
    var fullWidth: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        TodayPillLabel(kind: kind, fontSize: fontSize, height: height, fullWidth: fullWidth) {
            configuration.label
        }
        .scaleEffect(configuration.isPressed ? 0.93 : 1)
        .brightness(configuration.isPressed ? -0.06 : 0)
        .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

/// The pill's look without a button (a tile that is itself the button shows it as its call to action).
struct TodayPillLabel<Content: View>: View {
    var kind: ButtonKind = .green
    var fontSize: CGFloat = 14
    var height: CGFloat = 30
    var fullWidth: Bool = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        HStack(spacing: 3) { content() }
            .font(Theme.display(fontSize))
            .foregroundColor(.white)
            .shadow(color: kind.shadow.opacity(0.7), radius: 0, x: 0, y: 1.2)
            .lineLimit(1)
            .minimumScaleFactor(0.55)
            .padding(.horizontal, 10)
            .padding(.bottom, 2)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(height: height)
            .background(face)
    }

    @ViewBuilder private var face: some View {
        if let art = kind.artName, UIKitArt.has(art) {
            PillArt(name: art)
        } else {
            Capsule()
                .fill(LinearGradient(colors: [kind.top, kind.bottom], startPoint: .top, endPoint: .bottom))
                .background(Capsule().fill(kind.shadow).offset(y: 2))
                .overlay(Capsule().inset(by: 1.5).stroke(Color.white.opacity(0.35), lineWidth: 1))
        }
    }
}

/// Press feedback for big tappable tiles (slight shrink, no colour change).
struct TodayPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

/// The one pulsing element of the Today hub (round 14, "one pulse per screen"): the first thing that can be
/// claimed, in reading order. Everything else that is ready keeps its static badge.
enum TodayHero: Equatable {
    case reward, tasks, parcel, cash, ladder, adGoal, adChest

    static func pick(reward: Bool, tasks: Bool, parcel: Bool, cash: Bool, ladder: Bool, adGoal: Bool,
                     adChest: Bool) -> TodayHero? {
        if reward { return .reward }
        if tasks { return .tasks }
        if parcel { return .parcel }
        if cash { return .cash }
        if ladder { return .ladder }
        if adGoal { return .adGoal }
        if adChest { return .adChest }
        return nil
    }
}

private struct TodayHeroKey: EnvironmentKey {
    static let defaultValue: TodayHero? = nil
}

extension EnvironmentValues {
    /// The hub's single pulsing element; nil outside the hub or when nothing is ready.
    var todayHero: TodayHero? {
        get { self[TodayHeroKey.self] }
        set { self[TodayHeroKey.self] = newValue }
    }
}

/// A vertical hub tile: glossy panel, painted medallion, serif title (two lines max) and a bottom slot
/// (progress bar, pill, timer). The whole tile is the button when `action` is set.
struct TodayQuickTile<Bottom: View>: View {
    let panel: String
    var fallback: Color = Theme.cream
    var onDark: Bool = false
    let art: [String]
    let symbol: String
    let title: String
    var badge: BadgeValue = .none
    var compact: Bool = false
    var pulse: Bool = false
    var accessibility: String? = nil
    var action: (() -> Void)? = nil
    @ViewBuilder var bottom: () -> Bottom

    var body: some View {
        if let action {
            Button {
                SoundEngine.shared.play(.click)
                action()
            } label: { face }
            .buttonStyle(TodayPressStyle())
        } else {
            face
        }
    }

    private var face: some View {
        // Spare height (tiles share the tallest one's height) goes above the medallion and above the bottom slot
        // in equal parts, so no tile shows an empty half (docs/15 #5).
        VStack(spacing: compact ? 4 : 6) {
            Spacer(minLength: 0)
            TodayArtIcon(art: art, symbol: symbol, size: compact ? 34 : 46)
                .overlay(alignment: .topTrailing) {
                    BadgeMark(value: badge).offset(x: 8, y: -4)
                }
                // Round 14: short series with a rest; only the hub's hero gets `pulse` (TodayHero).
                .claimPulse(pulse, amount: 0.06)
            Text(title)
                .font(Theme.heading(compact ? 12.5 : 14))
                .foregroundColor(onDark ? .white : Theme.ink)
                .shadow(color: onDark ? .black.opacity(0.45) : .clear, radius: 0, x: 0, y: 1)
                .multilineTextAlignment(.center)
                .labelLines(title)   // a one-word title ("Glücksrad") shrinks instead of breaking mid-word
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            bottom()
        }
        // Clear of the painted rim (11 pt at the tile scale): 12 pt sides, 12-14 pt top / bottom.
        .padding(.horizontal, 12)
        .padding(.top, compact ? 11 : 14)
        .padding(.bottom, compact ? 11 : 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(TodayTileBackground(art: panel, fallback: fallback, rewardTileScale: TodayTileBackground.thinRim))
        .shadow(color: .black.opacity(0.25), radius: 3, x: 0, y: 2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(accessibility.map { "\(title), \($0)" } ?? title))
    }
}

/// A small well inside the videos card: medallion + title on top, a middle row (bar / stamps) and an action row
/// of fixed height that is never empty (a disabled pill or the count stands in), so the three wells read as one
/// even row. Height comes from the content; the row of wells shares the tallest one's height.
struct TodayMiniTile<Middle: View, Action: View>: View {
    let art: [String]
    let symbol: String
    let title: String
    var tint: Color = Color.white
    var compact: Bool = false
    var pulse: Bool = false
    @ViewBuilder var middle: () -> Middle
    @ViewBuilder var action: () -> Action

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                TodayArtIcon(art: art, symbol: symbol, size: compact ? 28 : 32)
                    .claimPulse(pulse, amount: 0.07)
                Text(title)
                    .font(Theme.heading(compact ? 12 : 13))
                    .foregroundColor(Theme.ink)
                    .labelLines(title)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer(minLength: compact ? 4 : 8)
            middle()
            action()
                .frame(height: compact ? 28 : 30)
                .padding(.top, compact ? 4 : 6)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, compact ? 8 : 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(tint.opacity(0.6)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.gold.opacity(0.6), lineWidth: 1.5))
    }
}

/// Gap between the hub's cards: 12 pt (8 compact), growing to 28 pt when the screen has spare height.
struct TodayGap: View {
    var compact: Bool = false
    var minimum: CGFloat? = nil

    var body: some View {
        let low = minimum ?? (compact ? 8 : 12)
        Spacer(minLength: low)
            .frame(maxHeight: max(low, compact ? 16 : 28))
    }
}

/// Clock chip with the time left (reset / parcel), used in headers and on tiles.
struct TodayTimerChip: View {
    let until: Date
    var fontSize: CGFloat = 12

    var body: some View {
        TodayChip {
            if UIKitArt.has("ui_badge_clock") {
                KitImage(name: "ui_badge_clock").frame(width: 20, height: 20)
            }
            TimerLabel(until: until, font: Theme.display(fontSize), color: .white,
                       systemImage: UIKitArt.has("ui_badge_clock") ? nil : "clock.fill")
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }
}
