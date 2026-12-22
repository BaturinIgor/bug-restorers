//
//  ShopFix.swift
//  UI
//
//  Review round 8 (shop): painted shop backdrop with a dark vignette, tabs sized to their labels, honest value
//  badges computed from the base prices, the personalised hero offer at the front of the shop (recent fails ->
//  boss / lives bundle, low lives -> unlimited lives, one card left in a set -> packs / joker, low coins ->
//  coins, otherwise a daily rotation of "Popular" / "Best value") and a compact contents grid whose card
//  packs carry their own "%" odds chip (odds only on the random item).
//  Existing products and strings only.
//

import SwiftUI
import StoreKit

// MARK: - Backdrop

/// Painted shop room (UIArt bg_shop) under a dark vignette, so glossy tiles read on it.
struct ShopBackdrop: View {
    var body: some View {
        ZStack {
            MuseumBackground(scene: UIKitArt.has("bg_shop") ? "bg_shop" : nil)
            RadialGradient(colors: [Color.black.opacity(0.15), Color.black.opacity(0.62)],
                           center: .center, startRadius: 80, endRadius: 520)
                .ignoresSafeArea()
            LinearGradient(colors: [Color.black.opacity(0.45), .clear, Color.black.opacity(0.5)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Tabs sized to their labels

/// One row of tabs: each tab gets its ideal (label) width plus an equal share of the free space; when the
/// labels together are wider than the row, widths shrink in proportion (the labels then scale down a little).
struct ShopTabsLayout: Layout {
    var spacing: CGFloat = 6

    private func widths(_ subviews: Subviews, total: CGFloat) -> [CGFloat] {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width }
        let free = max(0, total - spacing * CGFloat(max(0, subviews.count - 1)))
        let sum = ideal.reduce(0, +)
        guard sum > 0, !subviews.isEmpty else { return ideal }
        // Equal columns whenever every label fits its equal share: the tabs look like one even row and no tab
        // changes width with the selection. Only labels too long for an equal share get a larger column.
        let equal = free / CGFloat(subviews.count)
        if (ideal.max() ?? 0) <= equal {
            return ideal.map { _ in equal }
        }
        if sum <= free {
            let extra = (free - sum) / CGFloat(subviews.count)
            return ideal.map { $0 + extra }
        }
        return ideal.map { $0 * free / sum }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width }
        let total = proposal.width ?? (ideal.reduce(0, +) + spacing * CGFloat(max(0, subviews.count - 1)))
        let w = widths(subviews, total: total)
        let h = zip(subviews, w).map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }.max() ?? 0
        return CGSize(width: total, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let w = widths(subviews, total: bounds.width)
        var x = bounds.minX
        for (s, width) in zip(subviews, w) {
            s.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading,
                    proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width + spacing
        }
    }
}

// MARK: - Value badges (real data)

/// What a product is worth at the shop's own base prices (the smallest gem / coin pack, the rare-pack bundle
/// per pack and the gem price of each booster) compared with its price. Unlimited lives are not counted,
/// so the badge never overstates.
@MainActor
enum ShopValue {
    private static var usdPerGem: Double {
        ProductID.gemsXS.fallbackPriceUSD / Double(max(1, ProductID.gemsXS.gemsAmount))
    }

    private static var usdPerCoin: Double {
        ProductID.coinsS.fallbackPriceUSD / Double(max(1, ProductID.coinsS.contents.coins))
    }

    private static func usdPerPack(_ p: PackType) -> Double {
        guard p == .rare else { return 0 }
        return ProductID.packRare.fallbackPriceUSD / Double(max(1, ProductID.packRare.contents.packCount(.rare)))
    }

    /// Base-price value of a reward in USD.
    static func usd(_ r: RewardBundle) -> Double {
        var v = Double(r.coins) * usdPerCoin + Double(r.gems) * usdPerGem
        for b in BoosterID.allCases where r.boosterCount(b) > 0 {
            v += Double(r.boosterCount(b) * Economy.shared.boosterPriceGems(b)) * usdPerGem
        }
        for p in PackType.allCases where r.packCount(p) > 0 {
            v += Double(r.packCount(p)) * usdPerPack(p)
        }
        // Unlimited lives at the shop's own rate (lives_unlimited_1h: $0.99 for 60 min); the starter's 2 h of
        // them counted as $0 before (review round 10).
        if r.unlimitedLivesMinutes > 0 {
            let base = ProductID.livesUnlimited1h
            v += Double(r.unlimitedLivesMinutes) * base.fallbackPriceUSD / Double(max(1, base.contents.unlimitedLivesMinutes))
        }
        return v
    }

    /// Contents value at base prices divided by the price (1 = no saving); 0 when not applicable.
    static func ratio(_ p: ProductID) -> Double {
        let price = p.fallbackPriceUSD
        guard price > 0, !p.contents.isEmpty, !p.isGemPack else { return 0 }
        return usd(p.contents) / price
    }

    /// "+200%" value over the price, rounded down to tens (never overstated); nil below +30%.
    static func valuePercent(_ p: ProductID) -> Int? {
        let r = ratio(p)
        guard r > 1 else { return nil }
        let pct = Int(((r - 1) * 100).rounded(.down)) / 10 * 10
        return pct >= 30 ? pct : nil
    }

    /// Crossed-out "worth" price in the storefront currency: the StoreKit price times the base-price ratio
    /// (rounded down). Nil before StoreKit prices load (never a hard-coded USD price) or without a saving.
    static func worthPrice(_ p: ProductID) -> String? {
        guard valuePercent(p) != nil, let product = StoreService.shared.products[p] else { return nil }
        let price = NSDecimalNumber(decimal: product.price).doubleValue
        let v = price * ratio(p)
        guard v > 0 else { return nil }
        // A store price point, never "$6.08" (review round 10): the highest x.99 at or below the worth
        // ($6.08 -> $5.99); in a currency without cents (599 RUB, 980 JPY) the highest ...9 / ...90 below it.
        let point: Double
        if price.rounded(.down) != price {
            point = (v + 0.01).rounded(.down) - 0.01
        } else if v >= 1_000 {
            point = (v / 100).rounded(.down) * 100 - 10
        } else if v >= 100 {
            point = (v / 10).rounded(.down) * 10 - 1
        } else {
            point = v.rounded(.down)
        }
        guard point > price else { return nil }
        return product.priceFormatStyle.format(Decimal(point))
    }

    /// "+25%" (gem packs: their own bonus), "x3" when the contents are worth 2x or more of the price,
    /// "+38%" from +10%; nil otherwise (base packs, flags, subscriptions).
    static func badge(_ p: ProductID) -> String? {
        if p.isGemPack { return p.gemsBonusPercent > 0 ? "+\(p.gemsBonusPercent)%" : nil }
        let price = p.fallbackPriceUSD
        guard price > 0, !p.contents.isEmpty else { return nil }
        let ratio = usd(p.contents) / price
        if ratio >= 2 { return "x\(Int(ratio))" }
        let pct = Int(((ratio - 1) * 100).rounded(.down))
        return pct >= 10 ? "+\(pct)%" : nil
    }
}

// MARK: - Personalised hero offer

struct ShopHeroOffer: Equatable {
    enum Reason: String { case fail, lives, first, album, coins, rotation }

    let product: ProductID
    let reason: Reason
    /// Ribbon over the card (existing offer / tag strings).
    let ribbon: String
    let tint: ShopTint
    /// The offer rotates at local midnight: the countdown runs to it.
    let ends: Date

    /// The most relevant existing product for this player right now (nil: nothing to offer).
    @MainActor
    static func pick(now: Date = Date(), gemsRevealed: Bool, packsRevealed: Bool) -> ShopHeroOffer? {
        let economy = Economy.shared
        let store = StoreService.shared
        let state = SaveStore.shared.state
        let cal = Calendar.current
        let ends = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) ?? now.addingTimeInterval(86_400)

        // 1. A run of fails: the boss bundle (boosters + unlimited lives) when it is on sale, else unlimited lives.
        if state.failStreak >= 2 {
            let p: ProductID = store.isProductEnabled(.offerBossS) ? .offerBossS : .livesUnlimited1h
            // Round 14: unlimited lives are not sold on a full bar (RC lives_full_sale_guard): then the next reason.
            if store.canPurchase(p) {
                return ShopHeroOffer(product: p, reason: .fail, ribbon: L("offer.fail_streak"), tint: .purple, ends: ends)
            }
        }
        // 2. Out of lives (or the last one).
        if !economy.hasUnlimitedLives && economy.lives <= 1 {
            return ShopHeroOffer(product: .livesUnlimited1h, reason: .lives, ribbon: L("offer.lives_out"),
                                 tint: .purple, ends: ends)
        }
        // 3. Never paid yet (starter bought-out or expired): the cheapest existing pack as a first deal
        //    (gem pack with its x2 first-purchase bonus once gems are revealed, else the small coin pack).
        if !state.isPayer {
            let p: ProductID = gemsRevealed && store.firstPurchaseBonusAvailable(.gemsXS) ? .gemsXS : .coinsS
            return ShopHeroOffer(product: p, reason: .first, ribbon: L("offer.starter"), tint: .gold, ends: ends)
        }
        // 4. One card left in an album set: packs (joker bundle for a 4-5 star card when it is on sale).
        if packsRevealed, let missing = Album.shared.lastMissingCards().first {
            let p: ProductID = missing.rarity >= 4 && store.isProductEnabled(.jokerBundle) ? .jokerBundle : .packRare
            return ShopHeroOffer(product: p, reason: .album, ribbon: L("offer.set_last_card"), tint: .blue, ends: ends)
        }
        // 5. Short of coins.
        if economy.coins < 500 {
            return ShopHeroOffer(product: .coinsM, reason: .coins, ribbon: L("offer.low_coins"), tint: .gold, ends: ends)
        }
        // 6. Daily rotation of "Popular" / "Best value".
        var list: [(ProductID, String, ShopTint)] = []
        if gemsRevealed {
            list.append((.gemsM, L("shop.gems.popular"), .blue))
            list.append((.gemsXXL, L("vip.best_value"), .purple))
        } else {
            list.append((.coinsL, L("shop.gems.popular"), .gold))
            list.append((.coinsXL, L("vip.best_value"), .gold))
        }
        if packsRevealed { list.append((.packRare, L("shop.gems.popular"), .blue)) }
        let day = cal.ordinality(of: .day, in: .era, for: now) ?? 0
        let pick = list[((day % list.count) + list.count) % list.count]
        return ShopHeroOffer(product: pick.0, reason: .rotation, ribbon: pick.1, tint: pick.2, ends: ends)
    }
}

// MARK: - Contents grid

/// A bundle's contents as a fixed-column grid of painted icons + amounts (never wider than the card, amounts
/// shrink a little instead of "…"). Card packs carry a small "%" chip that opens their odds (loot-box rule:
/// the odds sit on the random item itself, not on the whole bundle).
struct ShopContentsGrid: View {
    let reward: RewardBundle
    var columns: Int = 4
    var iconSize: CGFloat = 28
    var textColor: Color = Theme.ink

    var body: some View {
        let items = reward.displayItems
        let n = max(1, min(columns, items.count))
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: n), spacing: 6) {
            ForEach(items) { item in cell(item) }
        }
    }

    private func cell(_ item: RewardItem) -> some View {
        HStack(spacing: 3) {
            RewardItemIcon(item: item, size: iconSize)
                .frame(width: iconSize + 4, height: iconSize + 4)
                .overlay(alignment: .bottomTrailing) {
                    if let p = packType(item) {
                        PackOddsChip(type: p).offset(x: 6, y: 6)
                    }
                }
            Text(item.amount)
                .font(Theme.display(max(13, iconSize * 0.62)))
                .foregroundColor(textColor)
                .monospacedDigit()
                .lineLimit(1)
                // ar/ja starter pack showed "2,0…" at 0.7 (audit 4.7 / 14): the number wins the width, then shrinks.
                .minimumScaleFactor(0.5)
                .allowsTightening(true)
                .layoutPriority(1)
        }
        .frame(maxWidth: .infinity)
    }

    private func packType(_ item: RewardItem) -> PackType? {
        guard item.id.hasPrefix("pack_") else { return nil }
        return PackType(rawValue: String(item.id.dropFirst(5)))
    }
}

/// Small round "%" stamp on a card pack: opens the odds sheet of that pack type.
struct PackOddsChip: View {
    let type: PackType
    @State private var shown = false

    var body: some View {
        Button {
            Album.shared.logOddsView(type)
            shown = true
        } label: {
            Text("%")
                .font(Theme.display(12))
                .foregroundColor(Theme.ink)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Theme.goldGradient))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 1.2))
                .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L("pack.odds")))
        .sheet(isPresented: $shown) { PackOddsSheet(types: [type]) }
    }
}

// MARK: - Countdown pill

/// Red countdown pill with the painted clock (offer timers).
struct ShopCountdownPill: View {
    let until: Date
    var fontSize: CGFloat = 14

    var body: some View {
        HStack(spacing: 4) {
            TrackRewardCell.badgeArt("ui_badge_clock", fallback: "clock.fill", color: Theme.red)
                .scaleEffect(0.85)
            TimerLabel(until: until, font: Theme.display(fontSize), color: .white, systemImage: nil)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.leading, 4)
        .padding(.trailing, 10)
        .padding(.vertical, 2)
        .background(Capsule().fill(LinearGradient(colors: [Theme.red.opacity(0.85), Theme.red], startPoint: .top, endPoint: .bottom)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.7), lineWidth: 1))
    }
}

// MARK: - Personalised hero card

/// Hero card of the personalised offer on the wood / gold stage: ribbon, painted art on a glow with the value
/// stamp, name, contents (or the short description), countdown, value ribbon and the anchored buy row.
struct ShopHeroOfferCard: View {
    let offer: ShopHeroOffer
    var artSize: CGFloat = 96

    var body: some View {
        let p = offer.product
        let grid = p.contents.displayItems.count > 1
        VStack(spacing: 8) {
            KitRibbon(title: offer.ribbon, fontSize: 18)
                .padding(.top, -34)
            HStack(spacing: 10) {
                ShopOfferArt(product: p, art: ShopOfferArt.art(for: p), side: artSize, oddsChip: !grid)
                    .overlay(alignment: .topLeading) {
                        // The stamp only where the value ribbon below is not shown (gem packs: their bonus).
                        if ShopValue.valuePercent(p) == nil, let badge = ShopValue.badge(p) {
                            ShopValueBadge(text: badge, color: Theme.green, size: 44).directionalOffset(x: -8, y: -6)
                        }
                    }
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("product.\(p.rawValue)"))
                        .font(Theme.heading(20))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.5), radius: 0, y: 1.5)
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                        .fixedSize(horizontal: false, vertical: true)
                    if grid {
                        ShopContentsGrid(reward: p.contents, columns: 2, iconSize: 22, textColor: .white)
                    } else {
                        Text(L("product.\(p.rawValue).desc"))
                            .font(Theme.font(13, .bold))
                            .foregroundColor(Color.white.opacity(0.92))
                            .lineLimit(2)
                            .minimumScaleFactor(0.92)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: 6) {
                        ShopCountdownPill(until: offer.ends, fontSize: 13)
                        if let pct = ShopValue.valuePercent(p) { ShopValueRibbon(percent: pct, fontSize: 13) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            ShopAnchoredBuy(product: p, placement: "shop_hero_\(offer.reason.rawValue)")
        }
        .padding(.top, 8)
        .shopStage()
        .padding(.top, 16)
    }
}

// MARK: - Upsell strip

/// Slim upsell under the hero: season pass gold track or the Restorers Club (opens it / its tab).
struct ShopUpsellStrip: View {
    let art: String
    let title: String
    let subtitle: String
    let tint: ShopTint
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                // Round medallion on a soft round glow (the square sunburst read as a dark box behind it).
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [Color(hex: "#FFF3B0").opacity(0.75), Color(hex: "#FFF3B0").opacity(0)],
                                             center: .center, startRadius: 4, endRadius: 28))
                        .frame(width: 56, height: 56)
                    if UIKitArt.has(art) {
                        KitImage(name: art)
                            .frame(width: 46, height: 46)
                            .clipShape(Circle())
                            .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                    } else {
                        VIPBadge(size: 14)
                    }
                }
                .frame(width: 50, height: 46)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(Theme.heading(16))
                        .foregroundColor(tint.text)
                        .shadow(color: tint.text == .white ? .black.opacity(0.4) : .clear, radius: 0, y: 1)
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(subtitle)
                        .font(Theme.font(12, .bold))
                        .foregroundColor(tint.text.opacity(0.9))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 4)
                if UIKitArt.has("ui_round_play") {
                    KitImage(name: "ui_round_play").frame(width: 30, height: 30).flipsForRightToLeftLayoutDirection(true)
                } else {
                    Image(systemName: "chevron.forward").font(.system(size: 15, weight: .heavy)).foregroundColor(tint.text)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .glossyTile(tint, cornerRadius: 16)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Theatrical offer stage (wood + gold)

extension View {
    /// Painted wooden frame (ui_panel_popup 9-slice) with a deep velvet stage inside and a gold inner rim:
    /// the hero offer matches the brown / gold shop instead of a flat purple tile.
    @ViewBuilder
    func shopStage(cornerRadius: CGFloat = 16, rim: CGFloat = 22) -> some View {
        let inner = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let velvet = inner
            .fill(RadialGradient(colors: [Color(hex: "#8E2E36"), Color(hex: "#5A1A22"), Color(hex: "#34100F")],
                                 center: .top, startRadius: 10, endRadius: 360))
            .overlay(inner.strokeBorder(Theme.goldFrameGradient, lineWidth: 2.5))
            .overlay(inner.strokeBorder(Color.black.opacity(0.35), lineWidth: 1).padding(2.5))
        if UIKitArt.has("ui_panel_popup") {
            self
                .padding(rim)
                .background(
                    ZStack {
                        SlicedArt(name: "ui_panel_popup", caps: KitPanel.popup.caps, scale: KitPanel.popup.scale)
                        velvet.padding(14)
                    }
                )
                .shadow(color: Color.black.opacity(0.45), radius: 8, y: 4)
        } else {
            self
                .padding(rim)
                .background(
                    ZStack {
                        RoundedRectangle(cornerRadius: cornerRadius + 6, style: .continuous)
                            .fill(LinearGradient(colors: [Color(hex: "#8A5A33"), Color(hex: "#5B3519")],
                                                 startPoint: .top, endPoint: .bottom))
                        velvet.padding(14)
                    }
                )
                .overlay(RoundedRectangle(cornerRadius: cornerRadius + 6, style: .continuous)
                    .strokeBorder(Theme.goldFrameGradient, lineWidth: 3))
                .shadow(color: Color.black.opacity(0.45), radius: 8, y: 4)
        }
    }
}

/// Price anchor: the base-price worth crossed out in red, next to the real price on the buy button.
struct ShopWorthPrice: View {
    let worth: String
    var fontSize: CGFloat = 17

    var body: some View {
        Text(worth)
            .font(Theme.display(fontSize))
            .foregroundColor(Color.white.opacity(0.75))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .overlay(
                Capsule().fill(Theme.red).frame(height: 2.5)
                    .rotationEffect(.degrees(-12))
                    .shadow(color: .black.opacity(0.4), radius: 0, y: 1)
            )
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityHidden(true)
    }
}

/// "+200% value" slanted gold ribbon (numbers computed by ShopValue from base prices).
struct ShopValueRibbon: View {
    let percent: Int
    var fontSize: CGFloat = 15

    var body: some View {
        Text(LF("shop.value_more", percent))
            .font(Theme.display(fontSize))
            .foregroundColor(Theme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(Theme.goldGradient)
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.85), lineWidth: 1.5))
                    .shadow(color: .black.opacity(0.4), radius: 2, y: 2)
            )
            .rotationEffect(.degrees(-6))
    }
}

/// Price row of an offer: crossed-out worth + the buy button (the worth hides until StoreKit prices load).
struct ShopAnchoredBuy: View {
    let product: ProductID
    let placement: String
    var compact = false

    var body: some View {
        HStack(spacing: 10) {
            if let worth = ShopValue.worthPrice(product) {
                ShopWorthPrice(worth: worth, fontSize: compact ? 15 : 18)
            }
            BuyButton(product: product, placement: placement)
                .juiceGlint(true, period: 3)
        }
    }
}

/// Painted art of an offer on a round glow, with the "%" odds chip on it when the offer holds card packs.
struct ShopOfferArt: View {
    let product: ProductID
    let art: String?
    let side: CGFloat
    var pulse = true
    /// False when a contents grid next to the art already carries the pack's "%" chip.
    var oddsChip = true

    var body: some View {
        ZStack {
            ShopGlow().frame(width: side * 1.5, height: side * 1.4).clipShape(Circle())
            if let art {
                KitImage(name: art)
                    .frame(width: side, height: side)
                    .shadow(color: Color(hex: "#FFC94A").opacity(0.8), radius: 12)
            } else {
                SymbolArt(product.symbolName, art: product.artName, size: side * 0.55, color: Theme.goldLight, weight: .bold)
            }
        }
        .frame(width: side, height: side)
        .juicePulse(pulse, amount: 0.03, period: 2.0)
        .overlay(alignment: .bottomTrailing) {
            // Loot-box rule: the odds sit on the random item itself.
            if oddsChip, let pack = PackType.allCases.first(where: { product.contents.packCount($0) > 0 }) {
                PackOddsChip(type: pack).directionalOffset(x: 6, y: 6)
            }
        }
    }

    /// Painted art for any shop product (offer chests, coin / gem piles, packs, hearts).
    static func art(for p: ProductID) -> String? {
        var c: [String] = []
        if p == .starterPack { c += ["ui_chest_gold_open", "ui_chest_gold", "it_pack_gold"] }
        if let coin = ProductTile.coinArt(p) { c.append(coin) }
        if p.isGemPack, let i = ProductID.gemPacks.firstIndex(of: p) { c.append("gems_\(i + 1)") }
        switch p {
        case .packRare: c += ["ui_bundle_album", "ui_pack_purple", "it_pack_blue"]
        case .livesUnlimited1h: c.append("it_heart_infinite")
        case .offerBossS, .offerBossM, .offerBossL: c += ["ui_bundle_rescue", "ui_chest_gold_open", "ui_chest_gold"]
        case .jokerBundle: c += ["ui_bundle_album", "it_pack_gold", "medal_cards"]
        default: break
        }
        if let a = p.artName { c.append(a) }
        return c.first { UIKitArt.has($0) }
    }
}

/// Compact hero banner under the gem packs (Gems tab): stage card with the art, name, countdown, value
/// ribbon and the anchored price; the full theatrical card is the next pager page.
struct ShopOfferBanner: View {
    let product: ProductID
    let ribbon: String
    let ends: Date?
    let placement: String

    var body: some View {
        HStack(spacing: 10) {
            ShopOfferArt(product: product, art: ShopOfferArt.art(for: product), side: 62, pulse: false)
                .overlay(alignment: .topLeading) {
                    if let badge = ShopValue.badge(product) {
                        ShopValueBadge(text: badge, color: Theme.green, size: 34).directionalOffset(x: -10, y: -10)
                    }
                }
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    // Review round 10: was ~10 pt after shrinking; two lines at >= 12 pt (16 x 0.75) instead.
                    Text(ribbon)
                        .font(Theme.heading(16))
                        .foregroundColor(Theme.goldLight)
                        .shadow(color: .black.opacity(0.5), radius: 0, y: 1.5)
                        .labelLines(ribbon, 2, minScale: 0.75)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if let ends { ShopCountdownPill(until: ends, fontSize: 13) }
                }
                ShopAnchoredBuy(product: product, placement: placement, compact: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .shopStage(cornerRadius: 12, rim: 18)
    }
}
