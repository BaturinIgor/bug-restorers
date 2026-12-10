//
//  ShopView.swift
//  UI
//
//  shop, organised in tabs: Gems (gem packs with bonus %, first purchase x2, gem sinks:
//  skins of the week, lives), Coins (coin packs, gold for gems, starter offer), Packs (rare
//  packs, unlimited lives, no_ads, boosters for coins or gems), VIP (Restorers Club paywall)
//  and Passes (season pass, monthly pass, yearly album). "Restore purchases" on every tab.
//  The initial tab follows `source` ("topbar_gems" / "gems_short" -> Gems, "vip..." -> VIP,
//  "pass..." -> Passes).
//  The offer popup is in OfferPopup.swift.
//  Round 3 (progressive shop, RC `shop_reveal_levels`): levels 1-9 only Coins (+ starter offer), 10+ Packs,
//  25+ Gems, 40+ VIP and Passes (tabs with something the player owns stay); at most `shop_tab_max_items` (8)
//  products per tab, the rest behind "More"; weekly VIP, platinum, monthly pass and yearly album behind RC flags.
//

import SwiftUI

enum ShopTab: String, CaseIterable, Identifiable {
    case gems, coins, packs, vip, passes
    var id: String { rawValue }
    var title: String { L("shop.tab.\(rawValue)") }

    var symbol: String {
        switch self {
        case .gems: return "diamond.fill"
        case .coins: return "dollarsign.circle.fill"
        case .packs: return "rectangle.stack.fill"
        case .vip: return "crown.fill"
        case .passes: return "ticket.fill"
        }
    }

    var art: String {
        switch self {
        case .gems: return "it_gem"
        case .coins: return "it_coin"
        case .packs: return "it_pack_gold"
        case .vip: return "it_icon_crown"
        case .passes: return "it_icon_calendar"
        }
    }

    /// Round 3: tabs revealed by the max level reached (see `ShopReveal`).
    static func visible(maxLevel: Int, reveal: ShopReveal, vipEnabled: Bool, isVIP: Bool,
                        ownsPassItems: Bool) -> [ShopTab] {
        allCases.filter { t in
            switch t {
            case .coins: return true
            case .packs: return reveal.packsOpen(maxLevel: maxLevel)
            case .gems: return reveal.gemsOpen(maxLevel: maxLevel)
            case .vip: return isVIP || (vipEnabled && reveal.vipPassesOpen(maxLevel: maxLevel))
            case .passes: return ownsPassItems || reveal.vipPassesOpen(maxLevel: maxLevel)
            }
        }
    }

    static func initial(for source: String) -> ShopTab {
        if source.contains("gems") { return .gems }
        if source.contains("vip") { return .vip }
        if source.contains("pass") { return .passes }
        if source.contains("coins") || source == "lives_empty" || source == "fail" { return .coins }
        return .gems
    }
}

struct ShopView: View {
    let source: String
    let onClose: (() -> Void)?

    @ObservedObject private var storeService = StoreService.shared
    @ObservedObject private var economy = Economy.shared
    @ObservedObject private var save = SaveStore.shared
    @ObservedObject private var events = LiveEvents.shared
    @ObservedObject private var passes = Passes.shared
    @State private var tab: ShopTab
    @State private var restoring = false
    @State private var showMonthly = false
    @State private var showYear = false
    /// Tabs whose "More" was tapped (round 3: max `shop_tab_max_items` products per tab).
    @State private var expanded: Set<ShopTab> = []

    init(source: String, onClose: (() -> Void)?) {
        self.source = source
        self.onClose = onClose
        _tab = State(initialValue: ShopTab.initial(for: source))
    }

    private var rc: RemoteConfigService { RemoteConfigService.shared }

    private var reveal: ShopReveal { rc.json(.shopRevealLevels, as: ShopReveal.self) ?? ShopReveal() }

    /// Bought / claimable pass content keeps the Passes tab visible below the reveal level.
    private var ownsPassItems: Bool {
        let gold = events.activePass.map { events.hasGoldTrack($0) } ?? false
        return gold || passes.hasMonthlyPremium || passes.monthlyClaimableCount + passes.yearClaimableCount > 0
    }

    private var visibleTabs: [ShopTab] {
        ShopTab.visible(maxLevel: economy.maxLevel, reveal: reveal, vipEnabled: rc.bool(.vipEnabled),
                        isVIP: economy.isVIP, ownsPassItems: ownsPassItems)
    }

    /// The selected tab, or Coins when the source asked for a tab that is not revealed yet.
    private var shownTab: ShopTab { visibleTabs.contains(tab) ? tab : .coins }

    /// False on the home Shop tab while the global top bar (with gems / coins) is visible above it.
    private var showsOwnBalance: Bool { onClose != nil || !FeatureGate.shared.isRevealed(.topBar) }

    private var gemsRevealed: Bool { visibleTabs.contains(.gems) || economy.gems > 0 }

    /// Products a tab shows before "More".
    private func budget(_ t: ShopTab) -> Int {
        expanded.contains(t) ? Int.max / 2 : ProductID.shopTabLimit(rc.int(.shopTabMaxItems))
    }

    @ViewBuilder private func moreButton(_ t: ShopTab, hidden: Int) -> some View {
        if hidden > 0 {
            Button {
                Analytics.log(.shopMoreTap(tab: t.rawValue))
                Haptics.shared.selection()
                withAnimation(.easeOut(duration: 0.25)) { _ = expanded.insert(t) }
            } label: {
                Label(LF("shop.more", hidden), systemImage: "chevron.down")
            }
            .buttonStyle(BulgeButtonStyle(kind: .secondary, fullWidth: true, fontSize: 15))
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            header
            tabBar
            ScrollView {
                VStack(spacing: 14) {
                    // Starter bundle: hero tile at the top of the first tab, before the gem / coin grid.
                    if shownTab == visibleTabs.first, showStarterHero {
                        starterHero
                    }
                    switch shownTab {
                    case .gems: gemsTab
                    case .coins: coinsTab
                    case .packs: packsTab
                    case .vip:
                        // VIPView pads itself (16 pt) for the standalone screen; cancel the shop's padding here.
                        VIPView(placement: "shop_\(source)", onClose: nil, onDismiss: closeVIP)
                            .padding(.horizontal, -16)
                    case .passes: passesTab
                    }
                    footer
                }
                // Never wider than the screen: a too-wide child used to shift the whole column left.
                .frame(maxWidth: .infinity)
                .padding(16)
            }
        }
        .onAppear {
            if onClose != nil { Analytics.screen("shop") }
            Task { await storeService.loadProductsIfNeeded() }
        }
        // QA: these screens used to be `.fullScreenCover`s, so the pack opening / shop they push through
        // AppRouter rendered UNDER the cover (invisible). The season pass now opens as the router's event overlay
        // (like EventsView); the monthly pass and the year album are drawn in place over the shop, below the
        // router's overlay stack, so `push(.packOpen)` shows above them.
        .overlay {
            if showMonthly {
                MonthlyPassView(onClose: { withAnimation(.easeOut(duration: 0.2)) { showMonthly = false } })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .museumBackground("bg_shop")
                    .transition(.move(edge: .bottom))
            } else if showYear {
                YearAlbumView(onClose: { withAnimation(.easeOut(duration: 0.2)) { showYear = false } })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .museumBackground("bg_shop")
                    .transition(.move(edge: .bottom))
            }
        }
    }

    // MARK: Header & tabs

    private var header: some View {
        HStack(spacing: 8) {
            if let onClose {
                ScreenHeader(title: L("shop.title"), onBack: onClose)
            } else {
                Text(L("shop.title"))
                    .font(Theme.heading(26))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(Theme.textOnDark)
                    .padding(.leading, 16)
                Spacer()
            }
            // The shop tab sits under the global top bar (gems / coins already shown): no duplicate here.
            // The shop overlay covers the top bar, so it keeps its own balance.
            if showsOwnBalance {
                if gemsRevealed { GemLabel(amount: economy.gems, size: 15) }
                CoinLabel(amount: economy.coins, size: 15)
                    .padding(.trailing, 12)
            }
        }
    }

    /// The paywall's close X: closes the shop overlay, or (home Shop tab) goes back to another tab.
    @MainActor private func closeVIP() {
        if let onClose { onClose(); return }
        let fallback = visibleTabs.first(where: { $0 != .vip }) ?? .coins
        withAnimation(.easeOut(duration: 0.2)) { tab = fallback }
    }

    /// All revealed tabs share the row equally (icon over a short label that shrinks to fit), so the
    /// 5th tab is never cut off on narrow phones or with long translations.
    private var tabBar: some View {
        HStack(spacing: 6) {
            ForEach(visibleTabs) { t in
                Button {
                    withAnimation(.easeOut(duration: 0.2)) { tab = t }
                    Haptics.shared.selection()
                } label: {
                    VStack(spacing: 2) {
                        SymbolArt(t.symbol, art: t.art, size: 18, color: shownTab == t ? Theme.ink : Theme.textOnDark)
                        // Readable floor (~11 pt): a label that still does not fit wraps to a 2nd line instead
                        // of shrinking to ~8 pt (de / nl / sv / pl / ru / uk / th screenshots).
                        Text(t.title)
                            .font(Theme.font(13, .heavy))
                            // One word ("Кристаллы") never breaks mid-word: it shrinks on one line instead.
                            .lineLimit(t.title.contains(" ") ? 2 : 1)
                            .minimumScaleFactor(t.title.contains(" ") ? 0.85 : 0.7)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                        .foregroundColor(shownTab == t ? Theme.ink : Theme.textOnDark)
                        .padding(.horizontal, 2)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(shownTab == t ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.black.opacity(0.3))))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Theme.gold.opacity(0.7), lineWidth: 1.2))
                        .overlay(alignment: .topTrailing) {
                            if t == .passes, passes.monthlyClaimableCount + passes.yearClaimableCount > 0 {
                                Circle().fill(Theme.red).frame(width: 10, height: 10).directionalOffset(x: 2, y: -2)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(shownTab == t ? .isSelected : [])
            }
        }
        // Equal-height tabs when one label wraps to two lines.
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12)
    }

    private var footer: some View {
        VStack(spacing: 10) {
            Button {
                guard !restoring else { return }
                restoring = true
                Task { @MainActor in
                    let n = await storeService.restore()
                    restoring = false
                    AppRouter.shared.showToast(n > 0 ? LF("shop.restored", n) : L("shop.restored_none"))
                }
            } label: {
                Label(restoring ? L("common.wait") : L("shop.restore"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(BulgeButtonStyle(kind: .secondary, fullWidth: true, fontSize: 16))
            .disabled(restoring)

            Text(L("shop.note_odds"))
                .font(Theme.captionFont)
                .foregroundColor(Theme.textOnDarkSoft)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 6)
    }

    // MARK: Gems tab

    private var gemsTab: some View {
        var b = ItemBudget(left: budget(.gems))
        let packs = b.take(ProductID.gemPacks)
        let lives = b.take(true)
        let skins = b.take(SkinCatalog.shopSkinIds().filter { SkinCatalog.skin($0) != nil })
        return VStack(spacing: 14) {
            // doc 10 5.4: "Legend of the week" is the first row of the gems tab.
            if FeatureGate.shared.isRevealed(.skins), let hero = Showcase.shared.hero, !hero.isOwned {
                LegendOfWeekRow(item: hero)
            }
            if economy.isVIP && economy.canClaimVIPDaily {
                vipDailyCard
            }
            if storeService.gemsFirstPurchaseMultiplier > 1,
               packs.contains(where: { storeService.firstPurchaseBonusAvailable($0) }) {
                firstPurchaseBanner
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 14) {
                ForEach(packs) { pid in
                    GemPackTile(product: pid, placement: "shop_\(source)")
                }
            }
            if lives || !skins.isEmpty {
                sectionTitle(L("shop.gems.spend"))
            }
            if lives {
                spendRow(symbol: "heart.fill", color: Theme.heart, title: L("shop.gems.lives"),
                         subtitle: LF("shop.gems.lives_desc", economy.maxLives),
                         price: economy.livesRefillCostGems) {
                    economy.refillLivesWithGems()
                }
            }
            if !skins.isEmpty {
                sectionTitle(L("shop.skins.title"))
                ForEach(skins, id: \.self) { id in
                    if let skin = SkinCatalog.skin(id) { skinRow(skin) }
                }
            }
            moreButton(.gems, hidden: b.hidden)
        }
    }

    /// One banner instead of a ribbon on every tile: "x2 on the first purchase of each pack".
    private var firstPurchaseBanner: some View {
        let k = storeService.gemsFirstPurchaseMultiplier
        return HStack(spacing: 10) {
            Text("x\(k)")
                .font(Theme.font(18, .heavy))
                .foregroundColor(.white)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(Theme.red))
            Text(LF("shop.gems.first_bonus_banner", k))
                .font(Theme.font(15, .heavy))
                .foregroundColor(Theme.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            GemIcon(size: 24)
        }
        .colorPanel("panel_gold", padding: 8)
    }

    private var vipDailyCard: some View {
        HStack(spacing: 12) {
            VIPBadge(size: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("vip.daily.title"))
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.ink)
                HStack(spacing: 6) {
                    GemIcon(size: 24)
                    Text("+\(economy.vipDailyGems)")
                        .font(Theme.display(20))
                        .foregroundColor(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
            Spacer()
            Button(L("vip.daily.claim")) {
                if economy.claimVIPDaily() != nil {
                    SoundEngine.shared.play(.coin)
                    Haptics.shared.success()
                }
            }
            .buttonStyle(BulgeButtonStyle(kind: .green, fontSize: 15))
        }
        .colorPanel("panel_gold")
    }

    private func skinRow(_ skin: SkinDef) -> some View {
        let owned = economy.ownsSkin(skin.id)
        return HStack(spacing: 12) {
            Image(systemName: "paintbrush.pointed.fill")
                .font(.system(size: 28, weight: .bold))
                .foregroundColor(Color(hex: skin.art.shell))
                .frame(width: 52, height: 52)
                .background(Circle().fill(Color(hex: skin.art.shell2).opacity(0.25)))
            VStack(alignment: .leading, spacing: 2) {
                Text(skin.name)
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.ink)
                Text(LF("shop.skins.for", L("species.\(skin.species).name")))
                    .font(Theme.font(12, .semibold))
                    .foregroundColor(Theme.inkSoft)
            }
            Spacer()
            if owned {
                Button(L("shop.skins.equip")) {
                    if Album.shared.equipSkin(skin.id) { AppRouter.shared.showToast(L("shop.skins.equipped")) }
                }
                .buttonStyle(BulgeButtonStyle(kind: .secondary, fontSize: 14))
            } else {
                GemPriceButton(price: economy.skinPriceGems) { economy.buySkinWithGems(skin.id) }
            }
        }
        .modifier(ShopRowStyle())
    }

    // MARK: Coins tab

    private var coinsTab: some View {
        var b = ItemBudget(left: budget(.coins))
        // When Coins is the first tab the starter is already the hero tile above.
        let starter = b.take(showStarter && visibleTabs.first != .coins)
        let coins = b.take([ProductID.coinsS, .coinsM, .coinsL, .coinsXL])
        // Gold for gems only once gems are part of the game for this player (round 3).
        let gold = b.take(gemsRevealed ? economy.goldPacks : [])
        return VStack(spacing: 14) {
            if starter { starterCard }
            ProductGrid(products: coins, placement: "shop_\(source)")
            if !gold.isEmpty {
                sectionTitle(L("shop.gold_for_gems"))
                ForEach(gold) { p in
                    spendRow(symbol: "exchange", color: Theme.coinDark,
                             title: LF("shop.gold_pack", CoinLabel.grouped(p.coins)), subtitle: nil, price: p.gems) {
                        economy.buyGoldPack(p.id)
                    }
                }
            }
            moreButton(.coins, hidden: b.hidden)
        }
    }

    // MARK: Packs tab

    private var packsTab: some View {
        var b = ItemBudget(left: budget(.packs))
        let products = b.take([ProductID.packRare, .livesUnlimited1h, .noAds].filter { !($0 == .noAds && (storeService.hasNoAds || !AdsService.interstitialsEnabled)) })
        // v2: only unlocked boosters (doc 10 change 7); vacuum / rainbow are gems-only.
        let boosters = b.take(BoosterID.allCases.filter { economy.isBoosterUnlocked($0) })
        return VStack(spacing: 14) {
            ProductGrid(products: products, placement: "shop_\(source)")
            if !boosters.isEmpty {
                sectionTitle(L("shop.boosters"))
                ForEach(boosters) { booster in
                    boosterRow(booster)
                }
            }
            moreButton(.packs, hidden: b.hidden)
        }
    }

    private var showStarter: Bool {
        guard !save.state.purchases.starterPackBought else { return false }
        if let exp = storeService.starterOfferExpiresAt { return exp > Date() }
        return false
    }

    /// Hero starter tile: until bought, and while its offer window (if it was started) is still open.
    private var showStarterHero: Bool {
        guard !save.state.purchases.starterPackBought else { return false }
        if let exp = storeService.starterOfferExpiresAt { return exp > Date() }
        return true
    }

    /// Highlighted starter bundle: big chest art with a glow, contents, timer, odds and the buy button.
    private var starterHero: some View {
        let contents = ProductID.starterPack.contents
        let art = ["ui_chest_gold_open", "ui_chest_gold", "it_pack_gold"].first { UIKitArt.has($0) }
        return VStack(spacing: 10) {
            HStack(spacing: 12) {
                ZStack {
                    RadialGradient(colors: [Color(hex: "#FFF3B0"), Color(hex: "#FFC94A").opacity(0.55), .clear],
                                   center: .center, startRadius: 2, endRadius: 52)
                    if let art {
                        KitImage(name: art)
                            .frame(width: 92, height: 92)
                    } else {
                        SymbolArt(ProductID.starterPack.symbolName, art: ProductID.starterPack.artName, size: 52,
                                  color: Theme.accentDark, weight: .bold)
                    }
                }
                .frame(width: 104, height: 104)
                .juicePulse(true, amount: 0.04, period: 1.8)
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("product.starter_pack"))
                        .font(Theme.heading(22))
                        .foregroundColor(Theme.ink)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                        .fixedSize(horizontal: false, vertical: true)
                    if let exp = storeService.starterOfferExpiresAt {
                        TimerLabel(until: exp, font: Theme.font(13, .bold), color: Theme.red)
                    }
                }
                Spacer(minLength: 0)
            }
            // Contents wrap onto several rows: one HStack of 6+ items was wider than the screen and
            // pushed the whole shop ScrollView content off the left edge.
            RewardRow(reward: contents, iconSize: 28, wrap: true)
            PackOddsButton(reward: contents)
            BuyButton(product: .starterPack, placement: "shop_starter_hero")
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.creamGradient))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 3))
        .shadow(color: Theme.goldLight.opacity(0.55), radius: 10)
        .overlay(alignment: .topTrailing) {
            SymbolArt("sparkles", art: "ui_badge_sparkle", size: 18, color: Theme.goldDark)
                .padding(8)
        }
    }

    private var starterCard: some View {
        VStack(spacing: 10) {
            HStack {
                SymbolArt(ProductID.starterPack.symbolName, art: ProductID.starterPack.artName, size: 40, color: Theme.accentDark, weight: .bold)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("product.starter_pack"))
                        .font(Theme.display(20))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundColor(Theme.ink)
                    if let exp = storeService.starterOfferExpiresAt {
                        TimerLabel(until: exp, font: Theme.font(13, .bold), color: Theme.red)
                    }
                }
                Spacer()
            }
            RewardRow(reward: ProductID.starterPack.contents, iconSize: 28, wrap: true)
            PackOddsButton(reward: ProductID.starterPack.contents)
            BuyButton(product: .starterPack, placement: "shop_starter")
        }
        .creamPanel()
    }

    private func boosterRow(_ b: BoosterID) -> some View {
        HStack(spacing: 10) {
            SymbolArt(b.symbolName, art: b.artName, size: 32, color: b == .ladybug ? Theme.red : Theme.ink, weight: .bold)
                .frame(width: 54, height: 54)
                .background(Circle().fill(Theme.creamDark))
            VStack(alignment: .leading, spacing: 2) {
                Text(b.displayName)
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.ink)
                Text(b.descriptionText)
                    .font(Theme.font(12, .semibold))
                    .foregroundColor(Theme.inkSoft)
                    .lineLimit(2)
                Text(LF("shop.owned", economy.boosterCount(b)))
                    .font(Theme.font(12, .bold))
                    .foregroundColor(Theme.accentDark)
            }
            Spacer(minLength: 4)
            VStack(spacing: 6) {
                if economy.canBuyWithCoins(b) {
                    Button {
                        if economy.buyBoosterWithCoins(b) {
                            SoundEngine.shared.play(.coin)
                            Haptics.shared.success()
                        } else {
                            Haptics.shared.warning()
                            AppRouter.shared.showToast(L("shop.no_coins"))
                        }
                    } label: {
                        HStack(spacing: 4) {
                            CoinIcon(size: 16)
                            Text(CoinLabel.grouped(b.priceCoins))
                        }
                    }
                    .buttonStyle(BulgeButtonStyle(kind: .primary, fontSize: 14))
                }
                if gemsRevealed || !economy.canBuyWithCoins(b) {
                    GemPriceButton(price: economy.boosterPriceGems(b), fontSize: 14) {
                        economy.buyBoosterWithGems(b)
                    } onShort: {
                        tab = .gems
                    }
                }
            }
        }
        .modifier(ShopRowStyle())
    }

    // MARK: Passes tab

    private var passesTab: some View {
        VStack(spacing: 12) {
            if let pass = events.activePass {
                passCard(symbol: "ticket.fill", title: L("pass.season.title"),
                         subtitle: LF("pass.step", events.progressValue(for: pass), events.goal(for: pass)),
                         badge: events.hasPlatinumTrack(pass) ? L("pass.platinum") : (events.hasGoldTrack(pass) ? L("pass.gold") : nil),
                         timer: pass.end) {
                    // Router overlay (as EventsView does): its pack opening / shop pushes show above it.
                    AppRouter.shared.push(.event(pass.id))
                }
            } else if !(rc.bool(.monthlyPassEnabled) || passes.hasMonthlyPremium || passes.monthlyClaimableCount > 0
                        || rc.bool(.yearAlbumEnabled) || passes.yearClaimableCount > 0) {
                // The greyed "Next season soon" row only when the tab would be empty otherwise.
                passCard(symbol: "ticket.fill", title: L("pass.season.title"), subtitle: L("pass.season.none"),
                         badge: nil, timer: nil, action: nil)
            }
            // Round 3: monthly pass and yearly album come later through RC (owners / claimable rewards keep them).
            if rc.bool(.monthlyPassEnabled) || passes.hasMonthlyPremium || passes.monthlyClaimableCount > 0 {
                passCard(symbol: "calendar", title: L("pass.monthly.title"),
                         subtitle: LF("pass.monthly.day", passes.monthly.loginDays, passes.monthlyDays),
                         badge: passes.hasMonthlyPremium ? L("pass.premium") : nil, timer: nil,
                         claimable: passes.monthlyClaimableCount) {
                    withAnimation(.easeOut(duration: 0.25)) { showMonthly = true }
                }
            }
            if rc.bool(.yearAlbumEnabled) || passes.yearClaimableCount > 0 {
                passCard(symbol: "books.vertical.fill", title: L("pass.year.title"),
                         subtitle: LF("pass.year.sets", passes.yearSetsDone, passes.yearConfig.totalSets),
                         badge: nil, timer: nil, claimable: passes.yearClaimableCount) {
                    withAnimation(.easeOut(duration: 0.25)) { showYear = true }
                }
            }
        }
    }

    private func passCard(symbol: String, title: String, subtitle: String, badge: String?, timer: Date?,
                          claimable: Int = 0, action: (() -> Void)?) -> some View {
        Button {
            action?()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(Theme.accentDark)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(Theme.creamDark))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(Theme.font(17, .heavy))
                            .foregroundColor(Theme.ink)
                        if let badge {
                            Text(badge)
                                .font(Theme.font(11, .heavy))
                                .foregroundColor(Theme.ink)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Theme.goldGradient))
                        }
                    }
                    Text(subtitle)
                        .font(Theme.font(13, .semibold))
                        .foregroundColor(Theme.inkSoft)
                    if let timer {
                        TimerLabel(until: timer, font: Theme.font(12, .bold), color: Theme.accentDark)
                    }
                }
                Spacer()
                if claimable > 0 { Badge(count: claimable) }
                if action != nil {
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundColor(Theme.inkSoft)
                }
            }
            .modifier(ShopRowStyle())
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
    }

    // MARK: Helpers

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(Theme.font(18, .heavy))
            .foregroundColor(Theme.textOnDark)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func spendRow(symbol: String, color: Color, title: String, subtitle: String?, price: Int,
                          action: @escaping () -> Bool) -> some View {
        HStack(spacing: 12) {
            Group {
                if symbol == "exchange", UIKitArt.has("icon_exchange") {
                    KitImage(name: "icon_exchange")
                } else if symbol == "coin" || symbol == "exchange" {
                    CoinIcon(size: 40)
                } else {
                    SymbolArt(symbol, art: symbol == "heart.fill" ? "it_heart" : nil, size: 32, color: color)
                }
            }
                .frame(width: 54, height: 54)
                .background(Circle().fill(Theme.creamDark))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.ink)
                if let subtitle {
                    Text(subtitle)
                        .font(Theme.font(12, .semibold))
                        .foregroundColor(Theme.inkSoft)
                }
            }
            Spacer()
            GemPriceButton(price: price, action: action, onShort: { tab = .gems })
        }
        .modifier(ShopRowStyle())
    }
}

/// Round 3: hands out at most `left` products of a shop tab and counts the rest (shown behind "More").
struct ItemBudget {
    var left: Int
    private(set) var hidden = 0

    init(left: Int) { self.left = left }

    mutating func take<T>(_ items: [T]) -> [T] {
        let n = min(max(0, left), items.count)
        left -= n
        hidden += items.count - n
        return Array(items.prefix(n))
    }

    mutating func take(_ one: Bool) -> Bool {
        take(one ? [true] : []).count == 1
    }
}

/// Cream row with a gold outline (shop lists).
struct ShopRowStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.creamGradient))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.gold, lineWidth: 1.5))
    }
}

/// Gem pack tile: art that grows with the tier, exact amount, bonus %, a small "x2" badge (first purchase;
/// the explanation is one banner above the grid), "Popular" on tier 3 and "Best value" on tier 6, price.
struct GemPackTile: View {
    let product: ProductID
    let placement: String
    @ObservedObject private var storeService = StoreService.shared

    /// 0...5 in `ProductID.gemPacks`.
    private var tier: Int { ProductID.gemPacks.firstIndex(of: product) ?? 0 }

    /// "10 000" (ru), "10,000" (en): exact gem amounts, grouped by the app locale.
    static func grouped(_ n: Int) -> String {
        CoinLabel.grouped(n)
    }

    var body: some View {
        let first = storeService.firstPurchaseBonusAvailable(product)
        let k = storeService.gemsFirstPurchaseMultiplier
        VStack(spacing: 6) {
            tierArt
                .frame(height: 86)
                .overlay(alignment: .topTrailing) {
                    if first && k > 1 {
                        Text("x\(k)")
                            .font(Theme.font(12, .heavy))
                            .foregroundColor(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.red))
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.8), lineWidth: 1))
                            .directionalOffset(x: 14, y: -2)
                            .accessibilityLabel(Text(LF("shop.gems.first_bonus", k)))
                    }
                }
            Text(Self.grouped(first && k > 1 ? product.gemsAmount * k : product.gemsAmount))
                .font(Theme.display(28))
                .foregroundColor(Theme.ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            BuyButton(product: product, placement: placement)
        }
        .padding(12)
        .padding(.top, 4)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.creamGradient))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(tag != nil ? Theme.accent : Theme.gold, lineWidth: tag != nil ? 3 : 2))
        .overlay(alignment: .topLeading) {
            if product.gemsBonusPercent > 0 {
                Text("+\(product.gemsBonusPercent)%")
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Theme.green))
                    .directionalOffset(x: -4, y: -6)
            }
        }
        .overlay(alignment: .topTrailing) {
            if let tag {
                Text(tag)
                    .font(Theme.font(11, .heavy))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: 104)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(tier == 5 ? Theme.red : Theme.accentDark))
                    .directionalOffset(x: 4, y: -6)
            }
        }
    }

    /// "Popular" on tier 3, "Best value" on tier 6.
    private var tag: String? {
        switch tier {
        case 2: return L("shop.gems.popular")
        case 5: return L("vip.best_value")
        default: return nil
        }
    }

    private var chestArt: String { tier == 4 ? "ui_chest_wood_open" : "ui_chest_gold_open" }

    /// Tiers 1-2 one gem (bigger on 2), 3-4 a pile of gems, 5-6 an open chest (wood, then gold) full of gems.
    @ViewBuilder private var tierArt: some View {
        if UIKitArt.has("gems_\(tier + 1)") {
            // Painted pack art (prompt 32x), growing with the tier.
            KitImage(name: "gems_\(tier + 1)")
                .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1.5)
        } else {
            codeTierArt
        }
    }

    @ViewBuilder private var codeTierArt: some View {
        switch tier {
        case 0, 1:
            GemIcon(size: tier == 0 ? 32 : 40)
        case 2, 3:
            SymbolArt("diamond.fill", art: "it_gems_pile", size: tier == 2 ? 36 : 42, color: Theme.blue)
        default:
            if UIKitArt.has(chestArt) && UIKitArt.has("it_gems_pile") {
                ZStack {
                    KitImage(name: chestArt)
                        .frame(width: tier == 4 ? 60 : 68, height: tier == 4 ? 60 : 68)
                    KitImage(name: "it_gems_pile")
                        .frame(width: tier == 4 ? 34 : 40, height: tier == 4 ? 34 : 40)
                        .offset(y: tier == 4 ? -4 : -5)
                }
                .shadow(color: Color(hex: "#FFC94A").opacity(tier == 5 ? 0.7 : 0.35), radius: 8)
                .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1.5)
            } else {
                SymbolArt("diamond.fill", art: "it_gems_pile", size: 46, color: Theme.blue)
            }
        }
    }
}

/// Two product tiles per row, both tiles of a row as tall as the taller one (LazyVGrid sized them separately).
struct ProductGrid: View {
    let products: [ProductID]
    let placement: String

    var body: some View {
        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            ForEach(Array(stride(from: 0, to: products.count, by: 2)), id: \.self) { i in
                GridRow {
                    ProductTile(product: products[i], placement: placement)
                    if i + 1 < products.count {
                        ProductTile(product: products[i + 1], placement: placement)
                    } else {
                        Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    }
                }
            }
        }
    }
}

struct ProductTile: View {
    let product: ProductID
    let placement: String

    /// Coin packs by tier order -> UIArt coins_1...coins_6 (spread over the 6 pictures), nil for other products.
    static func coinArt(_ product: ProductID) -> String? {
        let packs: [ProductID] = [.coinsS, .coinsM, .coinsL, .coinsXL]
        guard let i = packs.firstIndex(of: product) else { return nil }
        let k = 1 + Int((Double(i) * 5 / Double(max(1, packs.count - 1))).rounded())
        let name = "coins_\(k)"
        return UIKitArt.has(name) ? name : nil
    }

    var body: some View {
        VStack(spacing: 8) {
            if let art = Self.coinArt(product) {
                KitImage(name: art)
                    .frame(height: 86)
                    .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1.5)
            } else {
                SymbolArt(product.symbolName, art: product.artName, size: 50, color: product == .noAds ? Theme.red : (product == .packRare ? Theme.blue : Theme.coinDark), weight: .bold)
                    .frame(height: 70)
            }
            Text(L("product.\(product.rawValue)"))
                .font(Theme.font(15, .heavy))
                .foregroundColor(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if product.contents.isEmpty {
                Text(L("product.\(product.rawValue).desc"))
                    .font(Theme.font(11, .semibold))
                    .foregroundColor(Theme.inkSoft)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            } else {
                // One row when it fits the tile, otherwise wrap (never wider than the tile).
                ViewThatFits(in: .horizontal) {
                    RewardRow(reward: product.contents, iconSize: 26)
                    RewardRow(reward: product.contents, iconSize: 26, wrap: true)
                }
            }
            // Loot box rule: odds of the random packs before the purchase.
            PackOddsButton(reward: product.contents)
            Spacer(minLength: 0)
            BuyButton(product: product, placement: placement)
        }
        .padding(12)
        // Fill the row height so both tiles of a row are equally tall (Igor, Dec 11).
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.creamGradient))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.gold, lineWidth: 2))
    }
}

/// Buy button with the localized App Store price; handles the purchase outcome.
struct BuyButton: View {
    let product: ProductID
    let placement: String
    var title: String? = nil
    /// Second line under the title (e.g. "3 days free, then $49.99 / year"); hides the price on the right.
    var subtitle: String? = nil
    /// Price text on the right instead of the bare App Store price (e.g. "$49.99 / year").
    var priceText: String? = nil
    var onSuccess: (() -> Void)? = nil
    @ObservedObject private var storeService = StoreService.shared

    var body: some View {
        let busy = storeService.purchaseInProgress == product
        Button {
            guard storeService.purchaseInProgress == nil else { return }
            Task { @MainActor in
                let outcome = await storeService.purchase(product, placement: placement)
                switch outcome {
                case .success(let reward):
                    SoundEngine.shared.play(.win)
                    Haptics.shared.success()
                    if reward.displayItems.isEmpty {
                        // Flags only (no_ads, passes, VIP): the short thank-you toast.
                        AppRouter.shared.showToast(L("shop.thanks"))
                        onSuccess?()
                    } else {
                        // Big reward reveal over any screen; it opens the packs (if any) when claimed.
                        // Pushed before onSuccess (e.g. the offer popup closing) so the stack never empties
                        // in between and no queued popup jumps in front of it.
                        AppRouter.shared.push(.purchaseReward(reward))
                        onSuccess?()
                    }
                case .cancelled:
                    break
                case .pending:
                    AppRouter.shared.showToast(L("shop.pending"))
                case .failed(let reason):
                    AppRouter.shared.showToast(reason == "already_owned" ? L("shop.already_owned") : L("shop.failed"))
                }
            }
        } label: {
            if busy {
                ProgressView().tint(.white)
            } else if let title, let subtitle {
                // Two-line CTA (VIP trial): own sizes so the button style's 0.6 scale-down doesn't shrink both
                // lines to captions; the subtitle (billed price) may wrap instead of shrinking.
                VStack(spacing: 2) {
                    Text(title)
                        .font(Theme.display(21))
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    // One line, shrinking: a wrapped subtitle (ru/pt-BR/pl) overflowed the pill face.
                    // Small caption under the main line ("then $49.99/year, cancel anytime").
                    Text(subtitle)
                        .font(Theme.font(13, .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .multilineTextAlignment(.center)
                        .opacity(0.95)
                }
                .frame(maxWidth: .infinity)
            } else if let title {
                HStack(spacing: 6) {
                    Text(title)
                    Spacer(minLength: 4)
                    Text(priceText ?? storeService.displayPrice(product))
                }
            } else {
                Text(storeService.displayPrice(product))
            }
        }
        .buttonStyle(BulgeButtonStyle(kind: .green, fullWidth: true, fontSize: 17))
        .disabled(busy)
    }
}

// MARK: - Pack odds before purchase

/// "Odds" link next to every paid product that contains card packs (random cards). App Store
/// Review Guideline 3.1.1: the odds of randomized items must be disclosed before purchase.
/// Shows nothing when the reward has no packs.
struct PackOddsButton: View {
    let types: [PackType]
    var color: Color = Theme.accentDark
    @State private var shown = false

    init(reward: RewardBundle, color: Color = Theme.accentDark) {
        self.types = PackType.allCases.filter { reward.packCount($0) > 0 }
        self.color = color
    }

    init(types: [PackType], color: Color = Theme.accentDark) {
        self.types = types
        self.color = color
    }

    var body: some View {
        if !types.isEmpty {
            Button {
                for t in types { Album.shared.logOddsView(t) }
                shown = true
            } label: {
                Label(L("pack.odds"), systemImage: "percent")
                    .font(Theme.font(13, .heavy))
                    .foregroundColor(color)
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $shown) {
                PackOddsSheet(types: types)
            }
        }
    }
}

/// Odds table per pack type (same numbers as the pack_open "Odds" popup).
struct PackOddsSheet: View {
    let types: [PackType]
    @ObservedObject private var album = Album.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(types) { type in
                    Section(type.displayName) {
                        ForEach(Array(album.oddsTable(for: type).enumerated()), id: \.offset) { _, row in
                            HStack {
                                RarityStars(rarity: row.rarity, size: 14)
                                Spacer()
                                Text(String(format: "%.1f%%", row.percent))
                                    .monospacedDigit()
                            }
                        }
                        Text(LF("pack.odds_cards", album.cardsPerPack(type)))
                        if album.guaranteedRarity(type) > 1 {
                            Text(LF("pack.guaranteed", album.guaranteedRarity(type)))
                        }
                    }
                }
                Section {
                    if album.isGoldBlocked() {
                        Text(L("pack.gold_blocked"))
                            .font(.footnote)
                    }
                    Text(L("pack.dupes_note"))
                        .font(.footnote)
                }
            }
            .navigationTitle(L("pack.odds"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("common.close")) { dismiss() }
                }
            }
        }
    }
}

/// "Legend of the week" in the shop (doc 10 4.8.1): opens the showcase item.
struct LegendOfWeekRow: View {
    let item: ShowcaseItem

    var body: some View {
        Button {
            AppRouter.shared.push(.showcaseItem(item.id))
        } label: {
            HStack(spacing: 12) {
                ShowcaseItemIcon(item: item)
                    .frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("showcase.hero"))
                        .font(Theme.font(12, .heavy))
                        .foregroundColor(Theme.accentDark)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(SkinText.name(item))
                        .font(Theme.font(16, .heavy))
                        .foregroundColor(Theme.ink)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").foregroundColor(Theme.inkSoft)
            }
            .modifier(ShopRowStyle())
        }
        .buttonStyle(.plain)
    }
}
