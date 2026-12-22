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
    @State private var page = 0

    /// Running events after the hero, per page of the 2x2 grid.
    private let perPage = 4

    var body: some View {
        let active = events.activeEvents
        let finishedRace = finishedRaceEvent(active: active)
        // Hero: the first running event with a wide banner of its own (round 14: the winter theme no longer
        // lends its banner to every event), else the first running one.
        let hero = EventArt.hero(of: active)
        let rest = active.filter { $0.id != hero?.id }
        let tiles: [EventTileItem] = (finishedRace.map { [EventTileItem(event: $0, finished: true)] } ?? [])
            + rest.map { EventTileItem(event: $0, finished: false) }
        let pages = max(1, Int(ceil(Double(tiles.count) / Double(perPage))))
        // Calendar rows: running events (soonest-ending) then the upcoming ones (soonest-starting) of the axis.
        let upcoming = events.upcomingEvents(withinDays: Double(EventCalendarView.days)).filter { $0.start > events.now }
            .sorted { $0.start < $1.start }
        let calendarRows = active + upcoming
        // One pulse per screen: the "Play" of the first event the player has not opened yet.
        let pulseID = (([hero].compactMap { $0 }) + rest).first(where: { !events.progress(for: $0).seen })?.id

        VStack(spacing: 10) {
            HStack(spacing: 8) {
                if UIKitArt.has("med_events") {
                    KitImage(name: "med_events").frame(width: 38, height: 38)
                        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                }
                Text(L("events.title"))
                    .font(Theme.heading(26))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(Theme.textOnDark)
                    .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
                Spacer(minLength: 0)
            }

            EvFitOrScroll {
                VStack(spacing: 12) {
                    if events.rewardsBlocked {
                        HStack(spacing: 8) {
                            SymbolArt("clock.badge.exclamationmark", art: "ui_badge_clock", size: 16, color: Theme.red)
                            Text(L("events.clock_warning"))
                                .font(Theme.font(13, .bold))
                                .foregroundColor(Theme.red)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.cream))
                    }

                    if let hero {
                        EventHeroCard(event: hero, pulse: hero.id == pulseID)
                    }

                    if active.isEmpty && events.race == nil {
                        emptyState
                    }

                    if !tiles.isEmpty {
                        let p = min(page, pages - 1)
                        let slice = Array(tiles.dropFirst(p * perPage).prefix(perPage))
                        // Two per row; an odd last tile spans the full width (no empty half), all tiles one height.
                        VStack(spacing: 12) {
                            ForEach(0..<((slice.count + 1) / 2), id: \.self) { r in
                                let pair = Array(slice.dropFirst(r * 2).prefix(2))
                                HStack(spacing: 12) {
                                    ForEach(pair) { item in
                                        EventTile(event: item.event, finished: item.finished,
                                                  wide: pair.count == 1, height: EventTile.fixedHeight,
                                                  pulse: !item.finished && item.event.id == pulseID)
                                    }
                                }
                            }
                        }
                        .id(p)
                        .transition(.opacity)
                        .evPagerSwipe(page: $page, count: pages)
                        EvPagerBar(page: $page, count: pages)
                    }

                    if !calendarRows.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                if UIKitArt.has("ev_upcoming") {
                                    KitImage(name: "ev_upcoming").frame(width: 26, height: 26)
                                }
                                Text(L("events.calendar"))
                                    .font(Theme.heading(17))
                                    .foregroundColor(Theme.textOnDark)
                                    .shadow(color: .black.opacity(0.6), radius: 1, y: 1)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                            }
                            // Pinned names on the left, the day axis with the bars swipes sideways.
                            EventCalendarView(events: calendarRows)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.bottom, 8)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // Review r10: a painted hall behind the tab like Shop / Collections (was the flat damask).
        .background(SceneTabBackground(scene: "hall_baroque_restored"))
        .onChange(of: pages) { n in if page >= n { page = max(0, n - 1) } }
    }

    /// A finished race still waiting for its reward, once its event is no longer listed as running.
    private func finishedRaceEvent(active: [LiveEventDef]) -> LiveEventDef? {
        guard let race = events.race, race.finalPlace != nil, !race.rewardClaimed,
              !active.contains(where: { $0.id == race.eventId }) else { return nil }
        return events.event(id: race.eventId)
            ?? LiveEventDef(id: race.eventId, type: LiveEventType.race.rawValue, start: race.joinedAt, end: race.endsAt)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            if UIKitArt.has("ev_upcoming") {
                KitImage(name: "ev_upcoming").frame(width: 110, height: 110)
                    .shadow(color: .black.opacity(0.35), radius: 4, y: 3)
            } else {
                PaintedGlyph(systemName: "calendar.badge.clock")
                    .font(.system(size: 44, weight: .bold))
                    .foregroundColor(Theme.gold)
            }
            Text(L("events.none"))
                .font(Theme.bodyFont)
                .foregroundColor(Theme.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .creamPanel()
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
                EventArt.openDoublePacks()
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
                        PaintedGlyph(systemName: kind.symbolName, art: kind.symbolName == "square.grid.3x3.fill" ? "ev_double" : nil)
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
                            TimerLabel(until: LiveEvents.shared.displayEnd(event), font: Theme.font(13, .bold), color: Theme.inkSoft)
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
                Badge(count: events.progress(for: event).seen ? 0 : 1).padding(7)
            }
        }
        .buttonStyle(TodayPressStyle())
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
/// Round 14: the title takes one line whenever it can ("Зимний · Сезонная дорожка" on iPhone SE): 24 pt, then
/// 22 / 20 / 18 pt, and only a title too long even for 18 pt wraps to two lines as before. `wallet` adds the
/// page's coin and gem counters next to the timer (the season pass: claimed rewards fly into them).
struct EventHeader: View {
    let event: LiveEventDef
    let onClose: () -> Void
    var wallet: ClaimFX? = nil

    var body: some View {
        let kind = event.kind ?? .race
        let title = event.theme == nil ? kind.title : event.displayTitle
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                IconButton("chevron.backward", size: 40, action: onClose)
                ViewThatFits(in: .horizontal) {
                    oneLine(title, 24)
                    oneLine(title, 22)
                    oneLine(title, 20)
                    oneLine(title, 18)
                    Text(title)
                        .font(Theme.heading(22))
                        .lineLimit(2)
                        .minimumScaleFactor(0.65)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundColor(Theme.textOnDark)
                .shadow(color: .black.opacity(0.75), radius: 2, y: 1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.top, 6)
            if let wallet {
                // Timer on the left, wallet on the right; a locale too long for one row stacks them.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        timer.fixedSize()
                        Spacer(minLength: 8)
                        ClaimWallet(fx: wallet, size: 13)
                    }
                    VStack(spacing: 4) {
                        timer
                        ClaimWallet(fx: wallet, size: 13)
                    }
                }
                .padding(.horizontal, 16)
            } else {
                timer
            }
        }
    }

    private func oneLine(_ title: String, _ size: CGFloat) -> some View {
        Text(title)
            .font(Theme.heading(size))
            .lineLimit(1)
            .fixedSize()
    }

    @ViewBuilder private var timer: some View {
        if event.end > LiveEvents.shared.now {
            TimerLabel(until: LiveEvents.shared.displayEnd(event), prefix: L("events.ends_in"), font: Theme.font(15, .bold), color: Theme.goldLight)
        } else {
            Text(L("events.finished"))
                .font(Theme.font(15, .bold))
                .foregroundColor(Theme.red)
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
                        // Round 14: a tap or a hold says what the reward is.
                        .rewardTip(bundle: tier.reward)
                    Spacer()
                    PaintedGlyph(systemName: claimed || (reached && !p.pendingTiers.contains(tier.id)) ? "checkmark.circle.fill"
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

/// Banner / badge / screen background of events. Round 14 (item 10): every event shows the art of its own
/// kind (ev_race, ev_pass, ev_double, ev_merge, banner_merge...); the Winter Tale theme only adds a small
/// painted accent (`themeAccentName`: the wreath) and, on the hero card of an event with no banner of its
/// own, the winter scene as the backdrop behind the event's own medallion (`themeBackdropName`). Before, the
/// theme replaced the banner and the medallion of every event, so the whole tab showed one picture.
enum EventArt {
    static func isWinter(_ e: LiveEventDef) -> Bool { e.theme == EventCalendar.winterTheme }
    static func isValentine(_ e: LiveEventDef) -> Bool { e.theme == BoardRules.valentineTheme }
    static func isSpring(_ e: LiveEventDef) -> Bool { e.theme == MergeRules.springTheme }

    /// First of `names` that exists in UIArt.
    private static func first(_ names: [String]) -> String? { names.first { UIKitArt.has($0) } }

    /// Candidate banner art of the event's own kind, best first (pure: no file lookups).
    static func bannerCandidates(_ e: LiveEventDef) -> [String] {
        switch e.kind {
        case .dig: return ["banner_dig"]
        case .board: return isValentine(e) ? ["banner_valentine", "banner_board"] : ["banner_board"]
        case .merge: return ["banner_merge"]
        // Review 11: painted stamps banner when it ships (else the tile draws the mini stamp album).
        case .stamp: return ["banner_stamps"]
        default: return []
        }
    }

    /// The wide banner of the event's own kind; nil when the kind has none (the theme never lends one).
    static func bannerName(_ e: LiveEventDef) -> String? { first(bannerCandidates(e)) }

    /// Round badge (events list, home side buttons): dig (287), board (293), merge (301); the winter badge
    /// (271) only for winter events whose kind has no badge of its own.
    static func iconName(_ e: LiveEventDef) -> String? {
        let own: String?
        switch e.kind {
        case .dig: own = first(["icon_event_dig"])
        case .board: own = first(["icon_event_board"])
        case .merge: own = first(["icon_event_merge"])
        default: own = nil
        }
        return own ?? (isWinter(e) ? first(["icon_event_winter"]) : nil)
    }

    /// Candidate medallions of an event, best first (pure): the kind's own art, then the Valentine board's
    /// heart, and the theme medallion (ev_winter) only as the last resort.
    static func medallionCandidates(_ e: LiveEventDef) -> [String] {
        var names: [String] = []
        if isValentine(e) && e.kind == .board { names.append("ev_valentine") }
        names += medallionCandidates(e.kind)
        if isValentine(e) && e.kind != .board { names.append("ev_valentine") }
        if isWinter(e) { names.append("ev_winter") }
        return names
    }

    static func medallionCandidates(_ kind: LiveEventType?) -> [String] {
        switch kind {
        case .race: return ["ev_race"]
        case .dig: return ["ev_dig"]
        case .board: return ["ev_board"]
        case .merge: return ["ev_merge"]
        case .pass: return ["ev_pass"]
        // "Double cards" has its own picture (two gold cards); the album medallion is its fallback.
        case .double: return ["ev_double", "ev_album"]
        case .puzzleEvent, .special, .stamp: return ["ev_album"]
        case .none: return []
        }
    }

    /// Round gold-rimmed medallion (art 333-341: ev_*) for the Events tab and the home event slot; falls back
    /// to the older badge art (iconName), nil when neither exists.
    static func medallionName(_ e: LiveEventDef) -> String? {
        first(medallionCandidates(e)) ?? iconName(e)
    }

    static func medallionName(_ kind: LiveEventType?) -> String? { first(medallionCandidates(kind)) }

    /// Candidate theme accents (pure): a small painted detail drawn over the event's own medallion / banner.
    static func themeAccentCandidates(_ e: LiveEventDef) -> [String] {
        isWinter(e) ? ["winter_wreath", "winter_bell", "ui_badge_bow"] : []
    }

    static func themeAccentName(_ e: LiveEventDef) -> String? { first(themeAccentCandidates(e)) }

    /// The theme's wide scene: the backdrop of the hero card of a themed event with no banner of its own
    /// (its own medallion is drawn on top).
    static func themeBackdropName(_ e: LiveEventDef) -> String? {
        if isWinter(e) { return first(["banner_winter_tale"]) }
        // Any other theme sent by Remote Config ("lunar", "vernissage"): its painted scene `banner_<theme>`.
        return e.theme.flatMap { safeThemeArt("banner_", $0) }
    }

    /// `prefix + theme` when the theme is a plain word and that art is bundled.
    static func safeThemeArt(_ prefix: String, _ theme: String) -> String? {
        guard !theme.isEmpty, theme.count <= 24, theme.allSatisfy({ $0.isLetter || $0 == "_" }) else { return nil }
        return first([prefix + theme])
    }

    /// The hero of the Events tab: the first running event with a banner of its own, else the first one.
    static func hero(of active: [LiveEventDef]) -> LiveEventDef? {
        active.first(where: { bannerName($0) != nil }) ?? active.first
    }

    /// "Double cards" has no screen of its own: say what doubles and open the shop on the packs tab.
    @MainActor static func openDoublePacks() {
        AppRouter.shared.showToast(L("events.double_info"))
        AppRouter.shared.openShop(source: doublePacksSource)
    }

    /// Shop source of the "Double cards" jump (`ShopTab.initial` opens the packs tab for it).
    static let doublePacksSource = "events_double_packs"

    static func medallion(_ e: LiveEventDef) -> UIImage? { medallionName(e).flatMap { UIKitArt.image($0) } }

    static func backgroundName(_ e: LiveEventDef) -> String? {
        if isWinter(e) { return first(["bg_event_winter"]) }
        if let t = e.theme, let own = safeThemeArt("bg_event_", t) { return own }
        switch e.kind {
        case .race: return first(["bg_race"])
        case .dig: return first(["bg_event_dig"])
        case .board: return first(["bg_event_board"])
        case .merge: return first(["bg_event_merge"])
        // Review r10: the season pass got the flat damask; the clock room (a season, time) instead.
        case .pass: return first(["hall_clock_room_restored"])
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
                // Build 103 (winter board: the backdrop jumped once ~0.5 s after opening): the art was sized to this
                // view's own frame, which settles a beat after the overlay appears (safe-area extension of a
                // background under the opening transition), so the aspect-filled picture rescaled and moved.
                // Like `MuseumBackground`, it is now laid out at the full screen size and pinned to the screen,
                // so the first frame is the final one whatever the host frame does.
                GeometryReader { geo in
                    let screen = Self.screenSize ?? geo.size
                    let f = geo.frame(in: .global)
                    Image(uiImage: bg).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
                        .frame(width: screen.width, height: screen.height)
                        .clipped()
                        .position(x: screen.width / 2 - f.minX, y: screen.height / 2 - f.minY)
                }
                .clipped()
                // keep the light text readable over the snowy scene (its calm centre stays visible)
                LinearGradient(colors: [Color.black.opacity(0.5), Color.black.opacity(0.15), Color.black.opacity(0.55)],
                               startPoint: .top, endPoint: .bottom)
            }
            .ignoresSafeArea()
        } else {
            MuseumBackground()
        }
    }

    /// Size of the screen the app runs on (nil without a window scene).
    private static var screenSize: CGSize? {
        let size = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.screen.bounds.size
        guard let size, size.width > 0, size.height > 0 else { return nil }
        return size
    }
}

/// A painted scene (UIArt bg_* / hall_*) dimmed a little more than `MuseumBackground`, so cream titles and
/// labels drawn straight on it stay readable on the brighter hall paintings (review r10: flat black tabs).
struct SceneTabBackground: View {
    let scene: String

    var body: some View {
        ZStack {
            MuseumBackground(scene: scene)
            LinearGradient(colors: [Color.black.opacity(0.35), Color.black.opacity(0.2), Color.black.opacity(0.4)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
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
