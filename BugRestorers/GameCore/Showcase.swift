//
//  Showcase.swift
//  GameCore
//
//  docs/10 4.8: "Витрина легенд" — legendary / epic skins, frames, pedestals and set rests for gems (from 25)
//  or blestki (from 10); "Legend of the week" hero (14-day rotation); try-on (free campaign attempt, 3 a day,
//  once per item per 24 h); "Dream" wishlist with ETA from the 7-day blestki inflow.
//

import Foundation
import Combine

struct ShowcaseItem: Identifiable, Equatable {
    let id: String
    let kind: ShowcaseKind
    let rarity: SkinRarity
    let priceGems: Int?
    let priceBlestki: Int?
    let isOwned: Bool
    let releasedAt: Date
    let setId: String?
}

/// A try-on launch: the next campaign level, or a replay of the last won non-boss level when the next is a boss.
struct TryOnPlan: Equatable {
    let skinId: String
    let level: Int
    let isReplay: Bool
}

enum PayCurrency: String {
    case gems, blestki
}

@MainActor
final class Showcase: ObservableObject {
    static let shared = Showcase()

    private let store: SaveStore
    private let rc: RemoteConfigService
    private let economyRef: Economy?
    private var economy: Economy { economyRef ?? Economy.shared }
    private var cancellables = Set<AnyCancellable>()
    var nowOverride: Date? = nil
    private var now: Date { nowOverride ?? Date() }

    init(store: SaveStore? = nil, rc: RemoteConfigService? = nil, economy: Economy? = nil) {
        self.store = store ?? SaveStore.shared
        self.rc = rc ?? RemoteConfigService.shared
        self.economyRef = economy
        self.store.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    private var cfg: RCObject { rc.object(.showcase) }

    /// Game launch (RC showcase.launch_date); content of month m appears at launch + m x 30 days.
    var launchDate: Date {
        ISODate.parse(cfg.string("launch_date", "") + "T00:00:00Z") ?? ISODate.parse(cfg.string("launch_date", ""))
            ?? Date(timeIntervalSince1970: 1_797_033_600)   // 2026-12-12, the day 1.0 went live
    }

    /// Launch content (month 0) is always out, also in builds made before the launch date.
    private func releaseDate(month: Int) -> Date {
        month <= 0 ? launchDate.addingTimeInterval(-86_400 * 365) : launchDate.addingTimeInterval(Double(month) * 30 * 86_400)
    }

    // MARK: Items

    private func price(_ kind: String, _ field: String, _ fallback: Int?) -> Int? {
        let p = cfg.object("prices").object(kind)
        return p[field] == nil ? fallback : p.int(field, fallback ?? 0)
    }

    var items: [ShowcaseItem] {
        let owned = Set(store.state.ownedSkins)
        let ownedCos = Set(store.state.showcase.ownedCosmetics)
        var out: [ShowcaseItem] = []
        for s in SkinCatalog.all where s.sellable && s.rarity >= .epic {
            // art pending: not offered; an owner still sees it as owned
            if SkinCatalog.saleBlocked(s) && !owned.contains(s.id) { continue }
            let rel = releaseDate(month: s.releaseMonth ?? 0)
            guard rel <= now else { continue }
            let key = s.rarity.rawValue
            out.append(ShowcaseItem(id: s.id, kind: .skin, rarity: s.rarity,
                                    priceGems: price(key, "gems", s.priceGems), priceBlestki: price(key, "blestki", s.priceBlestki),
                                    isOwned: owned.contains(s.id), releasedAt: rel, setId: s.setId))
        }
        for c in SkinCatalog.cosmetics where c.sellable {
            // art pending (round 14): not offered; an owner still sees it as owned
            if SkinCatalog.saleBlocked(c) && !ownedCos.contains(c.id) { continue }
            let rel = releaseDate(month: c.releaseMonth)
            guard rel <= now else { continue }
            let key = c.kind == .frame ? "frame" : "pedestal"
            out.append(ShowcaseItem(id: c.id, kind: c.kind, rarity: c.rarity, priceGems: price(key, "gems", c.priceGems),
                                    priceBlestki: price(key, "blestki", c.priceBlestki), isOwned: ownedCos.contains(c.id),
                                    releasedAt: rel, setId: nil))
        }
        for set in SkinCatalog.sets {
            let missing = missingSkins(set.id).map(\.id)
            guard !missing.isEmpty, set.skinIds.contains(where: { owned.contains($0) }) else { continue }
            out.append(ShowcaseItem(id: "set_rest_\(set.id)", kind: .setRest, rarity: .epic,
                                    priceGems: setRestPriceGems(set.id), priceBlestki: setRestPriceBlestki(set.id),
                                    isOwned: false, releasedAt: releaseDate(month: 0), setId: set.id))
        }
        return out
    }

    func items(kind: ShowcaseKind?) -> [ShowcaseItem] {
        guard let kind else { return items }
        return items.filter { $0.kind == kind }
    }

    /// "Legend of the week": the newest legendary for its first `hero_rotation_days`, then a rotation.
    var hero: ShowcaseItem? {
        let legends = items.filter { $0.kind == .skin && $0.rarity == .legendary }.sorted { $0.releasedAt < $1.releasedAt }
        guard let newest = legends.last else { return nil }
        let rotation = Double(max(1, cfg.int("hero_rotation_days", 14))) * 86_400
        if now.timeIntervalSince(newest.releasedAt) < rotation { return newest }
        let period = max(0, Int(now.timeIntervalSince(launchDate) / rotation))
        return legends[period % legends.count]
    }

    /// When the current "Legend of the week" gives way to the next one (hero card countdown).
    var heroEndsAt: Date? {
        guard let hero else { return nil }
        let rotation = Double(max(1, cfg.int("hero_rotation_days", 14))) * 86_400
        if now.timeIntervalSince(hero.releasedAt) < rotation { return hero.releasedAt.addingTimeInterval(rotation) }
        let period = max(0, Int(now.timeIntervalSince(launchDate) / rotation))
        return launchDate.addingTimeInterval(Double(period + 1) * rotation)
    }

    var showBlestkiPrice: Bool { store.state.maxLevel >= cfg.int("blestki_from_level", 10) }
    var showGemsPrice: Bool { store.state.maxLevel >= cfg.int("gems_from_level", 25) }

    func item(_ id: String) -> ShowcaseItem? { items.first { $0.id == id } }

    // MARK: Buying

    @discardableResult
    func buy(_ item: ShowcaseItem, currency: PayCurrency) -> Bool {
        if item.kind == .setRest, let setId = item.setId { return buySetRest(setId, currency: currency) }
        guard !item.isOwned else { return false }
        if item.kind == .skin, let s = SkinCatalog.skin(item.id), SkinCatalog.saleBlocked(s) { return false }
        if item.kind == .frame || item.kind == .pedestal, let c = SkinCatalog.cosmetic(item.id),
           SkinCatalog.saleBlocked(c) { return false }
        let amount: Int
        switch currency {
        case .gems:
            guard showGemsPrice, let p = item.priceGems else { return false }
            amount = p
            guard economy.spend(.gems, p, item: item.analyticsItemName) else { return false }
        case .blestki:
            guard showBlestkiPrice, let p = item.priceBlestki else { return false }
            amount = p
            guard economy.spendBlestki(p, item: item.analyticsItemName) else { return false }
        }
        grantItem(item.id, kind: item.kind)
        if item.kind == .skin {
            Analytics.log(.skinBought(skin: item.id, rarity: item.rarity.rawValue, currency: currency.rawValue))
        } else {
            Analytics.log(.cosmeticBought(item: item.id, kind: item.kind.rawValue, rarity: item.rarity.rawValue,
                                          currency: currency.rawValue, price: amount))
        }
        if store.state.showcase.dream == item.id { store.update { $0.showcase.dream = nil } }
        return true
    }

    private func grantItem(_ id: String, kind: ShowcaseKind) {
        if kind == .skin {
            economy.unlockSkin(id, source: .exchange)
        } else {
            store.update { s in if !s.showcase.ownedCosmetics.contains(id) { s.showcase.ownedCosmetics.append(id) } }
        }
    }

    private func missingSkins(_ setId: String) -> [SkinDef] {
        guard let set = SkinCatalog.sets.first(where: { $0.id == setId }) else { return [] }
        let owned = Set(store.state.ownedSkins)
        return set.skinIds.filter { !owned.contains($0) }.compactMap { SkinCatalog.skin($0) }
            .filter { !SkinCatalog.saleBlocked($0) }
    }

    /// Sum of the missing skins x (1 - set_rest_discount) for gems.
    func setRestPriceGems(_ setId: String) -> Int? {
        let m = missingSkins(setId)
        guard !m.isEmpty else { return nil }
        let sum = m.reduce(0) { $0 + (price($1.rarity.rawValue, "gems", $1.priceGems) ?? 0) }
        return Int((Double(sum) * (1 - cfg.double("set_rest_discount", 0.2))).rounded())
    }

    /// Blestki: no discount.
    func setRestPriceBlestki(_ setId: String) -> Int? {
        let m = missingSkins(setId)
        guard !m.isEmpty else { return nil }
        return m.reduce(0) { $0 + (price($1.rarity.rawValue, "blestki", $1.priceBlestki) ?? 0) }
    }

    @discardableResult
    func buySetRest(_ setId: String, currency: PayCurrency) -> Bool {
        let missing = missingSkins(setId)
        guard !missing.isEmpty else { return false }
        let amount: Int
        switch currency {
        case .gems:
            guard showGemsPrice, let p = setRestPriceGems(setId), economy.spend(.gems, p, item: "set_rest_\(setId)") else { return false }
            amount = p
        case .blestki:
            guard showBlestkiPrice, let p = setRestPriceBlestki(setId), economy.spendBlestki(p, item: "set_rest_\(setId)") else {
                return false
            }
            amount = p
        }
        for s in missing { economy.unlockSkin(s.id, source: .exchange) }
        Analytics.log(.cosmeticBought(item: "set_rest_\(setId)", kind: ShowcaseKind.setRest.rawValue, rarity: SkinRarity.epic.rawValue,
                                      currency: currency.rawValue, price: amount))
        return true
    }

    // MARK: Dream

    var dream: ShowcaseItem? { store.state.showcase.dream.flatMap { item($0) } }

    func setDream(_ id: String?) {
        store.update { s in
            s.showcase.dream = id
            s.showcase.dreamSetAt = id == nil ? nil : Date()
            s.showcase.dreamReachedLogged = false
            s.showcase.dreamNotifyAt = nil
        }
        if let id, let it = item(id) {
            Analytics.log(.wishlistSet(item: id, priceBlestki: it.priceBlestki ?? 0, etaDays: etaDays(it) ?? 0))
        }
        Analytics.setUserProperty(.wishlistItem, id ?? "none")
    }

    /// Days until the blestki price is reached at the 7-day average inflow (nil = affordable now).
    func etaDays(_ item: ShowcaseItem) -> Int? {
        guard let p = item.priceBlestki else { return nil }
        let left = p - economy.blestki
        guard left > 0 else { return nil }
        return Int((Double(left) / economy.blestkiInflowPerDay7).rounded(.up))
    }

    /// The dream is affordable with blestki (badge, notification). Logs wishlist_reached once.
    var dreamReached: Bool {
        guard let d = dream, let p = d.priceBlestki, !d.isOwned, economy.blestki >= p else { return false }
        if !store.state.showcase.dreamReachedLogged {
            let days = store.state.showcase.dreamSetAt.map { DayKey.daysBetween($0, Date()) } ?? 0
            Analytics.log(.wishlistReached(item: d.id, priceBlestki: p, daysSinceSet: days))
            DispatchQueue.main.async { [weak self] in self?.store.update { $0.showcase.dreamReachedLogged = true } }
        }
        return true
    }

    /// Date of the one "dream reached" notification (doc 10 §4.8.4). Planned once when the dream
    /// first becomes affordable; returns nil after that date has passed, so it is sent at most once.
    func dreamNotificationDate(now: Date = Date()) -> Date? {
        guard dreamReached else { return nil }
        if let at = store.state.showcase.dreamNotifyAt { return at > now ? at : nil }
        let at = now.addingTimeInterval(30 * 60)
        store.update { $0.showcase.dreamNotifyAt = at }
        return at
    }

    // MARK: Try-on

    func canTryOn(_ skinId: String) -> Bool {
        guard SkinCatalog.skin(skinId) != nil, !economy.ownsSkin(skinId) else { return false }
        let sc = store.state.showcase
        let today = ClockGuard.effectiveKey(calendarKey: DayKey.key(for: now), lastKey: sc.tryOnDayKey, now: now, state: store.state)
        let used = sc.tryOnDayKey == today ? sc.tryOnsToday : 0
        guard used < cfg.int("tryon_daily_max", 3) else { return false }
        if let last = sc.tryOns[skinId], now.timeIntervalSince(last) < Double(cfg.int("tryon_per_item_hours", 24)) * 3_600 {
            return false
        }
        return true
    }

    func tryOnPlan(_ skinId: String) -> TryOnPlan? {
        guard canTryOn(skinId) else { return nil }
        let next = store.state.maxLevel
        if !economy.isBossLevel(next) { return TryOnPlan(skinId: skinId, level: next, isReplay: false) }
        let won = store.state.levelStars.keys.filter { !economy.isBossLevel($0) }.max()
        guard let replay = won else { return nil }
        return TryOnPlan(skinId: skinId, level: replay, isReplay: true)
    }

    func startTryOn(_ plan: TryOnPlan, placement: String) {
        let today = ClockGuard.effectiveKey(calendarKey: DayKey.key(for: now), lastKey: store.state.showcase.tryOnDayKey,
                                            now: now, state: store.state)
        let t = now
        store.update { s in
            if s.showcase.tryOnDayKey != today { s.showcase.tryOnDayKey = today; s.showcase.tryOnsToday = 0 }
            s.showcase.tryOnsToday += 1
            s.showcase.tryOns[plan.skinId] = t
        }
        Analytics.log(.tryonStart(skin: plan.skinId, level: plan.level, placement: placement))
    }

    func endTryOn(_ plan: TryOnPlan, won: Bool, stars: Int, nextAction: String, placement: String = "showcase") {
        Analytics.log(.tryonEnd(skin: plan.skinId, level: plan.level, placement: placement, won: won, stars: stars,
                                nextAction: nextAction))
    }

    // MARK: Frames and pedestals

    @discardableResult
    func applyFrame(_ frameId: String, paintingId: String) -> Bool {
        guard store.state.showcase.ownedCosmetics.contains(frameId),
              Museum.shared.frameTier(paintingId: paintingId) == .gold else { return false }
        store.update { $0.showcase.paintingFrames[paintingId] = frameId }
        return true
    }

    func frame(for paintingId: String) -> String? { store.state.showcase.paintingFrames[paintingId] }

    func setPedestal(_ pedestalId: String) {
        guard store.state.showcase.ownedCosmetics.contains(pedestalId) else { return }
        store.update { $0.showcase.pedestal = pedestalId }
    }

    var pedestalId: String? { store.state.showcase.pedestal }

    /// Seasonal sets leave the showcase after `archive_after_days` (royal set and legendaries stay).
    func isArchived(_ item: ShowcaseItem, now: Date) -> Bool {
        guard let set = item.setId, set != "royal" else { return false }
        return now.timeIntervalSince(item.releasedAt) > Double(cfg.int("archive_after_days", 60)) * 86_400
    }

    func logView(placement: String) {
        Analytics.log(.showcaseView(placement: placement, heroItem: hero?.id ?? "none"))
    }
}

extension ShowcaseItem {
    /// `item_name` for spend_virtual_currency (doc 10 §5.3): skin_<id> / frame_<id> / pedestal_<id>.
    /// Frame and pedestal ids already carry their prefix.
    var analyticsItemName: String {
        if kind == .skin && !id.hasPrefix("skin_") { return "skin_\(id)" }
        return id
    }
}
