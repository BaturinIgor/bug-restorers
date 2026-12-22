//
//  EventCalendar.swift
//  GameCore
//
//  Rolling event calendar. Remote Config `events_schedule` is the source of truth, but the bundled
//  calendar starts 2027-02-01 and a fetch can fail, which leaves weeks with no event at all.
//  `EventCalendar.merged(rc:now:)` fills every ISO week (Monday 00:00 UTC .. next Monday) around `now`
//  with a deterministic rotation built only from types LiveEvents understands:
//    • 1 main event for the whole week: pass -> puzzle_event -> pass -> stamp -> pass -> special (-> repeat):
//      a pass every 2nd week, so a free player always has one within 7 days,
//    • a short weekday race (Tue 10:00 .. Thu 22:00 UTC, id suffix "_mid"),
//    • a weekend race (Sat 10:00 .. Sun 22:00 UTC, id suffix "_wknd"),
//    • "double" cards on Fri..Sun every other week.
//  RC entries always win: a generated main event is dropped when an RC non-race event overlaps it,
//  a generated race when an RC race overlaps it, generated "double" when an RC "double" overlaps it.
//  So when RC has nothing active / upcoming, the rotation keeps one main event and the weekend race
//  running; when RC covers a week, RC events are shown as before.
//  Holiday override: events touching Dec 15 .. Jan 11 use winter ids ("winter_…"), the "winter" theme
//  param and the title key `event.theme.winter` (same types, same rules).
//  Seasonal main events after winter (docs/12 part 12 Б/В), 2 weeks each instead of the rotation:
//    • "Storeroom Secrets" (`dig`) from the first Monday on/after Jan 12 (the first week not touching winter),
//    • "Museum Walk" dice board (`board`) the 2 weeks after it (Jan 26..Feb 1 -> Feb 9..15): Valentine edition
//      (theme "valentine", Valentine ladybug grand prize), as it always overlaps Feb 1..14,
//    • "Restorer's Workshop" merge event (`merge`, theme "spring", spring caterpillar grand prize) the 2 weeks
//      after the board (2027: Feb 15 .. Mar 1).
//  Spring: rotation main events of weeks touching March (Mar 1 .. Mar 31) carry the "spring" theme
//  (title key `event.theme.spring`, card_bg_spring reward panel); same types, same rules.
//  Races and double cards keep running in those weeks; RC passes / puzzles etc. do not replace them (own slot).
//  Year-round (review round 8): from 1 week after the seasonal merge until the next seasonal dig, the mini-games
//  run beside the main rotation in their own slot: dig -> board -> merge, 9 days each (every type returns every
//  27 days, ~4 weeks), starting / ending at 12:00 UTC so they never end together with the weekly main event.
//  These editions are neutral (no Valentine / spring theme; winter only when they touch Dec 15 .. Jan 11) and
//  are paced for 9 days (fewer floors / laps, more tokens per win). See EventCalendarFix.swift.
//

import Foundation

enum EventCalendar {
    /// Seconds in a week.
    static let week: TimeInterval = 7 * 86_400
    /// Weeks generated before / after the week of `now` (so "upcoming within 7 days" is always filled).
    static let weeksBack = 1
    static let weeksAhead = 2
    /// Main-event rotation (LiveEventType raw values): a pass every other week (F2P pass reachability).
    static let mainRotation: [LiveEventType] = [.pass, .puzzleEvent, .pass, .stamp, .pass, .special]
    /// Theme key of the holiday override.
    static let winterTheme = "winter"
    static let winterTitleKey = "event.theme.winter"
    /// Winter Tale grand prizes (skins.json, never sold): the winter pass's last free step and the
    /// "done" reward of winter puzzle / stamp events.
    static let winterPassSkin = "leg_snowflake_ant"
    static let winterEventSkin = "leg_gingerbread_ladybug"

    static var utc: Calendar {
        var c = Calendar(identifier: .iso8601)
        c.timeZone = TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0)!
        return c
    }

    // MARK: Merge

    /// RC schedule (already filtered to known types) plus the generated rotation where RC leaves gaps.
    /// Sorted by start, like `LiveEvents.schedule`.
    /// `passInSeasonalWeeks` (RC `events_calendar.pass_in_seasonal_weeks`, round 14): see `events(forWeekStarting:)`.
    static func merged(rc: [LiveEventDef], now: Date, passInSeasonalWeeks: Bool = false) -> [LiveEventDef] {
        var out = rc
        for e in generated(around: now, passInSeasonalWeeks: passInSeasonalWeeks) where !isCovered(e, by: rc) {
            if !out.contains(where: { $0.id == e.id }) { out.append(e) }
        }
        return out.sorted { $0.start < $1.start }
    }

    /// True when an RC event of the same slot (main / race / double) overlaps `e`.
    static func isCovered(_ e: LiveEventDef, by rc: [LiveEventDef]) -> Bool {
        rc.contains { r in
            guard r.start < e.end, e.start < r.end else { return false }
            return slot(r.kind) == slot(e.kind)
        }
    }

    private static func slot(_ k: LiveEventType?) -> String {
        switch k {
        case .race: return "race"
        case .double: return "double"
        // Seasonal dig / board events run beside RC passes / puzzles (the bundled RC calendar from Feb 1 would
        // otherwise drop the Valentine board); only an RC dig / board event replaces them.
        case .dig, .board, .merge: return "seasonal"
        default: return "main"
        }
    }

    // MARK: Generation

    /// Generated events for the weeks from `weeksBack` before to `weeksAhead` after the week of `now`.
    static func generated(around now: Date, passInSeasonalWeeks: Bool = false) -> [LiveEventDef] {
        let monday = weekStart(of: now)
        var out: [LiveEventDef] = []
        for k in -weeksBack...weeksAhead {
            out += events(forWeekStarting: monday.addingTimeInterval(Double(k) * week),
                          passInSeasonalWeeks: passInSeasonalWeeks)
        }
        return out
    }

    /// Monday 00:00 UTC of the ISO week containing `date`.
    static func weekStart(of date: Date) -> Date {
        Date(timeIntervalSince1970: anchor + Double(weekIndex(of: date)) * week)
    }

    /// 2024-01-01T00:00:00Z, a Monday: ISO weeks (UTC) start at `anchor + k * week`.
    static let anchor: TimeInterval = 1_704_067_200

    /// Weeks since Monday 2024-01-01 (rotation index, stable across years) of the week containing `date`.
    static func weekIndex(of date: Date) -> Int {
        Int(((date.timeIntervalSince1970 - anchor) / week).rounded(.down))
    }

    /// "2026w51" (ISO week-year + week).
    static func weekKey(_ monday: Date) -> String {
        let c = utc.dateComponents([.yearForWeekOfYear, .weekOfYear], from: monday.addingTimeInterval(3_600))
        return String(format: "%04dw%02d", c.yearForWeekOfYear ?? 0, c.weekOfYear ?? 0)
    }

    /// Dec 15 .. Jan 11 (UTC), inclusive.
    static func isWinterDay(_ d: Date) -> Bool {
        let c = utc.dateComponents([.month, .day], from: d)
        let m = c.month ?? 0, day = c.day ?? 0
        return (m == 12 && day >= 15) || (m == 1 && day <= 11)
    }

    /// True when [start, end) touches the holiday window.
    static func isWinter(start: Date, end: Date) -> Bool {
        isWinterDay(start) || isWinterDay(end.addingTimeInterval(-1))
    }

    /// The generated events of one ISO week.
    /// `passInSeasonalWeeks` (round 14): a seasonal dig / board / merge used to replace the whole rotation, so
    /// Jan 18 .. Feb 1 2027 had no Season Pass at all and the keys of wins and daily tasks only turned into
    /// coins. With the flag the rotation's pass weeks keep their pass beside the seasonal event (the other
    /// rotation events still give way), so a free player again has a pass within 7 days.
    static func events(forWeekStarting monday: Date, passInSeasonalWeeks: Bool = false) -> [LiveEventDef] {
        let idx = weekIndex(of: monday)
        let key = weekKey(monday)
        let next = monday.addingTimeInterval(week)
        var out: [LiveEventDef] = []

        // 1. Main event (whole week); 2-week seasonal events (dig, board) replace the rotation.
        if let seasonal = seasonalMain(forWeekStarting: monday) {
            out.append(seasonal)
            if passInSeasonalWeeks, rotationType(idx) == .pass {
                out.append(rotationMain(monday: monday, key: key, next: next, idx: idx))
            }
        } else {
            out.append(rotationMain(monday: monday, key: key, next: next, idx: idx))
        }
        out += sideEvents(monday: monday, key: key, next: next, idx: idx)
        // 4. Year-round mini-game rotation (EventCalendarFix.swift): dig -> board -> merge, 9 days each, beside
        //    the main event outside the Jan..Mar seasonal slots; ends at 12:00 UTC on changing weekdays.
        out += minigameRotation(overlappingWeekStarting: monday)
        return out
    }

    // MARK: Seasonal (dig / board)

    /// First Monday (00:00 UTC) on/after Jan 12 of `year`: the dig event start.
    static func digStart(year: Int) -> Date {
        var dc = DateComponents()
        dc.year = year
        dc.month = 1
        dc.day = 12
        let jan12 = utc.date(from: dc) ?? Date(timeIntervalSince1970: anchor)
        let monday = weekStart(of: jan12)
        return monday < jan12 ? monday.addingTimeInterval(week) : monday
    }

    /// The 2-week dig, board or merge event covering the week of `monday`, or nil.
    static func seasonalMain(forWeekStarting monday: Date) -> LiveEventDef? {
        let year = utc.component(.year, from: monday.addingTimeInterval(3_600))
        let dig = digStart(year: year)
        let board = dig.addingTimeInterval(2 * week)
        if monday == dig || monday == dig.addingTimeInterval(week) {
            let params: [String: JSONValue] = ["floors": .number(Double(DigRules.defaultFloors)), "brushes_per_win": .number(3)]   // round 6: 2 -> 3 (~80 wins in 14 days)
            return make(type: .dig, key: weekKey(dig), suffix: "", start: dig, end: dig.addingTimeInterval(2 * week),
                        params: params, idx: weekIndex(of: dig))
        }
        if monday == board || monday == board.addingTimeInterval(week) {
            let end = board.addingTimeInterval(2 * week)
            var params: [String: JSONValue] = ["laps": .number(Double(BoardRules.defaultLaps)), "rolls_per_win": .number(1)]
            if isValentineWindow(start: board, end: end, year: year) {
                params["theme"] = .string(BoardRules.valentineTheme)
                params["name_key"] = .string(BoardRules.valentineTitleKey)
            }
            return make(type: .board, key: weekKey(board), suffix: "", start: board, end: end,
                        params: params, idx: weekIndex(of: board))
        }
        let merge = board.addingTimeInterval(2 * week)
        if monday == merge || monday == merge.addingTimeInterval(week) {
            let params: [String: JSONValue] = ["gears_per_win": .number(Double(4)),   // round 6: 3 -> 4 (~80 wins)
                                               "theme": .string(MergeRules.springTheme),
                                               "name_key": .string(MergeRules.springTitleKey)]
            return make(type: .merge, key: weekKey(merge), suffix: "", start: merge, end: merge.addingTimeInterval(2 * week),
                        params: params, idx: weekIndex(of: merge))
        }
        return nil
    }

    /// True when [start, end) touches March (UTC): spring-themed rotation events.
    static func isSpring(start: Date, end: Date) -> Bool {
        utc.component(.month, from: start) == 3 || utc.component(.month, from: end.addingTimeInterval(-1)) == 3
    }

    /// True when [start, end) overlaps Feb 1 .. Feb 14 of `year`.
    static func isValentineWindow(start: Date, end: Date, year: Int) -> Bool {
        var dc = DateComponents()
        dc.year = year
        dc.month = 2
        dc.day = 1
        guard let feb1 = utc.date(from: dc) else { return false }
        let feb15 = feb1.addingTimeInterval(14 * 86_400)
        return start < feb15 && feb1 < end
    }

    /// The rotation's main event type of week `idx`.
    static func rotationType(_ idx: Int) -> LiveEventType {
        mainRotation[((idx % mainRotation.count) + mainRotation.count) % mainRotation.count]
    }

    private static func rotationMain(monday: Date, key: String, next: Date, idx: Int) -> LiveEventDef {
        let main = rotationType(idx)
        var params: [String: JSONValue]
        switch main {
        case .puzzleEvent:
            params = ["pieces": .number(25)]
        case .stamp:
            // 8 stamps x 4 wins = 32 wins in the week (was 10 x 5 = 50: out of reach for most players).
            params = ["stamps": .number(8), "wins_per_stamp": .number(4)]
        case .special:
            params = ["goal": .number(9)]
        case .pass:
            params = ["steps": .number(20), "tokens_per_step": .number(6)]
        default:
            params = [:]
        }
        if isSpring(start: monday, end: next) && !isWinter(start: monday, end: next) {
            params["theme"] = .string(MergeRules.springTheme)
            params["name_key"] = .string(MergeRules.springTitleKey)
        }
        return make(type: main, key: key, suffix: "", start: monday, end: next, params: params, idx: idx)
    }

    /// Races and double cards of one week.
    private static func sideEvents(monday: Date, key: String, next: Date, idx: Int) -> [LiveEventDef] {
        var out: [LiveEventDef] = []
        // 2. Weekend race: Saturday 10:00 .. Sunday 22:00 UTC.
        let raceStart = monday.addingTimeInterval(5 * 86_400 + 10 * 3_600)
        let raceEnd = monday.addingTimeInterval(6 * 86_400 + 22 * 3_600)
        let raceParams: [String: JSONValue] = [
            "goal": .number(15), "players": .number(5),
            "bot_skill": .array([.number(0.6), .number(0.8), .number(1.0), .number(1.2)])
        ]
        out.append(make(type: .race, key: key, suffix: "_wknd", start: raceStart, end: raceEnd, params: raceParams, idx: idx))

        // 2b. Short weekday race: Tuesday 10:00 .. Thursday 22:00 UTC (never overlaps the weekend race).
        let midStart = monday.addingTimeInterval(1 * 86_400 + 10 * 3_600)
        let midEnd = monday.addingTimeInterval(3 * 86_400 + 22 * 3_600)
        let midParams: [String: JSONValue] = [
            "goal": .number(10), "players": .number(5),
            "bot_skill": .array([.number(0.5), .number(0.7), .number(0.9), .number(1.1)])
        ]
        out.append(make(type: .race, key: key, suffix: "_mid", start: midStart, end: midEnd, params: midParams, idx: idx))

        // 3. Double cards on Fri..Sun every other week.
        if idx % 2 == 0 {
            out.append(make(type: .double, key: key, suffix: "", start: monday.addingTimeInterval(4 * 86_400),
                            end: next, params: [:], idx: idx))
        }
        return out
    }

    static func make(type: LiveEventType, key: String, suffix: String, start: Date, end: Date,
                             params: [String: JSONValue], idx: Int) -> LiveEventDef {
        let winter = isWinter(start: start, end: end)
        var p = params
        let prefix = winter ? "winter" : "auto"
        let short: String
        switch type {
        case .puzzleEvent: short = "puzzle"
        default: short = type.rawValue
        }
        let id = "\(prefix)_\(short)_\(key)\(suffix)"
        p["generated"] = .bool(true)
        if winter {
            p["theme"] = .string(winterTheme)
            p["name_key"] = .string(winterTitleKey)
        }
        switch type {
        case .puzzleEvent: p["image"] = .string(winter ? "mosaic_winter_\(idx % 4)" : "mosaic_auto_\(idx % 8)")
        default: break
        }
        return LiveEventDef(id: id, type: type.rawValue, start: start, end: end, params: p)
    }
}

extension LiveEventDef {
    /// True for events made by `EventCalendar` (not from Remote Config).
    var isGenerated: Bool { params["generated"] == .bool(true) }
    /// Theme of the event ("winter") or nil.
    var theme: String? { string("theme") }
    /// Display title: "Winter <type>" for themed events, else the type title.
    var displayTitle: String {
        let base = kind?.title ?? type
        guard let key = string("name_key") else { return base }
        let theme = CoreLocale.text(key, fallback: "Winter")
        return "\(theme) · \(base)"
    }

    /// Event name without the season prefix (the calendar shows the season on the medallion).
    var shortTitle: String { kind?.title ?? type }
}
