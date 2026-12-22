//
//  EventCalendarView.swift
//  UI
//
//  Events tab: Gantt-style calendar of running and upcoming events. The left column (medallion, name,
//  "in 21h 18m" / "running") stays pinned; the day axis with the event bars scrolls sideways.
//  Every row has the same height in both parts, so they line up.
//

import SwiftUI

struct EventCalendarView: View {
    /// Running events first (soonest-ending), then the upcoming ones (soonest-starting).
    let events: [LiveEventDef]
    @ObservedObject private var live = LiveEvents.shared
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// Days shown on the axis, starting today.
    static let days = 21
    static let rowHeight: CGFloat = 56
    static let headerHeight: CGFloat = 38

    private var isWide: Bool { sizeClass == .regular }
    private var leftWidth: CGFloat { isWide ? 200 : 150 }
    private var dayWidth: CGFloat { isWide ? 48 : 32 }

    var body: some View {
        let now = live.now
        let cal = Calendar.current
        let origin = cal.startOfDay(for: now)
        let totalWidth = dayWidth * CGFloat(Self.days)

        HStack(alignment: .top, spacing: 0) {
            // Pinned column
            VStack(spacing: 0) {
                Color.clear.frame(height: Self.headerHeight)
                ForEach(Array(events.enumerated()), id: \.element.id) { idx, e in
                    EventCalendarNameCell(event: e, now: now)
                        .frame(width: leftWidth, height: Self.rowHeight)
                        .background(rowTint(idx))
                }
            }
            .frame(width: leftWidth)
            .overlay(alignment: .trailing) {
                Rectangle().fill(Theme.goldDark.opacity(0.55)).frame(width: 1.5)
            }

            // Scrolling timeline
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(spacing: 0) {
                    dayHeader(origin: origin, cal: cal)
                        .frame(width: totalWidth, height: Self.headerHeight)
                    ForEach(Array(events.enumerated()), id: \.element.id) { idx, e in
                        bar(for: e, origin: origin, now: now, totalWidth: totalWidth)
                            .frame(width: totalWidth, height: Self.rowHeight, alignment: .leading)
                            .background(rowTint(idx))
                    }
                }
                .background(alignment: .leading) { weekendShading(origin: origin, cal: cal) }
                .overlay(alignment: .topLeading) {
                    todayMarker(x: xPos(now, origin: origin, totalWidth: totalWidth),
                                height: Self.headerHeight + Self.rowHeight * CGFloat(events.count))
                }
                .clipped()
            }
            // Round 14: the axis fades out at its trailing edge, so it is clear that it swipes sideways.
            .mask(
                LinearGradient(stops: [.init(color: .black, location: 0),
                                       .init(color: .black, location: 0.84),
                                       .init(color: .black.opacity(0.12), location: 1)],
                               startPoint: .leading, endPoint: .trailing)
            )
        }
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.creamGradient))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 3))
        .shadow(color: .black.opacity(0.35), radius: 5, y: 3)
    }

    // MARK: Pieces

    private func rowTint(_ idx: Int) -> Color {
        idx % 2 == 0 ? Color.clear : Theme.creamDark.opacity(0.45)
    }

    /// X of a date on the axis, clamped to the visible range.
    private func xPos(_ date: Date, origin: Date, totalWidth: CGFloat) -> CGFloat {
        let x = CGFloat(date.timeIntervalSince(origin) / 86_400) * dayWidth
        return min(max(0, x), totalWidth)
    }

    private func dayDates(origin: Date, cal: Calendar) -> [Date] {
        (0..<Self.days).map { cal.date(byAdding: .day, value: $0, to: origin) ?? origin.addingTimeInterval(Double($0) * 86_400) }
    }

    private func dayHeader(origin: Date, cal: Calendar) -> some View {
        let fmt = DateFormatter()
        fmt.locale = Loc.locale
        fmt.setLocalizedDateFormatFromTemplate("EEE")
        let narrow = DateFormatter()
        narrow.locale = Loc.locale
        narrow.setLocalizedDateFormatFromTemplate("EEEEE")
        let dates = dayDates(origin: origin, cal: cal)
        return HStack(spacing: 0) {
            ForEach(0..<dates.count, id: \.self) { i in
                let d = dates[i]
                let today = i == 0
                VStack(spacing: 0) {
                    Text("\(cal.component(.day, from: d))")
                        .font(Theme.display(14))
                        .foregroundColor(today ? .white : Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    // Round 11: no shrinking to 7 pt; the one-letter weekday ("Пн" -> "П") when "EEE" is too wide.
                    ViewThatFits(in: .horizontal) {
                        Text(fmt.string(from: d)).fixedSize()
                        Text(narrow.string(from: d)).lineLimit(1).minimumScaleFactor(0.9)
                    }
                    .font(Theme.font(12, .bold))
                    .foregroundColor(today ? .white : Theme.inkSoft)
                }
                .padding(.vertical, 2)
                .frame(width: dayWidth - 4)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(today ? Theme.red : Color.clear)
                )
                .frame(width: dayWidth, height: Self.headerHeight)
                .overlay(alignment: .leading) {
                    Rectangle().fill(Theme.goldDark.opacity(0.18)).frame(width: 1)
                }
            }
        }
        .background(Theme.goldLight.opacity(0.35))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.goldDark.opacity(0.45)).frame(height: 1)
        }
    }

    private func weekendShading(origin: Date, cal: Calendar) -> some View {
        let dates = dayDates(origin: origin, cal: cal)
        return HStack(spacing: 0) {
            ForEach(0..<dates.count, id: \.self) { i in
                Rectangle()
                    .fill(cal.isDateInWeekend(dates[i]) ? Theme.goldLight.opacity(0.3) : Color.clear)
                    .frame(width: dayWidth)
                    .overlay(alignment: .leading) {
                        Rectangle().fill(Theme.goldDark.opacity(0.12)).frame(width: 1)
                    }
            }
        }
    }

    private func todayMarker(x: CGFloat, height: CGFloat) -> some View {
        Rectangle()
            .fill(Theme.red)
            .frame(width: 2, height: height)
            .overlay(alignment: .top) {
                Circle().fill(Theme.red).frame(width: 8, height: 8).offset(y: Self.headerHeight - 4)
            }
            .offset(x: x - 1)
            .allowsHitTesting(false)
    }

    private func bar(for e: LiveEventDef, origin: Date, now: Date, totalWidth: CGFloat) -> some View {
        let kind = e.kind ?? .race
        let running = e.isActive(at: now)
        let x0 = xPos(e.start, origin: origin, totalWidth: totalWidth)
        let x1 = xPos(e.end, origin: origin, totalWidth: totalWidth)
        let width = max(dayWidth * 0.6, x1 - x0)
        let x = min(x0, totalWidth - width)
        let barHeight = Self.rowHeight - 18
        return Button { EventCalendarView.open(e, now: now) } label: {
            HStack(spacing: 4) {
                EventCalendarMedallion(event: e, size: barHeight - 4)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 2)
            .frame(width: width, height: barHeight)
            .background(
                RoundedRectangle(cornerRadius: barHeight / 2, style: .continuous)
                    .fill(LinearGradient(colors: [kind.accent.opacity(0.75), kind.accent], startPoint: .top, endPoint: .bottom))
            )
            .overlay(
                RoundedRectangle(cornerRadius: barHeight / 2, style: .continuous)
                    .strokeBorder(running ? Theme.goldLight : Color.white.opacity(0.6), lineWidth: running ? 2 : 1)
            )
            .opacity(running ? 1 : 0.7)
            .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
        }
        .buttonStyle(TodayPressStyle())
        .offset(x: x)
        .accessibilityLabel(Text(e.displayTitle))
    }

    // MARK: Tap

    /// Running event: opens it like the cards do; upcoming: a toast with the time until it starts.
    @MainActor static func open(_ e: LiveEventDef, now: Date) {
        if e.isActive(at: now) {
            e.openFromEventsTab()
        } else {
            SoundEngine.shared.play(.click)
            let left = Int(e.start.timeIntervalSince(now).rounded(.up))
            AppRouter.shared.showToast(LF("events.starts_toast", e.displayTitle, TimeFormat.short(left)))
        }
    }
}

/// Medallion art of an event (same as the Events tab cards), SF symbol on the kind colour as fallback.
struct EventCalendarMedallion: View {
    let event: LiveEventDef
    let size: CGFloat

    var body: some View {
        let kind = event.kind ?? .race
        ZStack {
            if let icon = EventArt.medallion(event) {
                Image(uiImage: icon).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
            } else {
                Circle().fill(LinearGradient(colors: [kind.accent.opacity(0.7), kind.accent], startPoint: .top, endPoint: .bottom))
                PaintedGlyph(systemName: kind.symbolName, art: kind.symbolName == "square.grid.3x3.fill" ? "ev_double" : nil)
                    .font(.system(size: size * 0.45, weight: .bold))
                    .foregroundColor(.white)
            }
        }
        .frame(width: size, height: size)
        // The event's own medallion; the season (winter) only adds its small accent.
        .overlay(alignment: .bottomTrailing) {
            EventThemeAccent(event: event, size: size * 0.44).offset(x: size * 0.1, y: size * 0.08)
        }
    }
}

/// Pinned cell: medallion, name (2 lines max, shrinks instead of "…"), time until start or "running".
struct EventCalendarNameCell: View {
    let event: LiveEventDef
    let now: Date

    var body: some View {
        let running = event.isActive(at: now)
        Button { EventCalendarView.open(event, now: now) } label: {
            HStack(spacing: 6) {
                EventCalendarMedallion(event: event, size: 32)
                    .saturation(running ? 1 : 0.6)
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                    .overlay(alignment: .bottomTrailing) {
                        if !running && UIKitArt.has("ui_badge_lock") {
                            KitImage(name: "ui_badge_lock").frame(width: 14, height: 14).offset(x: 3, y: 3)
                        }
                    }
                VStack(alignment: .leading, spacing: 2) {
                    // One size for every row: the season is on the medallion, so only the event name is shown.
                    Text(event.shortTitle)
                        .font(Theme.font(13, .heavy))
                        .foregroundColor(Theme.ink)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                        .minimumScaleFactor(0.92)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(running ? L("events.running")
                                 : L("events.starts_in") + " " + TimeFormat.compact(Int(event.start.timeIntervalSince(now))))
                        .font(Theme.font(12, .heavy))
                        .foregroundColor(running ? Theme.greenDark : Theme.inkSoft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.9)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(TodayPressStyle())
        .accessibilityElement(children: .combine)
    }
}
