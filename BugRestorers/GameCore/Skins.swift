//
//  Skins.swift
//  GameCore
//
//  Exclusive bug skins (looks that are not album cards): one per month for VIP members,
//  one per season pass (platinum track final tier), the yearly album legendary skin and a
//  weekly rotation of 2 skins sold for gems. Skins are procedural (CardArt from a hash of
//  the id), so no content files are needed. Owned skins live in PlayerState.ownedSkins;
//  equipping writes the skin id into `equippedSkins[species]`, and Album.equippedArt
//  resolves it, so the board draws it with no UI changes.
//
//  Ids: "vip_2027_02", "pass_<eventId>", "legend_<yearId>", "shop_<week>_<0|1>".
//

import Foundation

struct SkinDef: Identifiable, Equatable {
    var id: String
    /// Species raw value the skin belongs to.
    var species: String
    var art: CardArt
    /// "vip", "pass", "legend", "shop"; v2 catalog skins (skins.json): "catalog".
    var kind: String
    // v2 (docs/09 1.5, docs/10 4.3): skins.json fields; procedural skins keep the defaults.
    var rarity: SkinRarity = .epic
    var slots: SkinSlots = SkinSlots(look: "card")
    var setId: String? = nil
    var nameKey: String = ""
    /// Species the skin equips on (mythic: all 5).
    var allSpecies: [String] = []
    /// Month after launch it appears in the showcase (0 = launch).
    var releaseMonth: Int? = nil
    var palette: [String] = []
    /// Per slot numeric params for the UI renderers (durations ms, sizes in cell fractions, counts).
    var fx: [String: [String: Double]] = [:]
    var sources: [String] = []
    var priceGems: Int? = nil
    var priceBlestki: Int? = nil
    var priceCoins: Int? = nil
    var sellable: Bool = true

    /// Species the skin applies to (`allSpecies`, or the primary species).
    var speciesList: [String] { allSpecies.isEmpty ? [species] : allSpecies }

    /// Localized display name.
    var name: String {
        if kind == "catalog" { return CoreLocale.text(nameKey, fallback: id) }
        switch kind {
        case "vip": return CoreLocale.text("skin.special.vip", fallback: "Club Bug")
        case "pass": return CoreLocale.text("skin.special.pass", fallback: "Platinum Bug")
        case "legend": return CoreLocale.text("skin.special.legend", fallback: "Legend of the Year")
        default: return CoreLocale.text("skin.special.rare", fallback: "Rare Outfit")
        }
    }
}

enum SkinCatalog {
    /// Species skins can be made for (Species.rawValue; GameCore keeps them as strings).
    static let species = ["ant", "longhorn", "bee", "caterpillar", "scarab", "ladybug"]

    private static let palette = ["#7C4DCC", "#2E8B88", "#C8402E", "#D9A441", "#3F6FA8", "#B5523B",
                                  "#4F7F35", "#E0475B", "#1F2A44", "#9A6CC2", "#F2A33A", "#2B5E8C"]
    private static let patterns = ["dots", "stripes", "spots", "zigzag", "stars"]
    private static let accessories = ["crown", "hat", "bow", "glasses", "flower", "horn"]

    /// "yyyy-MM" in the local calendar.
    static func monthKey(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
    }

    /// The VIP skin of the month of `date`.
    static func vipSkinId(for date: Date) -> String {
        "vip_" + monthKey(for: date).replacingOccurrences(of: "-", with: "_")
    }

    static func passSkinId(eventId: String) -> String { "pass_\(eventId)" }
    static func legendSkinId(yearId: String) -> String { "legend_\(yearId)" }

    /// The 2 skins sold for gems this ISO week.
    static func shopSkinIds(now: Date = Date()) -> [String] {
        let cal = Calendar(identifier: .iso8601)
        let c = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)
        let week = String(format: "%04dw%02d", c.yearForWeekOfYear ?? 0, c.weekOfYear ?? 0)
        return ["shop_\(week)_0", "shop_\(week)_1"]
    }

    static func isSkinId(_ id: String) -> Bool {
        if catalogSkin(id) != nil { return true }
        return ["vip_", "pass_", "legend_", "shop_"].contains { id.hasPrefix($0) }
    }

    /// Definition of any skin id: skins.json first, then the procedural ids (nil if unknown).
    static func skin(_ id: String) -> SkinDef? {
        if let def = catalogSkin(id) { return def }
        guard isSkinId(id) else { return nil }
        let h = RaceBots.fnv1a("skin-" + id)
        let kind = String(id.prefix { $0 != "_" })
        let sp = species[Int(h % UInt64(species.count))]
        let c1 = palette[Int((h >> 8) % UInt64(palette.count))]
        var c2 = palette[Int((h >> 16) % UInt64(palette.count))]
        if c2 == c1 { c2 = "#160E0C" }
        let pattern = patterns[Int((h >> 24) % UInt64(patterns.count))]
        let accessory: String
        switch kind {
        case "vip", "legend": accessory = "crown"
        default: accessory = accessories[Int((h >> 32) % UInt64(accessories.count))]
        }
        let eyes = ["round", "sleepy", "big"][Int((h >> 40) % 3)]
        let art = CardArt(shell: c1, shell2: c2, pattern: pattern, eyes: eyes, accessory: accessory,
                          glow: kind != "shop")
        return SkinDef(id: id, species: sp, art: art, kind: kind)
    }
}

// MARK: - Economy: skins

extension Economy {
    func ownsSkin(_ id: String) -> Bool { store.state.ownedSkins.contains(id) }

    var ownedSkinDefs: [SkinDef] { store.state.ownedSkins.compactMap { SkinCatalog.skin($0) } }

    /// Unlocks a skin (rewards). Logs earn_virtual_currency with `skin_<kind>`.
    func unlockSkin(_ id: String, source: EarnSource) {
        guard let def = SkinCatalog.skin(id), !ownsSkin(id) else { return }
        store.update { $0.ownedSkins.append(id) }
        Analytics.log(.earnVirtualCurrency(currency: "skin_\(def.kind == "catalog" ? def.rarity.rawValue : def.kind)",
                                           value: 1, source: source.rawValue))
    }

    /// Gem price of a shop skin (RC `gems_skin_price`).
    var skinPriceGems: Int { max(0, rc.int(.gemsSkinPrice)) }

    /// Buys one of this week's shop skins for gems.
    @discardableResult
    func buySkinWithGems(_ id: String, now: Date = Date()) -> Bool {
        guard SkinCatalog.shopSkinIds(now: now).contains(id), !ownsSkin(id) else { return false }
        guard spend(.gems, skinPriceGems, item: "skin") else { return false }
        unlockSkin(id, source: .exchange)
        return true
    }
}
