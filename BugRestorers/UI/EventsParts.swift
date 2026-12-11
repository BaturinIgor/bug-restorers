//
//  EventsParts.swift
//  UI
//
//  Shared pieces of the Events / Race / Rating / Fame / Achievements / Settings redesign:
//  fit-without-scroll container, page arrows + dots, podium (top 3 with painted medals), reward chests
//  per place, and the compact event cards of the Events tab.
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

/// Round painted arrows with page dots between them; nothing for a single page.
struct EvPagerBar: View {
    @Binding var page: Int
    let count: Int
    /// Dots on a light (cream) panel.
    var onLight = false

    var body: some View {
        if count > 1 {
            HStack(spacing: 14) {
                arrow(back: true)
                HStack(spacing: 6) {
                    ForEach(0..<count, id: \.self) { i in
                        Circle()
                            .fill(i == page ? Theme.goldLight : (onLight ? Theme.ink.opacity(0.25) : Color.white.opacity(0.4)))
                            .overlay(Circle().strokeBorder(Theme.goldDark.opacity(i == page ? 0.8 : 0), lineWidth: 1))
                            .frame(width: i == page ? 11 : 7, height: i == page ? 11 : 7)
                    }
                }
                arrow(back: false)
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: page)
        }
    }

    private func arrow(back: Bool) -> some View {
        let target = back ? page - 1 : page + 1
        let enabled = target >= 0 && target < count
        return Button {
            guard enabled else { return }
            SoundEngine.shared.play(.click)
            Haptics.shared.selection()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { page = target }
        } label: {
            Group {
                if UIKitArt.has("ui_round_back") {
                    KitImage(name: "ui_round_back")
                        .scaleEffect(x: back ? 1 : -1, y: 1)
                } else {
                    Image(systemName: back ? "chevron.backward" : "chevron.forward")
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundColor(.white)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.accent))
                }
            }
            .frame(width: 36, height: 36)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.35)
        .disabled(!enabled)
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

    var body: some View {
        VStack(spacing: 2) {
            ZStack(alignment: .topLeading) {
                let art = PlaceChest.art(place) + (claimed ? "_open" : "")
                if UIKitArt.has(art) {
                    KitImage(name: art).frame(width: 58, height: 50)
                } else {
                    Image(systemName: "gift.fill")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundColor(Theme.gold)
                        .frame(width: 58, height: 50)
                }
                EvPlaceMedal(place: place, size: 22).offset(x: -8, y: -6)
            }
            .juicePulse(highlighted && !claimed, amount: 0.05)
            RewardRow(reward: reward, iconSize: 13)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(minHeight: 20)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(highlighted ? AnyShapeStyle(LinearGradient(colors: [Theme.goldLight, Theme.gold], startPoint: .top, endPoint: .bottom))
                                  : AnyShapeStyle(Theme.cream.opacity(0.92)))
        )
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(highlighted ? Theme.accent : Theme.goldDark.opacity(0.4), lineWidth: highlighted ? 2.5 : 1))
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
            AppRouter.shared.showToast(L("events.double_info"))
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
                                .juicePulse(!finished && !events.progress(for: event).seen, amount: 0.06)
                        }
                    }
                    if goal > 0 {
                        KitProgressBar(value: Double(value) / Double(goal), fill: kind.barFill, height: 20, label: "\(value)/\(goal)")
                    } else {
                        Text(L("events.double_info"))
                            .font(Theme.font(12, .bold))
                            .foregroundColor(Theme.inkSoft)
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Theme.creamGradient)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 3))
            .shadow(color: .black.opacity(0.4), radius: 6, y: 4)
            .overlay(alignment: .topLeading) {
                Badge(count: events.progress(for: event).seen ? 0 : 1).offset(x: -4, y: -4)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func art(kind: LiveEventType) -> some View {
        if let banner = EventArt.banner(event) {
            Image(uiImage: banner).resizable().interpolation(.medium).aspectRatio(3, contentMode: .fit)
        } else {
            // No wide banner: the medallion big on its own sunburst over the kind's colour.
            ZStack {
                LinearGradient(colors: [kind.accent.opacity(0.75), kind.accent], startPoint: .top, endPoint: .bottom)
                if UIKitArt.has("ui_sunburst") {
                    KitImage(name: "ui_sunburst").opacity(0.45).scaleEffect(1.6)
                }
                if let icon = EventArt.medallion(event) {
                    Image(uiImage: icon).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                        .frame(height: 96)
                        .shadow(color: .black.opacity(0.35), radius: 4, y: 3)
                } else {
                    Image(systemName: kind.symbolName)
                        .font(.system(size: 54, weight: .bold))
                        .foregroundColor(.white)
                }
            }
            .aspectRatio(3, contentMode: .fit)
            .clipped()
        }
    }
}

/// Square-ish tile of another running event (grid of the Events tab): medallion, title, timer, bar.
struct EventTile: View {
    let event: LiveEventDef
    var finished = false
    @ObservedObject private var events = LiveEvents.shared

    var body: some View {
        let kind = event.kind ?? .race
        let goal = events.goal(for: event)
        let value = events.progressValue(for: event)
        Button { event.openFromEventsTab() } label: {
            VStack(spacing: 5) {
                ZStack {
                    if let icon = EventArt.medallion(event) {
                        Image(uiImage: icon).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                    } else {
                        Circle().fill(LinearGradient(colors: [kind.accent.opacity(0.7), kind.accent], startPoint: .top, endPoint: .bottom))
                        Image(systemName: kind.symbolName)
                            .font(.system(size: 26, weight: .bold))
                            .foregroundColor(.white)
                    }
                }
                .frame(width: 62, height: 62)
                .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
                Text(event.displayTitle)
                    .font(Theme.font(14, .heavy))
                    .foregroundColor(Theme.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
                if finished {
                    Text(L("events.finished"))
                        .font(Theme.font(12, .heavy))
                        .foregroundColor(Theme.red)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                } else {
                    TimerLabel(until: event.end, font: Theme.font(12, .bold), color: Theme.inkSoft,
                               systemImage: UIKitArt.has("ui_badge_clock") ? nil : "clock.fill")
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                if goal > 0 {
                    KitProgressBar(value: Double(value) / Double(goal), fill: kind.barFill, height: 16, label: "\(value)/\(goal)")
                } else {
                    Color.clear.frame(height: 16)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.creamGradient))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.gold, lineWidth: 2))
            .shadow(color: .black.opacity(0.3), radius: 4, y: 3)
            .overlay(alignment: .topTrailing) {
                Badge(count: events.progress(for: event).seen ? 0 : 1).offset(x: 4, y: -4)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// Small card of an event that has not started yet (horizontal row under the running ones).
struct UpcomingEventChip: View {
    let event: LiveEventDef

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                if let icon = EventArt.medallion(event) {
                    Image(uiImage: icon).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                } else {
                    Image(systemName: event.kind?.symbolName ?? "calendar")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(event.kind?.accent ?? Theme.gold)
                }
            }
            .frame(width: 44, height: 44)
            .saturation(0.6)
            .overlay(alignment: .bottomTrailing) {
                if UIKitArt.has("ui_badge_lock") {
                    KitImage(name: "ui_badge_lock").frame(width: 18, height: 18).offset(x: 3, y: 3)
                }
            }
            Text(event.kind?.title ?? event.type)
                .font(Theme.font(12, .heavy))
                .foregroundColor(Theme.textOnDark)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
            TimerLabel(until: event.start, font: Theme.font(12, .bold), color: Theme.goldLight,
                       systemImage: UIKitArt.has("ui_badge_clock") ? nil : "hourglass")
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .frame(width: 104)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black.opacity(0.4)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.gold.opacity(0.5), lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("\(event.kind?.title ?? event.type), \(L("events.starts_in"))"))
    }
}
