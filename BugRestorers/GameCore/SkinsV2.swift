//
//  SkinsV2.swift
//  GameCore
//
//  docs/09 1.5 + docs/10 4.3-4.7: the skin catalog of Resources/skins.json (tools/skins_content.py):
//  rarities, the 7 slots (look, run, bite, trail, sfx, feast, idle) with named presets and numeric fx params,
//  sets with cosmetic bonuses, legendary frames and pedestals, the mythic Leonardo (all 5 species).
//

import Foundation

enum SkinRarity: String, Codable, CaseIterable, Comparable {
    case common, rare, epic, legendary, mythic

    var order: Int { SkinRarity.allCases.firstIndex(of: self) ?? 0 }
    static func < (a: SkinRarity, b: SkinRarity) -> Bool { a.order < b.order }
    /// Theme color of the rarity ribbon (docs/10 4.8.2).
    var colorHex: String {
        switch self {
        case .common: return "#C9B49A"
        case .rare: return "#5B9BD5"
        case .epic: return "#9A6CC2"
        case .legendary: return "#F2C14E"
        case .mythic: return "#FF6FD8"
        }
    }
}

/// Preset names per slot (nil = the species default).
struct SkinSlots: Codable, Equatable {
    var look: String
    var run: String? = nil
    var bite: String? = nil
    var trail: String? = nil
    var sfx: String? = nil
    var feast: String? = nil
    var idle: String? = nil
}

struct SkinSetDef: Equatable, Identifiable {
    let id: String
    let nameKey: String
    let skinIds: [String]
    /// 3 of 5: visitors' costume theme.
    let bonus3: String
    let bonus5Feast: String?
    let bonus5Decor: String?
    let bonus5Frame: String?
}

/// Showcase kinds (docs/10 4.8.1 filters).
enum ShowcaseKind: String, CaseIterable {
    case skin, frame, pedestal, goldenDecor = "golden_decor", setRest = "set_rest"
}

struct CosmeticDef: Equatable, Identifiable {
    let id: String
    let kind: ShowcaseKind
    let nameKey: String
    let rarity: SkinRarity
    let priceGems: Int?
    let priceBlestki: Int?
    let releaseMonth: Int
    let fx: [String: Double]
    let sellable: Bool
}

// MARK: - File

struct SkinsFile: Codable {
    struct Skin: Codable {
        var id: String
        var species: String
        var allSpecies: [String]
        var rarity: SkinRarity
        var nameKey: String
        var setId: String?
        var releaseMonth: Int?
        var slots: SkinSlots
        var palette: [String]
        var fx: [String: [String: Double]]
        var sources: [String]
        var priceGems: Int?
        var priceBlestki: Int?
        var priceCoins: Int?
        var sellable: Bool
        enum CodingKeys: String, CodingKey {
            case id, species, rarity, slots, palette, fx, sources, sellable
            case allSpecies = "all_species"
            case nameKey = "name_key"
            case setId = "set_id"
            case releaseMonth = "release_month"
            case priceGems = "price_gems"
            case priceBlestki = "price_blestki"
            case priceCoins = "price_coins"
        }
    }
    struct SetDef: Codable {
        var id: String
        var nameKey: String
        var skinIds: [String]
        var bonus3: String
        var bonus5Feast: String?
        var bonus5Decor: String?
        var bonus5Frame: String?
        enum CodingKeys: String, CodingKey {
            case id, bonus3
            case nameKey = "name_key"
            case skinIds = "skin_ids"
            case bonus5Feast = "bonus5_feast"
            case bonus5Decor = "bonus5_decor"
            case bonus5Frame = "bonus5_frame"
        }
    }
    struct Cosmetic: Codable {
        var id: String
        var kind: String
        var nameKey: String
        var rarity: SkinRarity
        var releaseMonth: Int
        var priceGems: Int?
        var priceBlestki: Int?
        var fx: [String: Double]
        var sellable: Bool
        enum CodingKeys: String, CodingKey {
            case id, kind, rarity, fx, sellable
            case nameKey = "name_key"
            case releaseMonth = "release_month"
            case priceGems = "price_gems"
            case priceBlestki = "price_blestki"
        }
    }
    var skins: [Skin]
    var sets: [SetDef]
    var cosmetics: [Cosmetic]

    static let bundled: SkinsFile? = {
        guard let url = Bundle.main.url(forResource: "skins", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(SkinsFile.self, from: data)
    }()
}

// MARK: - Catalog

extension SkinCatalog {
    private static let catalogById: [String: SkinDef] = {
        var out: [String: SkinDef] = [:]
        for s in SkinsFile.bundled?.skins ?? [] { out[s.id] = makeDef(s) }
        return out
    }()

    static func makeDef(_ s: SkinsFile.Skin) -> SkinDef {
        let c1 = s.palette.first ?? "#7C4DCC"
        let c2 = s.palette.count > 1 ? s.palette[1] : "#160E0C"
        let pattern: String
        switch s.slots.look {
        case "starry", "astronomer_scarab", "codex_sketch": pattern = "stars"
        case "clockwork", "faberge", "pharaoh_scarab": pattern = "spots"
        case "phoenix", "jade_dragon": pattern = "zigzag"
        case "crystal", "stained_bee", "ice_longhorn": pattern = "stripes"
        default: pattern = "dots"
        }
        let accessory = s.rarity >= .legendary ? "crown" : (s.rarity == .epic ? "hat" : "bow")
        let art = CardArt(shell: c1, shell2: c2, pattern: pattern, eyes: s.rarity >= .legendary ? "big" : "round",
                          accessory: accessory, glow: s.rarity >= .epic)
        var def = SkinDef(id: s.id, species: s.species, art: art, kind: "catalog")
        def.rarity = s.rarity
        def.slots = s.slots
        def.setId = s.setId
        def.nameKey = s.nameKey
        def.allSpecies = s.allSpecies
        def.releaseMonth = s.releaseMonth
        def.palette = s.palette
        def.fx = s.fx
        def.sources = s.sources
        def.priceGems = s.priceGems
        def.priceBlestki = s.priceBlestki
        def.priceCoins = s.priceCoins
        def.sellable = s.sellable
        return def
    }

    /// A skins.json skin by id.
    static func catalogSkin(_ id: String) -> SkinDef? { catalogById[id] }

    /// Review round 13: a legendary / mythic skin without its own painted sprite (it would look like the plain
    /// species with a hue turn). Such a skin is not sold or offered until its art is in; owners keep it.
    static func artPending(_ s: SkinDef) -> Bool {
        s.rarity >= .legendary && !BugSprites.datedIds(s.id).contains { BugSprites.has($0) }
    }

    /// A sellable skin held back from every shop path (showcase, hero, set rest, dream) because its art is pending.
    static func saleBlocked(_ s: SkinDef) -> Bool { s.sellable && artPending(s) }

    /// Round 14: a frame / pedestal whose own painted PNG is not bundled yet (`ShowcaseArt`: sc_stained, sc_vine,
    /// sc_musicbox, sc_cloud, sc_golden_family). It would be drawn by code, so it is not sold or given as a prize.
    static func artPending(_ c: CosmeticDef) -> Bool {
        (c.kind == .frame || c.kind == .pedestal) && !ShowcaseArt.hasOwnArt(id: c.id, kind: c.kind)
    }

    /// A sellable frame / pedestal held back from the showcase and the fame rewards until its art is in. It comes
    /// back by itself once the PNG is in Resources/UIArt. Owners keep theirs; unsellable gifts ("Golden family",
    /// the throne) are never blocked.
    static func saleBlocked(_ c: CosmeticDef) -> Bool { c.sellable && artPending(c) }

    /// Every skins.json skin, in file order.
    static var all: [SkinDef] { (SkinsFile.bundled?.skins ?? []).compactMap { catalogById[$0.id] } }

    static var sets: [SkinSetDef] {
        (SkinsFile.bundled?.sets ?? []).map {
            SkinSetDef(id: $0.id, nameKey: $0.nameKey, skinIds: $0.skinIds, bonus3: $0.bonus3, bonus5Feast: $0.bonus5Feast,
                       bonus5Decor: $0.bonus5Decor, bonus5Frame: $0.bonus5Frame)
        }
    }

    static var cosmetics: [CosmeticDef] {
        (SkinsFile.bundled?.cosmetics ?? []).map {
            CosmeticDef(id: $0.id, kind: ShowcaseKind(rawValue: $0.kind) ?? .frame, nameKey: $0.nameKey, rarity: $0.rarity,
                        priceGems: $0.priceGems, priceBlestki: $0.priceBlestki, releaseMonth: $0.releaseMonth, fx: $0.fx,
                        sellable: $0.sellable)
        }
    }

    static var frames: [CosmeticDef] { cosmetics.filter { $0.kind == .frame } }
    static var pedestals: [CosmeticDef] { cosmetics.filter { $0.kind == .pedestal } }
    static func cosmetic(_ id: String) -> CosmeticDef? { cosmetics.first { $0.id == id } }

    /// Cosmetic bonus of a set for the owned count (3 of 5: costumes; 5 of 5: feast, decor, frame).
    static func setBonus(_ setId: String, owned: [String]) -> (visitorsCostume: Bool, feast: String?, decor: String?, frame: String?) {
        guard let set = sets.first(where: { $0.id == setId }) else { return (false, nil, nil, nil) }
        let n = set.skinIds.filter { owned.contains($0) }.count
        let full = n >= set.skinIds.count
        return (n >= 3, full ? set.bonus5Feast : nil, full ? set.bonus5Decor : nil, full ? set.bonus5Frame : nil)
    }
}

extension SkinCatalog {
    /// Set bonus for the player's owned skins (API.md form).
    @MainActor
    static func setBonus(_ setId: String) -> (visitorsCostume: Bool, feast: String?, decor: String?, frame: String?) {
        setBonus(setId, owned: SaveStore.shared.state.ownedSkins)
    }
}

extension CoreLocale {
    /// Localized string of a key from Localizable.xcstrings, or `fallback` when missing.
    static func text(_ key: String, fallback: String) -> String {
        lookup(key) ?? fallback
    }
}

// MARK: - Theme.Skins (docs/10 4.4: every skin colour is a constant here)

enum SkinColors {
    static let starryShell = ["#1B2A6B", "#2E4FA3"]
    static let starrySwirls = ["#F4D35E", "#9EC3E6", "#FFFFFF"]
    static let starryStar = "#FFF3B0"
    static let starryHead = "#14204F"
    static let clockworkBrass = ["#E2B85A", "#B8892E", "#7A5A1C"]
    static let clockworkGear = "#6B4E16"
    static let clockworkRivet = "#E8C877"
    static let clockworkHands = "#3B2A10"
    static let crystalFacets = ["#E8F7FF", "#B9E3F7", "#8CC8E8"]
    static let crystalWingEdge = "#CFEFFF"
    static let phoenixEmbers = ["#FFD166", "#F25C05", "#8C1C13"]
    static let phoenixFeather = "#F2C14E"
    static let fabergeEnamel = "#1F5FA8"
    static let fabergeGuilloche = "#3D7FD0"
    static let fabergeGold = ["#E3B341", "#F7DC8A"]
    static let fabergeGems = ["#E0115F", "#50C878", "#FFFFFF"]
    static let leonardo = ["#E8D9B5", "#6B4A2B", "#7A1F1F", "#F2C14E"]
    static let curtain = "#8E1B2B"
    static let legendaryRibbon = "#F2C14E"
}
