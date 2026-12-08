//
//  Gems.swift
//  GameCore
//
//  Hard currency «Кристаллы» (gems): the sinks. Sources are rewards (RewardBundle.gems):
//  gem packs (IAP, first purchase x2), VIP daily claim, pass tracks, race places,
//  achievements, album sets, ad-ladder step 25. Every price is Remote Config
//  (docs/01, section 13). Earn / spend are logged by Economy.earn / spend as
//  earn_virtual_currency / spend_virtual_currency with virtual_currency_name = "gems".
//

import Foundation

/// "Gold for gems" exchange pack (RC `gems_gold_packs`).
struct GoldPackDef: Codable, Equatable, Identifiable {
    var id: String
    var gems: Int
    var coins: Int
}

extension Economy {
    // MARK: Continue after a fail (docs/09 1.1: 29 -> 59 -> 99, one price per continue of the attempt)

    /// Gem price ladder of continues within one attempt (RC `gems_continue_prices`).
    var gemContinuePrices: [Int] {
        let list = rc.json(.gemsContinuePrices, as: [Int].self) ?? [29, 59, 99]
        return list.isEmpty ? [29, 59, 99] : list.map { max(1, $0) }
    }

    /// Price of the next continue in gems (k-th continue of the attempt, any method counts).
    var gemContinuePrice: Int {
        if let offer = continueOffer(level: store.state.attempt.level) { return offer.gemsPrice }
        let list = gemContinuePrices
        return list[max(0, min(store.state.attempt.continues, list.count - 1))]
    }

    /// Continue after a fail for gems. Logs level_continue (method "gems", k, package) and spend.
    /// The caller applies the package (`GameSession.applyRescue`). False after the 3rd continue.
    func continueWithGems(level: Int) -> Bool {
        guard let offer = continueOffer(level: level) else { return false }
        let cost = offer.gemsPrice
        guard spend(.gems, cost, item: "continue") else { return false }
        registerContinue(level: level, method: "gems", cost: cost, offer: offer)
        return true
    }

    // MARK: Lives

    var livesRefillCostGems: Int { max(0, rc.int(.gemsLivesRefill)) }

    /// Refills lives to max for gems. False if not enough gems or already full.
    func refillLivesWithGems() -> Bool {
        refreshLives()
        let missing = maxLives - lives
        guard missing > 0, spend(.gems, livesRefillCostGems, item: "lives") else { return false }
        earn(.lives, missing, source: .exchange)
        Analytics.log(.livesRefill(method: "gems"))
        return true
    }

    // MARK: Premium boosters

    /// Gem price of one booster (RC `gems_booster_prices`, e.g. {"ladybug":25,"magnifier":19,"undo":19}).
    func boosterPriceGems(_ b: BoosterID) -> Int {
        let map = rc.json(.gemsBoosterPrices, as: [String: Int].self) ?? [:]
        let fallback: Int
        switch b {
        case .ladybug: fallback = 29
        case .anthill: fallback = 45
        case .xray: fallback = 35
        case .vacuum: fallback = 49
        case .rainbow: fallback = 79
        default: fallback = 19
        }
        return max(1, map[b.rawValue] ?? fallback)
    }

    /// Buys boosters into the stock for gems (shop).
    @discardableResult
    func buyBoosterWithGems(_ b: BoosterID, count: Int = 1) -> Bool {
        let n = max(1, count)
        guard spend(.gems, boosterPriceGems(b) * n, item: "booster_\(b.rawValue)") else { return false }
        earn(.booster(b), n, source: .exchange)
        return true
    }

    /// Buys one booster for gems and uses it immediately (in a level, when none is in stock).
    @discardableResult
    func buyAndUseBoosterWithGems(_ b: BoosterID, level: Int, moveIndex: Int) -> Bool {
        guard spend(.gems, boosterPriceGems(b), item: "booster_\(b.rawValue)") else { return false }
        Analytics.log(.boosterUsed(level: level, booster: b.rawValue, moveIndex: moveIndex, source: "bought_gems"))
        CoreBus.send(.boosterUsed(b))
        return true
    }

    // MARK: Gold (coins) for gems

    var goldPacks: [GoldPackDef] {
        rc.json(.gemsGoldPacks, as: [GoldPackDef].self)?.filter { $0.gems > 0 && $0.coins > 0 } ?? []
    }

    /// Exchanges gems for coins. False if the pack is unknown or gems are short.
    @discardableResult
    func buyGoldPack(_ id: String) -> Bool {
        guard let p = goldPacks.first(where: { $0.id == id }) else { return false }
        guard spend(.gems, p.gems, item: "gold_\(p.id)") else { return false }
        earn(.coins, p.coins, source: .exchange)
        return true
    }
}
