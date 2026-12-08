//
//  PassesV2.swift
//  GameCore
//
//  docs/10 4.7: the mythic "Жук-реставратор Леонардо" (myth_leonardo_2027), only from the year album:
//  unique cards of the year (sum over seasons) >= 70 x seasons with at least one card (min 3 seasons).
//

import Foundation

extension Passes {
    static let mythicSkinId = "myth_leonardo_2027"
    static let mythicPerSeason = 70

    /// Unique cards collected this year ("<season>:<cardId>").
    var uniqueCardsThisYear: Int { store.state.yearUniqueCards.count }

    /// Seasons of the year with at least one card.
    var mythicSeasons: Int { Set(store.state.yearUniqueCards.map { $0.split(separator: ":").first.map(String.init) ?? "" }).count }

    var mythicTarget: Int { Passes.mythicPerSeason * max(3, mythicSeasons) }

    var mythicProgress: Double { min(1, Double(uniqueCardsThisYear) / Double(max(1, mythicTarget))) }

    /// Adds the album's owned cards of the current season to the year count (history never shrinks).
    func recordUniqueCards() {
        let album = economy.album
        let season = album.seasonId
        guard !season.isEmpty else { return }
        let owned = album.albumCards.filter { album.isOwned($0.id) }.map { "\(season):\($0.id)" }
        let known = Set(store.state.yearUniqueCards)
        let new = owned.filter { !known.contains($0) }
        guard !new.isEmpty else { return }
        store.update { $0.yearUniqueCards.append(contentsOf: new) }
        _ = checkMythic()
    }

    /// Awards the mythic skin once when the target is reached. Returns true when awarded now.
    @discardableResult
    func checkMythic() -> Bool {
        guard !store.state.mythicAwarded, uniqueCardsThisYear >= mythicTarget else { return false }
        store.update { $0.mythicAwarded = true }
        economy.unlockSkin(Passes.mythicSkinId, source: .pass)
        Analytics.log(.mythicAwarded(uniqueCards: uniqueCardsThisYear, target: mythicTarget, seasons: mythicSeasons))
        return true
    }

    /// Logged at the end of a season (call when the season changes).
    func logMythicProgress() {
        Analytics.log(.mythicProgress(uniqueCards: uniqueCardsThisYear, target: mythicTarget, seasons: mythicSeasons))
    }
}
