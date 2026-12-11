//
//  EventCalendarFix.swift
//  GameCore
//
//  Year-round mini-game rotation (review round 8): dig, dice board and merge used to run only in the
//  Jan..Mar seasonal slots, so ~40 weeks a year showed only pass / puzzle / stamp. Outside the seasonal
//  window they now run beside the main rotation, in the "seasonal" slot (`EventCalendar.slot`):
//    • from 1 week after the seasonal merge ends (digStart + 7 weeks, 12:00 UTC) until the next year's
//      seasonal dig, back-to-back 9-day events dig -> board -> merge (each type every 27 days),
//    • starts / ends at 12:00 UTC on changing weekdays: never together with the weekly main event
//      (Monday 00:00) or a race (22:00), so the events tab always has something ending soon,
//    • neutral editions (no Valentine / spring theme or title); events touching Dec 15 .. Jan 11 get the
//      winter theme from `EventCalendar.make` like every other generated event,
//    • paced for 9 days (the 14-day numbers scaled by 9/14: ~55-65 wins, i.e. day 6-7 at 10 wins a day):
//      dig 5 floors at 3 brushes a win, board 10 laps at 1 roll a win (~70 rolls), merge 5 gears a win
//      (~320 gears); a layout seed per edition so the repeats look different.
//  The seasonal Jan..Mar slots (dig, Valentine board, spring merge) are unchanged.
//

import Foundation

extension EventCalendar {
    /// Length of one year-round mini-game event.
    static let minigameDays = 9
    /// Order of the year-round mini-game rotation.
    static let minigameRotationKinds: [LiveEventType] = [.dig, .board, .merge]

    /// Start of the year-round rotation that begins in `year`: 1 week after the seasonal merge, 12:00 UTC.
    static func minigameRotationStart(year: Int) -> Date {
        digStart(year: year).addingTimeInterval(7 * week + 12 * 3_600)
    }

    /// All year-round mini-game events of the rotation that begins in `year` (Mar .. next Jan).
    static func minigameRotation(year: Int) -> [LiveEventDef] {
        let length = Double(minigameDays) * 86_400
        let stop = digStart(year: year + 1)
        var out: [LiveEventDef] = []
        var start = minigameRotationStart(year: year)
        var k = 0
        while start.addingTimeInterval(length) <= stop && k < 60 {
            let end = start.addingTimeInterval(length)
            let kind = minigameRotationKinds[k % minigameRotationKinds.count]
            let monday = weekStart(of: start)
            let key = weekKey(monday)
            var params: [String: JSONValue]
            switch kind {
            case .dig:
                params = ["floors": .number(5), "brushes_per_win": .number(3),
                          "layout_seed": .string("storeroom_\(key)")]
            case .board:
                params = ["laps": .number(10), "rolls_per_win": .number(1)]
            default:
                params = ["gears_per_win": .number(5), "layout_seed": .string("workshop_\(key)")]
            }
            out.append(make(type: kind, key: key, suffix: "", start: start, end: end,
                            params: params, idx: weekIndex(of: monday)))
            start = end
            k += 1
        }
        return out
    }

    /// Year-round mini-game events overlapping the ISO week of `monday`.
    static func minigameRotation(overlappingWeekStarting monday: Date) -> [LiveEventDef] {
        let next = monday.addingTimeInterval(week)
        let year = utc.component(.year, from: monday.addingTimeInterval(3_600))
        return (minigameRotation(year: year - 1) + minigameRotation(year: year))
            .filter { $0.start < next && monday < $0.end }
    }
}
