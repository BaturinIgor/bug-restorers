//
//  Jokers.swift
//  GameCore
//
//  docs/09 1.4: joker cards. Silver = any missing 1-3 star card of the season (150 gems, big star chest every
//  other time, album set 12); gold = any missing card (only in paid bundles: joker_bundle, platinum track end).
//  Only for sets with >= 7 of 9 cards (joker_min_set_cards), <= 3 per season (joker_max_per_season);
//  unused jokers burn at the season end (reminder 24 h before).
//

import Foundation

enum JokerKind: String, Codable, CaseIterable {
    case silver, gold
}

extension Economy {
    func jokerCount(_ k: JokerKind) -> Int {
        let j = store.state.jokers
        return k == .silver ? j.silver : j.gold
    }

    var jokersUsedThisSeason: Int {
        store.state.jokers.seasonId == album.seasonId ? store.state.jokers.usedThisSeason : 0
    }

    func addJokers(_ k: JokerKind, _ n: Int) {
        guard n > 0 else { return }
        let season = album.seasonId
        store.update { s in
            if s.jokers.seasonId != season { s.jokers = JokerState(seasonId: season) }
            if k == .silver { s.jokers.silver += n } else { s.jokers.gold += n }
        }
        Analytics.log(.earnVirtualCurrency(currency: "joker_\(k.rawValue)", value: n, source: EarnSource.joker.rawValue))
    }

    func canUseJoker(_ k: JokerKind, cardId: String) -> Bool {
        guard jokerCount(k) > 0, let card = album.card(id: cardId), !card.exclusive, !album.isOwned(cardId) else { return false }
        guard jokersUsedThisSeason < max(0, rc.int(.jokerMaxPerSeason)) else { return false }
        guard album.ownedCount(inSet: card.setId) >= max(1, rc.int(.jokerMinSetCards)) else { return false }
        if k == .silver && card.rarity > 3 { return false }
        return true
    }

    @discardableResult
    func useJoker(_ k: JokerKind, cardId: String) -> PackCardResult? {
        guard canUseJoker(k, cardId: cardId), let card = album.card(id: cardId) else { return nil }
        let season = album.seasonId
        store.update { s in
            if k == .silver { s.jokers.silver -= 1 } else { s.jokers.gold -= 1 }
            s.jokers.usedThisSeason = (s.jokers.seasonId == season ? s.jokers.usedThisSeason : 0) + 1
            s.jokers.seasonId = season
        }
        let result = album.grantCard(cardId, source: "joker_\(k.rawValue)")
        let daysLeft = max(0, Int(album.secondsLeftInSeason() / 86_400))
        Analytics.log(.jokerUsed(type: k.rawValue, rarity: card.rarity, set: card.setId, daysLeftSeason: daysLeft))
        return result
    }

    /// Silver joker for gems (RC `joker_silver_gems`, 150).
    @discardableResult
    func buySilverJoker() -> Bool {
        guard spend(.gems, max(1, rc.int(.jokerSilverGems)), item: "joker_silver") else { return false }
        addJokers(.silver, 1)
        return true
    }

    /// < 24 h to the season end with unused jokers (one reminder).
    var jokerExpiryReminderDue: Bool {
        let left = album.secondsLeftInSeason()
        return left > 0 && left < 86_400 && (jokerCount(.silver) + jokerCount(.gold)) > 0
    }

    /// Unused jokers burn when the season changes.
    func burnJokersIfSeasonEnded() {
        let season = album.seasonId
        let j = store.state.jokers
        guard !j.seasonId.isEmpty, j.seasonId != season else { return }
        store.update { $0.jokers = JokerState(seasonId: season) }
    }
}

/// Launch hook (AppBootstrap).
@MainActor
enum Jokers {
    static func burnIfSeasonEnded() { Economy.shared.burnJokersIfSeasonEnded() }
}
