//
//  EventsView.swift
//  UI
//
//  events: active live events with timers and progress, upcoming events, and the host that
//  opens event_race / event_puzzle / event_stamp / event_pass / event_special / event_dig / event_board / event_merge.
//

import SwiftUI

struct EventsView: View {
    @ObservedObject private var events = LiveEvents.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("events.title"))
                    .font(Theme.heading(26))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(Theme.textOnDark)

                if events.rewardsBlocked {
                    Label(L("events.clock_warning"), systemImage: "clock.badge.exclamationmark")
                        .font(Theme.font(13, .bold))
                        .foregroundColor(Theme.red)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.cream))
                }

                let active = events.activeEvents
                if let winter = active.first(where: { EventArt.isWinter($0) }) {
                    WinterTaleBanner(event: winter)
                }
                if let themed = active.first(where: { !EventArt.isWinter($0) && ($0.kind == .dig || $0.kind == .board || $0.kind == .merge) }) {
                    EventThemeBanner(event: themed, title: themed.displayTitle)
                }
                if active.isEmpty && events.race == nil {
                    VStack(spacing: 10) {
                        if UIKitArt.has("ev_upcoming") {
                            KitImage(name: "ev_upcoming").frame(width: 84, height: 84)
                                .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
                        } else {
                            Image(systemName: "calendar.badge.clock")
                                .font(.system(size: 44, weight: .bold))
                                .foregroundColor(Theme.gold)
                        }
                        Text(L("events.none"))
                            .font(Theme.bodyFont)
                            .foregroundColor(Theme.textOnDarkSoft)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(30)
                }

                if let race = events.race, race.finalPlace != nil, !race.rewardClaimed,
                   !active.contains(where: { $0.id == race.eventId }) {
                    let e = events.event(id: race.eventId)
                        ?? LiveEventDef(id: race.eventId, type: LiveEventType.race.rawValue, start: race.joinedAt, end: race.endsAt)
                    EventCard(event: e, finished: true)
                }

                ForEach(active) { e in
                    EventCard(event: e, finished: false)
                }

                let upcoming = events.upcomingEvents(withinDays: 7).filter { $0.start > events.now }
                if !upcoming.isEmpty {
                    HStack(spacing: 8) {
                        if UIKitArt.has("ev_upcoming") {
                            KitImage(name: "ev_upcoming").frame(width: 30, height: 30)
                        }
                        Text(L("events.upcoming"))
                            .font(Theme.font(18, .heavy))
                            .foregroundColor(Theme.textOnDarkSoft)
                    }
                    .padding(.top, 8)
                    ForEach(upcoming) { e in
                        HStack(spacing: 10) {
                            if let icon = EventArt.medallion(e) {
                                Image(uiImage: icon).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                                    .frame(width: 36, height: 36)
                            } else {
                                Image(systemName: e.kind?.symbolName ?? "calendar")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundColor(e.kind?.accent ?? Theme.gold)
                                    .frame(width: 36)
                            }
                            Text(e.kind?.title ?? e.type)
                                .font(Theme.font(15, .heavy))
                                .foregroundColor(Theme.textOnDark)
                            Spacer()
                            TimerLabel(until: e.start, prefix: L("events.starts_in"), font: Theme.font(13, .bold),
                                       color: Theme.textOnDarkSoft, systemImage: "hourglass")
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.3)))
                    }
                }
            }
            .padding(16)
        }
    }
}

struct EventCard: View {
    let event: LiveEventDef
    let finished: Bool
    @ObservedObject private var events = LiveEvents.shared

    var body: some View {
        let kind = event.kind ?? .race
        let goal = events.goal(for: event)
        let value = events.progressValue(for: event)
        Button {
            SoundEngine.shared.play(.click)
            events.markSeen(event)
            if kind == .double {
                AppRouter.shared.showToast(L("events.double_info"))
            } else {
                AppRouter.shared.push(.event(event.id))
            }
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    if let icon = EventArt.medallion(event) {
                        // Round event medallion (ev_*, art 333-341); older badge art (271/287/293) as fallback
                        Image(uiImage: icon).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                            .frame(width: 60, height: 60)
                    } else {
                        Circle()
                            .fill(LinearGradient(colors: [kind.accent.opacity(0.7), kind.accent], startPoint: .top, endPoint: .bottom))
                            .frame(width: 56, height: 56)
                        Image(systemName: kind.symbolName)
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(.white)
                    }
                }
                .frame(width: 60, height: 60)
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(event.displayTitle)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .font(Theme.font(17, .heavy))
                            .foregroundColor(Theme.ink)
                        Spacer()
                        if finished {
                            Text(L("events.finished"))
                                .font(Theme.font(12, .heavy))
                                .foregroundColor(Theme.red)
                        } else {
                            TimerLabel(until: event.end, font: Theme.font(13, .bold), color: Theme.inkSoft)
                        }
                    }
                    if goal > 0 {
                        KitProgressBar(value: Double(value) / Double(goal), fill: kind.barFill, height: 16, label: "\(value)/\(goal)")
                    } else {
                        Text(L("events.double_info"))
                            .font(Theme.font(12, .bold))
                            .foregroundColor(Theme.inkSoft)
                    }
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.creamGradient))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.gold, lineWidth: 2))
            .overlay(alignment: .topTrailing) {
                Badge(count: events.progress(for: event).seen ? 0 : 1).offset(x: 4, y: -4)
            }
        }
        .buttonStyle(.plain)
    }
}

/// Opens the right event screen by type.
struct EventDetailHost: View {
    let eventId: String
    let onClose: () -> Void
    @ObservedObject private var events = LiveEvents.shared

    var body: some View {
        Group {
            if let e = events.event(id: eventId) ?? raceFallback {
                switch e.kind {
                case .race: RaceView(event: e, onClose: onClose)
                case .puzzleEvent: PuzzleEventView(event: e, onClose: onClose)
                case .stamp: StampView(event: e, onClose: onClose)
                case .pass: PassView(event: e, onClose: onClose)
                case .special: MasterpieceView(event: e, onClose: onClose)
                case .dig: DigEventView(event: e, onClose: onClose)
                case .board: BoardEventView(event: e, onClose: onClose)
                case .merge: MergeEventView(event: e, onClose: onClose)
                case .double, .none: unknown
                }
            } else {
                unknown
            }
        }
        .onAppear {
            if let e = events.event(id: eventId) {
                events.markSeen(e)
                Analytics.screen(e.kind?.screenId ?? "events")
            }
        }
    }

    private var raceFallback: LiveEventDef? {
        guard let r = events.race, r.eventId == eventId else { return nil }
        return LiveEventDef(id: r.eventId, type: LiveEventType.race.rawValue, start: r.joinedAt, end: r.endsAt)
    }

    private var unknown: some View {
        Popup(title: L("events.title"), onClose: onClose) {
            Text(L("events.ended"))
                .font(Theme.bodyFont)
                .foregroundColor(Theme.ink)
                .padding(.bottom, 8)
        }
    }
}

/// Header of an event screen: back, title, timer.
struct EventHeader: View {
    let event: LiveEventDef
    let onClose: () -> Void

    var body: some View {
        let kind = event.kind ?? .race
        VStack(spacing: 6) {
            ScreenHeader(title: event.theme == nil ? kind.title : event.displayTitle, onBack: onClose)
            if event.end > LiveEvents.shared.now {
                TimerLabel(until: event.end, prefix: L("events.ends_in"), font: Theme.font(15, .bold), color: Theme.goldLight)
            } else {
                Text(L("events.finished"))
                    .font(Theme.font(15, .bold))
                    .foregroundColor(Theme.red)
            }
        }
    }
}

/// Reward tiers with their state (reached / claimed / pending) and a "Claim" button for held rewards.
struct EventTiersList: View {
    let event: LiveEventDef
    var track: String = "main"
    @ObservedObject private var events = LiveEvents.shared

    var body: some View {
        let p = events.progress(for: event)
        let value = events.progressValue(for: event)
        let tiers = events.tiers(for: event).filter { $0.track == track }
        let claimable = events.claimableTiers(for: event)
        VStack(spacing: 8) {
            if !claimable.isEmpty {
                PrimaryButton(L("events.claim"), systemImage: "gift.fill", kind: .green, fullWidth: true) {
                    let r = events.claimPending(event)
                    if !r.isEmpty {
                        SoundEngine.shared.play(.coin)
                        AppRouter.shared.showToast(L("common.reward_received"))
                        if r.packs.values.reduce(0, +) > 0 { AppRouter.shared.push(.packOpen) }
                    }
                }
            }
            ForEach(tiers) { tier in
                let reached = value >= tier.threshold
                let claimed = p.claimedTiers.contains(tier.id)
                HStack(spacing: 10) {
                    Text("\(tier.threshold)")
                        .font(Theme.font(15, .heavy))
                        .foregroundColor(reached ? .white : Theme.ink)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(reached ? Theme.green : Theme.creamDark))
                    RewardRow(reward: tier.reward, iconSize: 16)
                    Spacer()
                    Image(systemName: claimed || (reached && !p.pendingTiers.contains(tier.id)) ? "checkmark.circle.fill"
                                      : (reached ? "gift.fill" : "lock.fill"))
                        .foregroundColor(reached ? Theme.green : Theme.inkSoft)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 12).fill(Theme.cream.opacity(reached ? 1 : 0.7)))
            }
        }
        // Winter Tale: the reward list sits on the fireplace scene (art 279).
        .padding(EventArt.rewardPanel(event) != nil ? 8 : 0)
        .background(WinterRewardPanelBackground(event: event))
    }
}

extension LiveEventType {
    /// Progress bar fill art closest to the event accent.
    var barFill: KitBarFill {
        switch self {
        case .race, .special: return .gold
        case .dig, .merge, .board: return .green
        default: return .purple
        }
    }
}

// MARK: - Winter Tale art (Gemini 270-284)

/// Banner / badge / screen background of themed events: the Winter Tale art when
/// `event.theme == EventCalendar.winterTheme`, nil (default look) otherwise or when the art is missing.
enum EventArt {
    static func isWinter(_ e: LiveEventDef) -> Bool { e.theme == EventCalendar.winterTheme }
    static func isValentine(_ e: LiveEventDef) -> Bool { e.theme == BoardRules.valentineTheme }
    static func isSpring(_ e: LiveEventDef) -> Bool { e.theme == MergeRules.springTheme }

    /// First of `names` that exists in UIArt.
    private static func first(_ names: [String]) -> String? { names.first { UIKitArt.has($0) } }

    static func bannerName(_ e: LiveEventDef) -> String? {
        if isWinter(e) { return first(["banner_winter_tale"]) }
        switch e.kind {
        case .dig: return first(["banner_dig"])
        case .board: return first(isValentine(e) ? ["banner_valentine", "banner_board"] : ["banner_board"])
        case .merge: return first(["banner_merge"])
        default: return nil
        }
    }

    /// Round badge (events list, home side buttons): winter (art 271), dig (287), board (293), merge (301).
    static func iconName(_ e: LiveEventDef) -> String? {
        if isWinter(e) { return first(["icon_event_winter"]) }
        switch e.kind {
        case .dig: return first(["icon_event_dig"])
        case .board: return first(["icon_event_board"])
        case .merge: return first(["icon_event_merge"])
        default: return nil
        }
    }

    /// Round gold-rimmed medallion (art 333-341: ev_*) for the Events tab and the home event slot; falls back
    /// to the older badge art (iconName), nil when neither exists.
    static func medallionName(_ e: LiveEventDef) -> String? {
        if isWinter(e) { return first(["ev_winter"]) ?? iconName(e) }
        if isValentine(e) { return first(["ev_valentine", "ev_board"]) ?? iconName(e) }
        return medallionName(e.kind) ?? iconName(e)
    }

    static func medallionName(_ kind: LiveEventType?) -> String? {
        switch kind {
        case .race: return first(["ev_race"])
        case .dig: return first(["ev_dig"])
        case .board: return first(["ev_board"])
        case .merge: return first(["ev_merge"])
        case .pass: return first(["ev_pass"])
        case .puzzleEvent, .special, .double, .stamp: return first(["ev_album"])
        case .none: return nil
        }
    }

    static func medallion(_ e: LiveEventDef) -> UIImage? { medallionName(e).flatMap { UIKitArt.image($0) } }

    static func backgroundName(_ e: LiveEventDef) -> String? {
        if isWinter(e) { return first(["bg_event_winter"]) }
        switch e.kind {
        case .race: return first(["bg_race"])
        case .dig: return first(["bg_event_dig"])
        case .board: return first(["bg_event_board"])
        case .merge: return first(["bg_event_merge"])
        default: return nil
        }
    }

    static func banner(_ e: LiveEventDef) -> UIImage? { bannerName(e).flatMap { UIKitArt.image($0) } }
    static func icon(_ e: LiveEventDef) -> UIImage? { iconName(e).flatMap { UIKitArt.image($0) } }
    static func background(_ e: LiveEventDef) -> UIImage? { backgroundName(e).flatMap { UIKitArt.image($0) } }
    /// Scene behind reward panels: the winter fireplace, the Valentine card background (art 297) or the
    /// spring garden (art 308: merge event and the March events).
    static func rewardPanel(_ e: LiveEventDef) -> UIImage? {
        if isWinter(e) { return UIKitArt.image("card_bg_winter_fireplace") }
        if isValentine(e) { return UIKitArt.image("card_bg_valentine") }
        if isSpring(e) { return UIKitArt.image("card_bg_spring") }
        return nil
    }

    // MARK: Event tokens (art 312: token_<family>_1 single, _2 pouch, _3 chest)

    /// Token family of an event: winter pass / stamp -> snow, dig brushes -> brush, board rolls -> dice,
    /// merge gears -> gear. Nil for events whose tokens keep the generic look.
    static func tokenFamily(_ e: LiveEventDef?) -> String? {
        guard let e else { return nil }
        switch e.kind {
        case .dig: return "brush"
        case .board: return "dice"
        case .merge: return "gear"
        default: return isWinter(e) ? "snow" : nil
        }
    }

    /// "token_gear_2" etc. when the art exists (`amount` 1 = single, 2 = pouch, 3 = chest).
    static func tokenName(_ e: LiveEventDef?, amount: Int = 1) -> String? {
        guard let family = tokenFamily(e) else { return nil }
        let k = min(3, max(1, amount))
        return first(["token_\(family)_\(k)", "token_\(family)_1"])
    }

    /// Pouch for a small gem pack, chest for a big one (15+ tokens).
    static func packTokenAmount(_ size: Int) -> Int { size >= 15 ? 3 : 2 }

    /// Pass tokens: the running pass (winter pass -> snowflake tokens), else any winter event.
    @MainActor static var passTokenEvent: LiveEventDef? {
        let events = LiveEvents.shared
        return events.activePass ?? events.activeEvents.first { isWinter($0) }
    }
}

/// Wide banner of a dig / board event (banner_dig / banner_board / banner_valentine) with the title in its
/// calm left third; nothing when the art is missing.
struct EventThemeBanner: View {
    let event: LiveEventDef
    /// Title drawn over the art's calm left third; nil shows the art alone (event screens whose
    /// header already names the event).
    var title: String? = nil

    var body: some View {
        if let ui = EventArt.banner(event) {
            Image(uiImage: ui).resizable().interpolation(.medium).aspectRatio(3, contentMode: .fit)
                .overlay(alignment: .leading) {
                    if let title {
                        GeometryReader { geo in
                            Text(title)
                                .font(Theme.display(20))
                                .foregroundColor(.white)
                                .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
                                // Long titles (de "Frühling · Restauratoren-Werkstatt") take a 3rd line and shrink
                                // further instead of ending in "…".
                                .lineLimit(3)
                                .minimumScaleFactor(0.4)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 4)
                                .frame(width: geo.size.width * 0.36, height: geo.size.height)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.gold, lineWidth: 2))
                .shadow(color: .black.opacity(0.3), radius: 4, y: 3)
                .accessibilityHidden(true)
        }
    }
}

/// Wide "Winter Tale" banner (1050x350): the title sits in its calm left third.
struct WinterTaleBanner: View {
    let event: LiveEventDef

    var body: some View {
        if let ui = EventArt.banner(event) {
            Image(uiImage: ui).resizable().interpolation(.medium).aspectRatio(3, contentMode: .fit)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Text(CoreLocale.text("event.winter_tale.title", fallback: "Winter Tale"))
                            .font(Theme.heading(24))
                            .foregroundColor(.white)
                            .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
                            // Long titles (de "Frühling · Restauratoren-Werkstatt") take a 3rd line and shrink
                            // further instead of ending in "…".
                            .lineLimit(3)
                            .minimumScaleFactor(0.4)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 4)
                            .frame(width: geo.size.width * 0.36, height: geo.size.height)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.gold, lineWidth: 2))
                .shadow(color: .black.opacity(0.3), radius: 4, y: 3)
                .accessibilityHidden(true)
        }
    }
}

/// Full-screen background of an event screen: bg_event_winter for winter events, the museum otherwise.
struct EventBackground: View {
    let event: LiveEventDef

    var body: some View {
        if let bg = EventArt.background(event) {
            ZStack {
                Theme.background
                GeometryReader { geo in
                    Image(uiImage: bg).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                }
                // keep the light text readable over the snowy scene (its calm centre stays visible)
                LinearGradient(colors: [Color.black.opacity(0.5), Color.black.opacity(0.15), Color.black.opacity(0.55)],
                               startPoint: .top, endPoint: .bottom)
            }
            .ignoresSafeArea()
        } else {
            MuseumBackground()
        }
    }
}

/// Rounded scene (card_bg_winter_fireplace) behind a reward panel of a winter event; nothing otherwise.
struct WinterRewardPanelBackground: View {
    let event: LiveEventDef
    var cornerRadius: CGFloat = 16

    var body: some View {
        if let bg = EventArt.rewardPanel(event) {
            GeometryReader { geo in
                Image(uiImage: bg).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .overlay(Color.black.opacity(0.35))
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }
}

extension View {
    /// Event screen background (winter art for winter-themed events, else the museum).
    func eventBackground(_ event: LiveEventDef) -> some View {
        background(EventBackground(event: event))
            .onAppear { if EventArt.isWinter(event) { SoundEngine.shared.playEventMusic(theme: "winter") } }
            .onDisappear { if EventArt.isWinter(event) { SoundEngine.shared.playEventMusic(theme: nil) } }
    }
}
