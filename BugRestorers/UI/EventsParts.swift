//
//  EventsParts.swift
//  UI
//
//  Shared pieces of the Events / Race / Rating / Fame / Achievements / Settings redesign:
//  fit-without-scroll container, page arrows + dots, podium (top 3 with painted medals), reward chests
//  per place, and the compact event cards of the Events tab (calendar: EventCalendarView.swift).
//

import SwiftUI

// MARK: - Fit or scroll

/// Shows the content as is when it fits the height; only a screen too short for it (iPhone SE with a long
/// locale) gets a scroll view as the last resort.
struct EvFitOrScroll<Content: View>: View {
    private let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            content()
            ScrollView(showsIndicators: false) { content() }
        }
    }
}

// MARK: - Pager

/// Painted gold arrows with gold page dots between them (GoldPagerFix.swift); nothing for a single page.
struct EvPagerBar: View {
    @Binding var page: Int
    let count: Int
    /// Dots on a light (cream) panel (the gold dots read on both now; kept for the call sites).
    var onLight = false

    var body: some View {
        GoldPagerBar(page: $page, count: count)
    }
}

extension View {
    /// Horizontal swipe turns the page (buttons inside keep working: the drag needs 24 pt).
    func evPagerSwipe(page: Binding<Int>, count: Int) -> some View {
        gesture(
            DragGesture(minimumDistance: 24)
                .onEnded { v in
                    guard abs(v.translation.width) > abs(v.translation.height) * 1.3, abs(v.translation.width) > 40 else { return }
                    let next = page.wrappedValue + (v.translation.width < 0 ? 1 : -1)
                    guard next >= 0, next < count else { return }
                    SoundEngine.shared.play(.click)
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { page.wrappedValue = next }
                }
        )
    }
}

// MARK: - EvPodium

/// Painted gold / silver / bronze medal (fame_medal_*) with the place on a small chip; plain disc otherwise.
struct EvPlaceMedal: View {
    let place: Int
    var size: CGFloat = 34

    private var art: String? {
        switch place {
        case 1: return "fame_medal_gold"
        case 2: return "fame_medal_silver"
        case 3: return "fame_medal_bronze"
        default: return nil
        }
    }

    var body: some View {
        if let art, UIKitArt.has(art) {
            KitImage(name: art)
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.35), radius: 2, y: 1.5)
        } else {
            RacePlaceBadge(place: place)
                .frame(width: size, height: size)
        }
    }
}

/// One step of a top-3 podium: avatar with its medal, name, score and the pedestal with the place number.
struct EvPodiumSlot<Avatar: View>: View {
    let place: Int
    let name: String
    let score: String
    var highlighted = false
    var scoreArt: String? = nil
    @ViewBuilder let avatar: () -> Avatar

    private var pedestalHeight: CGFloat { place == 1 ? 46 : (place == 2 ? 34 : 24) }
    private var avatarSize: CGFloat { place == 1 ? 54 : 44 }
    private var tint: [Color] {
        switch place {
        case 1: return [Color(hex: "#FFE58A"), Color(hex: "#E0A82E"), Color(hex: "#A8731A")]
        case 2: return [Color(hex: "#F4F6F8"), Color(hex: "#C3CBD3"), Color(hex: "#7E8893")]
        default: return [Color(hex: "#F2BE8C"), Color(hex: "#C47F43"), Color(hex: "#7E4A24")]
        }
    }

    var body: some View {
        VStack(spacing: 3) {
            avatar()
                .frame(width: avatarSize, height: avatarSize)
                .background(
                    Circle()
                        .fill(highlighted ? Theme.goldLight : tint[1])
                        .opacity(highlighted ? 0.85 : 0.45)
                        .blur(radius: 6)
                        .scaleEffect(1.3)
                )
                .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                .overlay(alignment: .bottomTrailing) {
                    EvPlaceMedal(place: place, size: place == 1 ? 30 : 26).offset(x: 8, y: 8)
                }
                .padding(.bottom, 4)
            Text(name)
                .font(Theme.font(13, .heavy))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.7), radius: 0, x: 0, y: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
            HStack(spacing: 3) {
                if let scoreArt, UIKitArt.has(scoreArt) {
                    KitImage(name: scoreArt).frame(width: 15, height: 15)
                }
                Text(score)
                    .font(Theme.display(14))
                    .monospacedDigit()
                    .foregroundColor(Theme.goldLight)
                    .shadow(color: .black.opacity(0.7), radius: 0, x: 0, y: 1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(LinearGradient(colors: [tint[0], tint[1], tint[2]], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.55), lineWidth: 1.5).padding(2))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(highlighted ? Theme.green : tint[2], lineWidth: highlighted ? 3 : 1.5))
                Text("\(place)")
                    .font(Theme.display(place == 1 ? 30 : 24))
                    .foregroundColor(.white)
                    .shadow(color: tint[2], radius: 0, x: 0, y: 2)
            }
            .frame(height: pedestalHeight)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Second, first and third side by side, bottoms aligned (the classic podium).
struct EvPodium<Slot: View>: View {
    let count: Int
    @ViewBuilder let slot: (Int) -> Slot

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            ForEach([2, 1, 3].filter { $0 <= count }, id: \.self) { place in
                slot(place)
            }
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - Reward chests

/// Chest art of a reward place: gold for 1st, silver for 2nd, wood for 3rd.
enum PlaceChest {
    static func art(_ place: Int) -> String {
        switch place {
        case 1: return "ui_chest_gold"
        case 2: return "ui_chest_silver"
        default: return "ui_chest_wood"
        }
    }
}

/// A chest with its place medal and the reward under it; the player's place glows.
struct PlaceChestTile: View {
    let place: Int
    let reward: RewardBundle
    var highlighted = false
    var claimed = false
    /// Bigger chest and reward numbers (race screen on taller phones / iPad, where the bottom was empty).
    var large = false

    var body: some View {
        let chestW: CGFloat = large ? 88 : 64
        let chestH: CGFloat = large ? 76 : 55
        VStack(spacing: large ? 4 : 2) {
            ZStack(alignment: .topLeading) {
                let art = PlaceChest.art(place) + (claimed ? "_open" : "")
                if UIKitArt.has(art) {
                    KitImage(name: art).frame(width: chestW, height: chestH)
                } else {
                    PaintedGlyph(systemName: "gift.fill")
                        .font(.system(size: large ? 44 : 32, weight: .bold))
                        .foregroundColor(Theme.gold)
                        .frame(width: chestW, height: chestH)
                }
                EvPlaceMedal(place: place, size: large ? 30 : 24).offset(x: -8, y: -6)
            }
            // Round 14: short series with a rest (no endless loop); the player's own chest is the only one.
            .claimPulse(highlighted && !claimed, amount: 0.05)
            // Icon 16 -> amount 12.8 pt (review r11: the 13 pt icon gave 10 pt numbers).
            RewardRow(reward: reward, iconSize: large ? 21 : 16)
                .lineLimit(1)
                .minimumScaleFactor(0.95)
                .frame(minHeight: large ? 28 : 22)
        }
        .padding(.vertical, large ? 10 : 6)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(highlighted ? AnyShapeStyle(LinearGradient(colors: [Theme.goldLight, Theme.gold], startPoint: .top, endPoint: .bottom))
                                  : AnyShapeStyle(Theme.cream.opacity(0.92)))
        )
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(highlighted ? Theme.accent : Theme.goldDark.opacity(0.4), lineWidth: highlighted ? 2.5 : 1))
        // Round 14: a tap or a hold says what is in the chest.
        .rewardTip(bundle: reward)
    }
}

// MARK: - Events tab cards

/// One tile of the Events tab grid (a finished race waiting for its reward is shown as finished).
struct EventTileItem: Identifiable {
    let event: LiveEventDef
    let finished: Bool
    var id: String { event.id + (finished ? "#done" : "") }
}

extension LiveEventDef {
    /// Opens the event (or the "double" toast), marks it seen: shared by every Events tab card.
    @MainActor func openFromEventsTab() {
        let events = LiveEvents.shared
        SoundEngine.shared.play(.click)
        events.markSeen(self)
        if (kind ?? .race) == .double {
            // Round 14: no screen of its own, so the card says what doubles and leads to the packs.
            EventArt.openDoublePacks()
        } else {
            AppRouter.shared.push(.event(id))
        }
    }
}

/// Timer pill with the painted clock badge (art ui_badge_clock; SF clock fallback inside TimerLabel).
struct EventTimerPill: View {
    let until: Date
    var prefix: String? = nil
    var fontSize: CGFloat = 13

    var body: some View {
        let art = UIKitArt.has("ui_badge_clock")
        HStack(spacing: 4) {
            if art { KitImage(name: "ui_badge_clock").frame(width: fontSize + 5, height: fontSize + 5) }
            TimerLabel(until: until, prefix: prefix, font: Theme.display(fontSize), color: .white,
                       systemImage: art ? nil : "clock.fill")
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(.leading, 5)
        .padding(.trailing, 9)
        .padding(.vertical, 3)
        .background(Capsule().fill(Color.black.opacity(0.55)))
        .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.8), lineWidth: 1))
    }
}

/// Big illustrated card of the current event: its banner art (or the medallion on a coloured panel), title,
/// timer, progress and a Play-style "open" plaque.
struct EventHeroCard: View {
    let event: LiveEventDef
    var finished = false
    /// The Events tab pulses one "Play" at most (the first unseen event).
    var pulse = false
    @ObservedObject private var events = LiveEvents.shared

    var body: some View {
        let kind = event.kind ?? .race
        let goal = events.goal(for: event)
        let value = events.progressValue(for: event)
        Button { event.openFromEventsTab() } label: {
            VStack(spacing: 0) {
                art(kind: kind)
                    .overlay(alignment: .topTrailing) {
                        Group {
                            if finished {
                                Text(L("events.finished"))
                                    .font(Theme.display(13))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 10).padding(.vertical, 4)
                                    .background(Capsule().fill(Theme.red))
                            } else {
                                EventTimerPill(until: event.end, fontSize: 14)
                            }
                        }
                        .padding(8)
                    }
                VStack(spacing: 6) {
                    HStack(spacing: 8) {
                        Text(event.displayTitle)
                            .font(Theme.heading(20))
                            .foregroundColor(Theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.55)
                        Spacer(minLength: 4)
                        if UIKitArt.has("ui_round_play") {
                            KitImage(name: "ui_round_play").frame(width: 38, height: 38)
                                .claimPulse(pulse && !finished, amount: 0.06)
                        }
                    }
                    if goal > 0 {
                        KitProgressBar(value: Double(value) / Double(goal), fill: kind.barFill, height: 20, label: "\(value)/\(goal)")
                    } else {
                        HStack(spacing: 8) {
                            Text(L("events.double_info"))
                                .font(Theme.font(12, .bold))
                                .foregroundColor(Theme.inkSoft)
                                .multilineTextAlignment(.leading)
                                .lineLimit(3)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if kind == .double {
                                TodayPillLabel(kind: .green, fontSize: 13, height: 26) {
                                    Text(L("events.double.cta"))
                                }
                                .fixedSize()
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Theme.creamGradient)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 3))
            .shadow(color: .black.opacity(0.4), radius: 6, y: 4)
            // Round 14: the "new" badge sits inside the card (it used to hang over the corner).
            .overlay(alignment: .topLeading) {
                Badge(count: events.progress(for: event).seen ? 0 : 1).padding(8)
            }
        }
        .buttonStyle(TodayPressStyle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func art(kind: LiveEventType) -> some View {
        if let banner = EventArt.banner(event) {
            // The event's own banner; a themed season only adds its small accent in the corner.
            Image(uiImage: banner).resizable().interpolation(.medium).aspectRatio(3, contentMode: .fit)
                .overlay(alignment: .bottomLeading) {
                    EventThemeAccent(event: event, size: 40).padding(6)
                }
        } else {
            // No wide banner of its own: the event's medallion, big, over the theme's scene (winter) or on
            // a glow over the kind's colour.
            let backdrop = EventArt.themeBackdropName(event).flatMap { UIKitArt.image($0) }
            Color.clear
                .aspectRatio(3, contentMode: .fit)
                .overlay {
                    ZStack {
                        if let backdrop {
                            Image(uiImage: backdrop).resizable().interpolation(.medium).scaledToFill()
                            Color.black.opacity(0.2)
                        } else {
                            LinearGradient(colors: [kind.accent.opacity(0.75), kind.accent], startPoint: .top, endPoint: .bottom)
                        }
                        if UIKitArt.has("ui_sunburst") {
                            SoftGlow().opacity(0.45).scaleEffect(1.6)
                        }
                        if let icon = EventArt.medallion(event) {
                            Image(uiImage: icon).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                                .frame(height: 96)
                                .shadow(color: .black.opacity(0.35), radius: 4, y: 3)
                                .overlay(alignment: .bottomTrailing) {
                                    if backdrop == nil { EventThemeAccent(event: event, size: 40).offset(x: 8, y: 6) }
                                }
                        } else {
                            PaintedGlyph(systemName: kind.symbolName, art: kind.symbolName == "square.grid.3x3.fill" ? "ev_double" : nil)
                                .font(.system(size: 54, weight: .bold))
                                .foregroundColor(.white)
                        }
                    }
                }
                .clipped()
        }
    }
}

/// The theme's small painted accent (Winter Tale: the wreath) drawn over an event's own medallion or banner.
/// Nothing for events without a theme accent.
struct EventThemeAccent: View {
    let event: LiveEventDef
    let size: CGFloat

    var body: some View {
        if let name = EventArt.themeAccentName(event) {
            KitImage(name: name)
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.35), radius: 1.5, y: 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// Tile of another running event (grid of the Events tab): medallion, title, timer, bar. Two share a row;
/// a lone tile (odd count) is `wide`: medallion on the left, text on the right, full width. `height` fixes
/// the tile height so every tile of the grid is the same size.
struct EventTile: View {
    let event: LiveEventDef
    var finished = false
    var wide = false
    var height: CGFloat? = nil
    /// The Events tab pulses one "Play" at most (the first unseen event).
    var pulse = false
    @ObservedObject private var events = LiveEvents.shared

    /// One height for every tile of the Events tab grid (2-line title included).
    static let fixedHeight: CGFloat = 178

    var body: some View {
        Button { event.openFromEventsTab() } label: {
            Group {
                if wide, let banner = EventArt.banner(event) {
                    // Review round 12: a lone tile with painted art (stamps: banner_stamps) shows its banner like
                    // the hero card, the collected stamps in colour and a Play button (was an empty beige box).
                    VStack(spacing: 6) {
                        Color.clear
                            .frame(maxWidth: .infinity)
                            .frame(height: 68)
                            .overlay(Image(uiImage: banner).resizable().interpolation(.medium).scaledToFill())
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(Theme.gold.opacity(0.8), lineWidth: 1.5))
                            // The event's own banner; the season only adds its small accent.
                            .overlay(alignment: .bottomLeading) {
                                EventThemeAccent(event: event, size: 30).padding(4)
                            }
                        HStack(alignment: .center, spacing: 8) {
                            title(alignment: .leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            timer
                                .fixedSize()
                        }
                        HStack(alignment: .center, spacing: 10) {
                            VStack(spacing: 5) {
                                if kind == .stamp { stampStrip }
                                bar
                            }
                            .frame(maxWidth: .infinity)
                            if UIKitArt.has("ui_round_play") {
                                KitImage(name: "ui_round_play")
                                    .frame(width: 40, height: 40)
                                    .claimPulse(pulse && !finished, amount: 0.06)
                            }
                        }
                    }
                } else if kind == .double && wide {
                    // "Double cards" (round 14): what doubles, in words, and the way to the packs.
                    HStack(spacing: 12) {
                        medallion(size: 84)
                        VStack(alignment: .leading, spacing: 6) {
                            title(alignment: .leading)
                            timer
                            doubleNote(alignment: .leading)
                            doublePill(fullWidth: false)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 6)
                } else if kind == .double {
                    // 10 + 44 + 4 + title (2 lines, 34) + 4 + note (2 lines, 30) + 4 + 26 + 10 = 166 of 178 pt.
                    VStack(spacing: 4) {
                        HStack(spacing: 8) {
                            medallion(size: 44)
                            timer
                        }
                        title(alignment: .center)
                        doubleNote(alignment: .center)
                        Spacer(minLength: 0)
                        doublePill(fullWidth: true)
                    }
                } else if wide {
                    HStack(spacing: 12) {
                        medallion(size: 84)
                        VStack(alignment: .leading, spacing: 6) {
                            title(alignment: .leading)
                            timer
                            // Review 11: the stamps card was an empty beige box right of the bar; it shows
                            // the mini album (inked stamps in colour, missing ones faint).
                            if kind == .stamp { stampStrip }
                            bar
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 6)
                } else {
                    VStack(spacing: 5) {
                        medallion(size: 62)
                        title(alignment: .center)
                        timer
                        bar
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.creamGradient))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.gold, lineWidth: 2))
            .shadow(color: .black.opacity(0.3), radius: 4, y: 3)
            // Round 14: the "new" badge sits inside the card (it used to hang over the corner).
            .overlay(alignment: .topTrailing) {
                Badge(count: events.progress(for: event).seen ? 0 : 1).padding(7)
            }
        }
        .buttonStyle(TodayPressStyle())
        .accessibilityElement(children: .combine)
    }

    private var kind: LiveEventType { event.kind ?? .race }

    /// "Every pack gives x2 cards" under the title of the "Double cards" tile.
    private func doubleNote(alignment: TextAlignment) -> some View {
        Text(L("events.double.short"))
            .font(Theme.font(12, .bold))
            .foregroundColor(Theme.inkSoft)
            .multilineTextAlignment(alignment)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The tile is the button; the pill shows where the tap leads (the shop's packs).
    private func doublePill(fullWidth: Bool) -> some View {
        TodayPillLabel(kind: .green, fontSize: 13, height: 26, fullWidth: fullWidth) {
            Text(L("events.double.cta"))
        }
        .fixedSize(horizontal: !fullWidth, vertical: true)
    }

    private func medallion(size: CGFloat) -> some View {
        ZStack {
            if let icon = EventArt.medallion(event) {
                Image(uiImage: icon).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
            } else {
                Circle().fill(LinearGradient(colors: [kind.accent.opacity(0.7), kind.accent], startPoint: .top, endPoint: .bottom))
                PaintedGlyph(systemName: kind.symbolName, art: kind.symbolName == "square.grid.3x3.fill" ? "ev_double" : nil)
                    .font(.system(size: size * 0.42, weight: .bold))
                    .foregroundColor(.white)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
        // The season's accent (winter: the wreath) on the event's own medallion.
        .overlay(alignment: .bottomTrailing) {
            EventThemeAccent(event: event, size: size * 0.42).offset(x: size * 0.1, y: size * 0.06)
        }
    }

    private func title(alignment: TextAlignment) -> some View {
        Text(event.displayTitle)
            .font(Theme.font(wide ? 16 : 14, .heavy))
            .foregroundColor(Theme.ink)
            .multilineTextAlignment(alignment)
            .labelLines(event.displayTitle)
    }

    @ViewBuilder
    private var timer: some View {
        if finished {
            Text(L("events.finished"))
                .font(Theme.font(12, .heavy))
                .foregroundColor(Theme.red)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        } else {
            TimerLabel(until: LiveEvents.shared.displayEnd(event), font: Theme.font(wide ? 14 : 12, .bold), color: Theme.inkSoft,
                       systemImage: UIKitArt.has("ui_badge_clock") ? nil : "clock.fill")
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }

    /// One row of the stamp album: collected stamps inked, the rest faint (at most 10 slots).
    private var stampStrip: some View {
        let goal = min(10, max(1, events.goal(for: event)))
        let value = events.progressValue(for: event)
        return HStack(spacing: 3) {
            ForEach(1...goal, id: \.self) { k in
                Group {
                    if let art = StampArt.name(for: k) {
                        KitImage(name: art)
                    } else {
                        Circle().strokeBorder(StampArt.burgundy, lineWidth: 1.5)
                    }
                }
                .frame(minWidth: 0, maxWidth: 26)
                .aspectRatio(1, contentMode: .fit)
                // Collected stamps in full colour; the missing ones still readable, faded (review round 12).
                .saturation(k <= value ? 1 : 0.5)
                .opacity(k <= value ? 1 : 0.45)
                .shadow(color: .black.opacity(k <= value ? 0.3 : 0), radius: 1, y: 1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: 26, alignment: .leading)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var bar: some View {
        let goal = events.goal(for: event)
        if goal > 0 {
            let value = events.progressValue(for: event)
            KitProgressBar(value: Double(value) / Double(goal), fill: kind.barFill, height: 16, label: "\(value)/\(goal)")
        } else {
            Color.clear.frame(height: 16)
        }
    }
}
