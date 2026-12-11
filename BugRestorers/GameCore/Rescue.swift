//
//  Rescue.swift
//  GameCore
//
//  docs/09 1.1 "Спасти попытку": at most 3 continues per attempt with growing packages
//  (RC continue_packages [[2,0],[2,1],[3,2]]); coins (900) and a video only for the 1st one (the video only
//  on the first attempt of a level, RC ads_continue_first_attempt_only),
//  gems 29 / 59 / 99. docs/10: the very first rescue ever is a gift; VIP: the first continue of each day is free. A continue never takes a life.
//

import Foundation

struct ContinueOffer: Equatable {
    /// 1...3: which continue of the attempt this is.
    var k: Int
    var package: RescuePackage
    /// Only for k == 1 (`continue_coins_max_per_attempt`).
    var coinsPrice: Int?
    var gemsPrice: Int
    /// Only for k == 1 (`ads_continue_per_attempt`) and while the daily cap allows.
    var adAllowed: Bool
    /// The first rescue ever is free (`onboarding.first_rescue_free`), and for VIP the first continue of each day.
    var freeGift: Bool
    /// The free continue is the VIP daily one (UI may show a VIP badge instead of the gift label).
    var vipFree: Bool = false
}

extension Economy {
    /// RC `continue_packages`.
    var continuePackages: [RescuePackage] {
        let pairs = rc.json(.continuePackages, as: [[Int]].self) ?? []
        let list = pairs.compactMap { RescuePackage(pair: $0) }
        return list.isEmpty ? RescuePackage.defaults : list
    }

    /// Continues used in the current attempt.
    var continuesThisAttempt: Int { store.state.attempt.continues }

    var rescueNearCells: Int { max(0, rc.int(.rescueNearCells)) }
    var rescueNearPct: Int { max(0, rc.int(.rescueNearPct)) }

    /// The offer of the next continue, nil after the last package.
    func continueOffer(level: Int) -> ContinueOffer? {
        let a = store.state.attempt.level == level ? store.state.attempt : AttemptState(level: level)
        let packages = continuePackages
        guard a.continues < packages.count else { return nil }
        let k = a.continues + 1
        let gemsList = gemContinuePrices
        let gems = gemsList[min(k - 1, gemsList.count - 1)]
        let coinsAllowed = k == 1 && a.coinContinues < max(0, rc.int(.continueCoinsMaxPerAttempt))
        // Round 9: the video continue (the free rescue) only on the first attempt of a level
        // (RC `ads_continue_first_attempt_only`); a retry rescues with coins / gems or costs a life.
        let firstAttempt = (store.state.levelAttempts[level] ?? 1) <= 1
        let adAllowed = k == 1 && a.adContinues < max(0, rc.int(.adsContinuePerAttempt))
            && (firstAttempt || !rc.bool(.adsContinueFirstAttemptOnly))
        return ContinueOffer(k: k, package: packages[k - 1],
                             coinsPrice: coinsAllowed ? continueCostCoins : nil,
                             gemsPrice: gems, adAllowed: adAllowed,
                             freeGift: firstRescueFreeAvailable || vipFreeContinueAvailable,
                             vipFree: !firstRescueFreeAvailable && vipFreeContinueAvailable)
    }

    /// docs/10: the first rescue of the player's life is free (RC `onboarding.first_rescue_free`).
    var firstRescueFreeAvailable: Bool {
        rc.object(.onboarding).bool("first_rescue_free", true) && !store.state.onboarding.firstRescueFreeUsed
    }

    func consumeFirstRescue() {
        store.update { $0.onboarding.firstRescueFreeUsed = true }
    }

    /// Free continue: the first rescue ever (method "gift"), else the VIP free continue of the day
    /// (method "vip_free"). Logs level_continue.
    func continueWithGift(level: Int) -> Bool {
        guard let offer = continueOffer(level: level) else { return false }
        if firstRescueFreeAvailable {
            consumeFirstRescue()
            registerContinue(level: level, method: "gift", cost: 0, offer: offer)
            return true
        }
        guard consumeVIPFreeContinue() else { return false }
        registerContinue(level: level, method: "vip_free", cost: 0, offer: offer)
        return true
    }

    /// Counts a continue of the attempt and logs level_continue (v1 event + v2 with k / package).
    func registerContinue(level: Int, method: String, cost: Int, offer: ContinueOffer?) {
        let k = offer?.k ?? (store.state.attempt.continues + 1)
        let pkg = offer?.package ?? continuePackages[min(k - 1, continuePackages.count - 1)]
        store.update { s in
            if s.attempt.level != level { s.attempt = AttemptState(level: level) }
            s.attempt.continues += 1
            switch method {
            case "coins": s.attempt.coinContinues += 1
            case "ad": s.attempt.adContinues += 1
            case "gems": s.gemContinuesThisAttempt += 1
            default: break
            }
        }
        Analytics.log(.levelContinueV2(level: level, method: method, cost: cost, k: k,
                                       package: "\(pkg.charges)+\(pkg.ladybugs)"))
    }

    /// Logs `rescue_shown` (call when the rescue screen appears).
    func logRescueShown(level: Int, info: RescueInfo) {
        Analytics.log(.rescueShown(level: level, cellsLeft: info.cellsLeft, pctCleared: info.pctCleared,
                                   k: continuesThisAttempt + 1, near: info.near))
    }
}
