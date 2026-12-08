//
//  Blestki.swift
//  GameCore
//
//  docs/10 4.1-4.2: "блёстки" (sparkles) are the renamed collection stars (`collectionStars`): one balance.
//  Sources: card duplicates (Album), album sets, pass / race rewards, mastery (gold frame 2, boss first win 5,
//  museum room 10, masterpiece 10; RC blestki_sources). Sinks: star chests, showcase (legendary skins, frames,
//  pedestals, set rest), Golden Hall tasks. Logged as virtual_currency_name "blestki".
//

import Foundation

extension Economy {
    var blestki: Int { store.state.collectionStars }

    /// Earns blestki; `source` is an analytics source string (gold_frame, boss_first, room_done, ...).
    func earnBlestki(_ n: Int, source: String) {
        guard n > 0 else { return }
        store.update { s in
            s.collectionStars += n
            let key = DayKey.key(for: Date())
            s.blestkiHistory[key, default: 0] += n
            if s.blestkiHistory.count > 14 {
                let keep = Set(s.blestkiHistory.keys.sorted().suffix(14))
                s.blestkiHistory = s.blestkiHistory.filter { keep.contains($0.key) }
            }
        }
        Analytics.log(.earnVirtualCurrency(currency: Currency.blestki.analyticsName, value: n, source: source))
    }

    @discardableResult
    func spendBlestki(_ n: Int, item: String) -> Bool { spend(.blestki, n, item: item) }

    /// RC `blestki_sources` (gold_frame 2, boss_first_win 5, room_done 10, masterpiece_done 10).
    func blestkiSourceAmount(_ key: String) -> Int {
        let fallback: [String: Int] = ["gold_frame": 2, "boss_first_win": 5, "room_done": 10, "masterpiece_done": 10]
        return max(0, rc.object(.blestkiSources).int(key, fallback[key] ?? 0))
    }

    /// Average blestki earned per day over the last 7 days (at least 1), for the Dream ETA.
    var blestkiInflowPerDay7: Double {
        let now = Date()
        let keys = (0..<7).map { DayKey.key(for: now.addingTimeInterval(-Double($0) * 86_400)) }
        let total = keys.reduce(0) { $0 + (store.state.blestkiHistory[$1] ?? 0) }
        return max(1, Double(total) / 7)
    }

    var blestkiBucket: String { Analytics.blestkiBucket(blestki) }
}
