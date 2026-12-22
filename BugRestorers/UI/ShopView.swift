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
        // "Double cards" event card (EventArt.doublePacksSource): straight to the packs.
        if source.contains("packs") { return .packs }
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
        // Igor (Dec 11): the shop is one plain scrolling list per tab, no "More (N)" button.
        Int.max / 2
    }

    @ViewBuilder private func moreButton(_ t: ShopTab, hidden: Int) -> some View {
        if hidden > 0 {
            Button {
                Analytics.log(.shopMoreTap(tab: t.rawValue))
                Haptics.shared.selection()
                withAnimation(.easeOut(duration: 0.25)) { _ = expanded.insert(t) }
            } label: {
                Text(LF("shop.more", hidden))
            }
            .buttonStyle(CreamPillButtonStyle(fullWidth: true, fontSize: 15))
        }
    }

    /// Pages of the horizontal pager (each one fits a phone screen; no endless vertical list).
    enum Page: Hashable {
        case hero, gems, gemSpend(Int), coins, gold(Int), products, boosters(Int), passes
    }

    /// Rows per "list" page (lives / skins / gold packs / boosters): fits iPhone SE under the tabs.
    private static let rowsPerPage = 3

    private func chunks<T>(_ items: [T]) -> [[T]] {
        stride(from: 0, to: items.count, by: Self.rowsPerPage).map { Array(items[$0..<min(items.count, $0 + Self.rowsPerPage)]) }
    }

    // Tab contents (round 3 budget: at most `shop_tab_max_items` products, the rest behind "More").

    private struct GemsItems { var packs: [ProductID]; var lives: Bool; var skins: [String]; var hidden: Int }
    private var gemsItems: GemsItems {
        var b = ItemBudget(left: budget(.gems))
        let packs = b.take(ProductID.gemPacks)
        let lives = b.take(true)
        let skins = b.take(SkinCatalog.shopSkinIds().filter { SkinCatalog.skin($0) != nil })
        return GemsItems(packs: packs, lives: lives, skins: skins, hidden: b.hidden)
    }

    private struct CoinsItems { var starter: Bool; var coins: [ProductID]; var gold: [GoldPackDef]; var hidden: Int }
    private var coinsItems: CoinsItems {
        var b = ItemBudget(left: budget(.coins))
        // When Coins is the first tab the starter is already the hero page.
        let starter = b.take(showStarter && visibleTabs.first != .coins)
        let coins = b.take([ProductID.coinsS, .coinsM, .coinsL, .coinsXL])
        // Gold for gems only once gems are part of the game for this player (round 3).
        let gold = b.take(gemsRevealed ? economy.goldPacks : [])
        return CoinsItems(starter: starter, coins: coins, gold: gold, hidden: b.hidden)
    }

    private struct PacksItems { var products: [ProductID]; var boosters: [BoosterID]; var hidden: Int }
    private var packsItems: PacksItems {
        var b = ItemBudget(left: budget(.packs))
        // The bag of rolls only during a board event, the gardener's kit once the greenhouse is open (isOnSale).
        let timed = [ProductID.boardRolls, .greenhouseKit].filter { storeService.isOnSale($0) }
        // Unlimited lives only while a life is missing (review round 10: sold an hour of nothing on full lives).
        let livesFull = economy.lives >= economy.maxLives || economy.hasUnlimitedLives
        let products = b.take(timed + [ProductID.packRare, .livesUnlimited1h, .noAds].filter {
            !($0 == .noAds && (storeService.hasNoAds || !AdsService.interstitialsEnabled)) && !($0 == .livesUnlimited1h && livesFull)
        })
        // v2: only unlocked boosters (doc 10 change 7); vacuum / rainbow are gems-only.
        let boosters = b.take(BoosterID.allCases.filter { economy.isBoosterUnlocked($0) })
        return PacksItems(products: products, boosters: boosters, hidden: b.hidden)
    }

    /// Gem extras rows: legend of the week, lives refill, skins of the week.
    private enum GemRow: Hashable { case legend, lives, skin(String) }

    private var gemRows: [GemRow] {
        let g = gemsItems
        var rows: [GemRow] = []
        if FeatureGate.shared.isRevealed(.skins), let hero = Showcase.shared.hero, !hero.isOwned { rows.append(.legend) }
        if g.lives { rows.append(.lives) }
        rows += g.skins.map { GemRow.skin($0) }
        return rows
    }

    private func pages(for t: ShopTab) -> [Page] {
        var out: [Page] = []
        // Hero offer page in front of the first tab: the starter bundle until bought, then the personalised
        // offer (recent fails / low lives / one card left / low coins / daily "Popular" - "Best value").
        // Gems tab: the gem packs come first (above the fold, with a compact offer banner under them when it
        // fits); the full theatrical hero is its own second page.
        let hero = t == visibleTabs.first && (showStarterHero || heroOffer != nil)
        if hero && t != .gems { out.append(.hero) }
        switch t {
        case .gems:
            out.append(.gems)
            if hero { out.append(.hero) }
            out += chunks(gemRows).indices.map { Page.gemSpend($0) }
        case .coins:
            out.append(.coins)
            out += chunks(coinsItems.gold).indices.map { Page.gold($0) }
        case .packs:
            let p = packsItems
            if !p.products.isEmpty || p.boosters.isEmpty { out.append(.products) }
            out += chunks(p.boosters).indices.map { Page.boosters($0) }
        case .vip:
            break
        case .passes:
            out.append(.passes)
        }
        return out
    }

    private func hiddenCount(_ t: ShopTab) -> Int {
        switch t {
        case .gems: return gemsItems.hidden
        case .coins: return coinsItems.hidden
        case .packs: return packsItems.hidden
        default: return 0
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            header
            tabBar
            if shownTab == .vip {
                // VIPView pads itself (16 pt) and fits its own content to the screen.
                VIPView(placement: "shop_\(source)", onClose: nil, onDismiss: closeVIP)
                    .frame(maxHeight: .infinity, alignment: .top)
            } else {
                let list = pages(for: shownTab)
                // Igor (Dec 11): one vertical scroll per tab instead of the left/right pager with arrows.
                // The hero page keeps a full viewport of height (its layout measures the space it gets).
                GeometryReader { vp in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 14) {
                            ForEach(list, id: \.self) { page in
                                if page == .hero {
                                    pageView(page)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: max(420, vp.size.height - 14))
                                } else {
                                    pageView(page)
                                        .frame(maxWidth: .infinity)
                                }
                            }
                            // (no "More" button: every item is in the list)
                            // Restore + odds note at the END of the list (was pinned above the tab bar, where the
                            // big Museum tab button covered it - Igor). Extra bottom room clears that button.
                            footer
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                        .padding(.bottom, 56)
                    }
                }
                // Back to the top for every tab.
                .id(shownTab)
            }
        }
        // Painted shop room under a dark vignette (was flat black behind the tiles).
        .background(ShopBackdrop())
        .onAppear {
            if onClose != nil { Analytics.screen("shop") }
            startStarterClock()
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

    @ViewBuilder private func pageView(_ page: Page) -> some View {
        switch page {
        case .hero:
            heroPage
        case .gems:
            gemsPage
        case .gemSpend(let i):
            let rows = chunks(gemRows)
            if i < rows.count {
                ShopSectionTitle(text: L("shop.gems.spend"), art: "it_gems_pile")
                ForEach(rows[i], id: \.self) { row in gemRow(row) }
            }
        case .coins:
            coinsPage
        case .gold(let i):
            let rows = chunks(coinsItems.gold)
            if i < rows.count {
                ShopSectionTitle(text: L("shop.gold_for_gems"), art: "icon_exchange")
                ForEach(rows[i]) { p in
                    spendRow(art: "icon_exchange", title: LF("shop.gold_pack", CoinLabel.grouped(p.coins)),
                             subtitle: nil, price: p.gems) {
                        economy.buyGoldPack(p.id)
                    }
                }
            }
        case .products:
            productsPage
        case .boosters(let i):
            let rows = chunks(packsItems.boosters)
            if i < rows.count {
                ShopSectionTitle(text: L("shop.boosters"), art: "it_boost_magnifier")
                ForEach(rows[i]) { booster in boosterRow(booster) }
            }
        case .passes:
            passesTab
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
                    .minimumScaleFactor(0.75)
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

    /// Tabs sized to their labels (ShopTabsLayout: label width + an equal share of the free space; shrinks in
    /// proportion only when all labels together are too wide), so "Кристаллы" / "Кристали" are never clipped.
    private var tabBar: some View {
        ShopTabsLayout(spacing: 6) {
            ForEach(visibleTabs) { t in
                Button {
                    withAnimation(.easeOut(duration: 0.2)) { tab = t }
                    Haptics.shared.selection()
                } label: {
                    VStack(spacing: 2) {
                        SymbolArt(t.symbol, art: t.art, size: shownTab == t ? 24 : 20, color: shownTab == t ? Theme.ink : Theme.textOnDark)
                            // Fixed box: the bigger selected icon must not change the tab's width.
                            .frame(width: 34, height: 32)
                        // Readable floor (~11 pt): a label that still does not fit wraps to a 2nd line instead
                        // of shrinking to ~8 pt (de / nl / sv / pl / ru / uk / th screenshots).
                        Text(t.title)
                            .font(Theme.font(13, .heavy))
                            // One word ("Кристаллы") never breaks mid-word: it shrinks on one line instead.
                            .lineLimit(t.title.contains(" ") ? 2 : 1)
                            .minimumScaleFactor(t.title.contains(" ") ? 0.92 : 0.8)
                            .allowsTightening(true)
                            .multilineTextAlignment(.center)
                    }
                        .foregroundColor(shownTab == t ? Theme.ink : Theme.textOnDark)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .modifier(ShopTabFace(selected: shownTab == t))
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

    /// Compact footer under the pager: "Restore purchases" link and the odds note in a caption.
    private var footer: some View {
        VStack(spacing: 2) {
            Button {
                guard !restoring else { return }
                restoring = true
                Task { @MainActor in
                    let n = await storeService.restore()
                    restoring = false
                    AppRouter.shared.showToast(n > 0 ? LF("shop.restored", n) : L("shop.restored_none"))
                }
            } label: {
                // Both strings laid out, one shown: the link keeps one width while restoring.
                ZStack {
                    Text(L("common.wait")).underline().opacity(restoring ? 1 : 0)
                    Text(L("shop.restore")).underline().opacity(restoring ? 0 : 1)
                }
                    .font(Theme.font(13, .heavy))
                    .foregroundColor(Theme.goldLight)
                    .lineLimit(1)
                    .minimumScaleFactor(0.93)
                    .frame(minHeight: 30)
            }
            .buttonStyle(.plain)
            .disabled(restoring)

            // The odds note only where the tab sells random cards (packs); 12 pt, wraps instead of shrinking.
            if tabSellsPacks {
                Text(L("shop.note_odds"))
                    .font(Theme.font(12, .semibold))
                    .foregroundColor(Theme.textOnDarkSoft)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 6)
    }

    // MARK: Gems tab

    /// Six glossy gem packs, 3 per row, with the first-purchase banner and the VIP daily gift above.
    private var gemsPage: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 14) {
                gemsGrid
                gemsOfferBanner
            }
            gemsGrid
        }
    }

    /// Compact offer banner under the gem packs (the full hero is the next page); none for a gem-pack offer,
    /// which is already a tile above it.
    @ViewBuilder private var gemsOfferBanner: some View {
        if shownTab == visibleTabs.first {
            if showStarterHero {
                ShopOfferBanner(product: .starterPack, ribbon: L("offer.starter"),
                                ends: storeService.starterOfferExpiresAt, placement: "shop_starter_hero")
            } else if let offer = heroOffer, !offer.product.isGemPack {
                ShopOfferBanner(product: offer.product, ribbon: offer.ribbon, ends: offer.ends,
                                placement: "shop_hero_\(offer.reason.rawValue)")
            }
        }
    }

    private var gemsGrid: some View {
        let packs = gemsItems.packs
        return VStack(spacing: 12) {
            // Paid gem piggy bank (gem_piggy): first thing in the Gems tab once the product is in the App Store.
            if GemPiggyCard.isShown {
                GemPiggyCard(placement: "shop_\(source)")
            }
            if economy.isVIP && economy.canClaimVIPDaily {
                vipDailyCard
            }
            if storeService.gemsFirstPurchaseMultiplier > 1,
               packs.contains(where: { storeService.firstPurchaseBonusAvailable($0) }) {
                firstPurchaseBanner
            }
            Grid(horizontalSpacing: 10, verticalSpacing: 16) {
                ForEach(Array(stride(from: 0, to: packs.count, by: 3)), id: \.self) { i in
                    GridRow {
                        ForEach(i..<min(packs.count, i + 3), id: \.self) { j in
                            GemPackTile(product: packs[j], placement: "shop_\(source)")
                        }
                        if packs.count - i < 3 {
                            ForEach(0..<(3 - (packs.count - i)), id: \.self) { _ in
                                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                            }
                        }
                    }
                }
            }
            .padding(.top, 8)
        }
    }

    @ViewBuilder private func gemRow(_ row: GemRow) -> some View {
        switch row {
        case .legend:
            if let hero = Showcase.shared.hero { LegendOfWeekRow(item: hero) }
        case .lives:
            spendRow(art: "it_heart", title: L("shop.gems.lives"),
                     subtitle: LF("shop.gems.lives_desc", economy.maxLives),
                     price: economy.livesRefillCostGems) {
                economy.refillLivesWithGems()
            }
        case .skin(let id):
            if let skin = SkinCatalog.skin(id) { skinRow(skin) }
        }
    }

    /// One banner instead of a ribbon on every tile: "x2 on the first purchase of each pack".
    private var firstPurchaseBanner: some View {
        let k = storeService.gemsFirstPurchaseMultiplier
        return HStack(spacing: 10) {
            ShopValueBadge(text: "x\(k)", color: Theme.red, size: 44)
            Text(LF("shop.gems.first_bonus_banner", k))
                .font(Theme.font(14, .heavy))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.4), radius: 0, y: 1)
                .lineLimit(3)
                .minimumScaleFactor(0.86)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if UIKitArt.has("gems_3") {
                KitImage(name: "gems_3").frame(width: 44, height: 44)
            } else {
                GemIcon(size: 24)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .glossyTile(.purple, cornerRadius: 16)
    }

    private var vipDailyCard: some View {
        HStack(spacing: 12) {
            if UIKitArt.has("med_vip") {
                KitImage(name: "med_vip").frame(width: 44, height: 44)
            } else {
                VIPBadge(size: 16)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(L("vip.daily.title"))
                    .font(Theme.heading(15))
                    .foregroundColor(Theme.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    GemIcon(size: 22)
                    Text("+\(economy.vipDailyGems)")
                        .font(Theme.display(20))
                        .foregroundColor(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
            Spacer(minLength: 4)
            Button(L("vip.daily.claim")) {
                if economy.claimVIPDaily() != nil {
                    SoundEngine.shared.play(.coin)
                    Haptics.shared.success()
                }
            }
            .buttonStyle(BulgeButtonStyle(kind: .green, fontSize: 15))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .glossyTile(.gold, cornerRadius: 16)
    }

    private func skinRow(_ skin: SkinDef) -> some View {
        let owned = economy.ownsSkin(skin.id)
        return HStack(spacing: 12) {
            ZStack {
                Circle().fill(Color(hex: skin.art.shell2).opacity(0.3))
                if UIKitArt.has("medal_brush") {
                    KitImage(name: "medal_brush").padding(4)
                }
                Circle().fill(Color(hex: skin.art.shell)).frame(width: 16, height: 16)
                    .overlay(Circle().strokeBorder(Color.white, lineWidth: 2))
                    .offset(x: 18, y: 18)
            }
            .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(skin.name)
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .fixedSize(horizontal: false, vertical: true)
                Text(LF("shop.skins.for", L("species.\(skin.species).name")))
                    .font(Theme.font(12, .semibold))
                    .foregroundColor(Theme.inkSoft)
                    .lineLimit(2)
                    .minimumScaleFactor(1)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            // One column width for "Equip" and the gem price: rows line up and the button never resizes on purchase.
            Group {
                if owned {
                    Button(L("shop.skins.equip")) {
                        if Album.shared.equipSkin(skin.id) { AppRouter.shared.showToast(L("shop.skins.equipped")) }
                    }
                    .buttonStyle(CreamPillButtonStyle(fullWidth: true, fontSize: 14))
                } else {
                    GemPriceButton(price: economy.skinPriceGems, fullWidth: true) { economy.buySkinWithGems(skin.id) }
                }
            }
            .frame(width: ShopPriceColumn.width)
        }
        .modifier(ShopRowStyle())
    }

    // MARK: Coins tab

    /// Starter card (when the hero page is not shown) and the four coin packs as a 2 x 2 glossy grid.
    private var coinsPage: some View {
        let c = coinsItems
        return VStack(spacing: 12) {
            if c.starter { starterCard }
            ProductGrid(products: c.coins, placement: "shop_\(source)")
                .padding(.top, 8)
        }
    }

    // MARK: Packs tab

    /// Rare pack, unlimited lives and no-ads as big bundle cards.
    private var productsPage: some View {
        let products = packsItems.products
        return VStack(spacing: 14) {
            ForEach(products) { pid in
                BundleCard(product: pid, placement: "shop_\(source)")
            }
        }
        .padding(.top, 8)
    }

    private var showStarter: Bool {
        guard !save.state.purchases.starterPackBought else { return false }
        if let exp = storeService.starterOfferExpiresAt { return exp > Date() }
        return false
    }

    /// Hero starter page: until bought, and while its offer window (if it was started) is still open.
    private var showStarterHero: Bool {
        guard !save.state.purchases.starterPackBought else { return false }
        if let exp = storeService.starterOfferExpiresAt { return exp > Date() }
        return true
    }

    /// Personalised hero offer (after the starter bundle is bought or expired).
    private var heroOffer: ShopHeroOffer? {
        ShopHeroOffer.pick(gemsRevealed: gemsRevealed, packsRevealed: visibleTabs.contains(.packs))
    }

    /// Starts the starter offer's real window (RC `offers` starter `durationH`, 48 h) the first time the shop
    /// shows it, so its countdown is visible here too (it used to start only with the offer popup).
    private func startStarterClock() {
        guard showStarterHero, storeService.starterOfferExpiresAt == nil else { return }
        save.update { $0.purchases.starterOfferFirstShownAt = Date() }
    }

    /// True when the current tab sells card packs (random cards): the odds note goes under the pager.
    /// The Gems tab sells none (its hero / banner carry the "%" odds chip on their own card pack).
    private var tabSellsPacks: Bool {
        let heroPacks: Bool = {
            guard shownTab == visibleTabs.first, shownTab != .gems else { return false }
            if showStarterHero { return true }
            guard let o = heroOffer else { return false }
            return PackType.allCases.contains { o.product.contents.packCount($0) > 0 }
        }()
        switch shownTab {
        case .coins: return heroPacks || coinsItems.starter
        case .packs: return heroPacks || packsItems.products.contains(.packRare)
        default: return heroPacks
        }
    }

    /// Upsell strip on the first page: the season pass gold track while a season runs, else the Restorers Club.
    @ViewBuilder private var upsellStrip: some View {
        if visibleTabs.contains(.passes), let pass = events.activePass, !events.hasGoldTrack(pass) {
            ShopUpsellStrip(art: "ev_pass", title: L("pass.season.title"), subtitle: L("pass.buy_gold"), tint: .gold) {
                AppRouter.shared.push(.event(pass.id))
            }
        } else if visibleTabs.contains(.vip), !economy.isVIP {
            ShopUpsellStrip(art: "med_vip", title: L("vip.title"), subtitle: L("vip.subtitle"), tint: .purple) {
                withAnimation(.easeOut(duration: 0.2)) { tab = .vip }
            }
        }
    }

    /// First page: the biggest hero layout that fits the page (with the upsell strip when there is room), down
    /// to a compact one for iPhone SE under the home bars. The buy button is always fully on screen (no scroll).
    @ViewBuilder private var heroPage: some View {
        if showStarterHero {
            ViewThatFits(in: .vertical) {
                VStack(spacing: 12) { starterHero(.full); upsellStrip }
                starterHero(.full)
                VStack(spacing: 12) { starterHero(.compact); upsellStrip }
                starterHero(.compact)
                starterHero(.mini)
            }
        } else if let offer = heroOffer {
            ViewThatFits(in: .vertical) {
                VStack(spacing: 12) { ShopHeroOfferCard(offer: offer, artSize: 110); upsellStrip }
                VStack(spacing: 12) { ShopHeroOfferCard(offer: offer, artSize: 84); upsellStrip }
                ShopHeroOfferCard(offer: offer, artSize: 72)
            }
        }
    }

    enum HeroSize { case full, compact, mini }

    /// Starter hero on the wood / gold stage: ribbon, painted chest on a glow, name, countdown (the real offer
    /// window), "+N% value" ribbon, contents grid (odds "%" only on the card pack, the one random item) and the
    /// price anchor (base-price worth crossed out) next to the buy button.
    private func starterHero(_ size: HeroSize) -> some View {
        let p = ProductID.starterPack
        let artSide: CGFloat = size == .full ? 116 : (size == .compact ? 84 : 60)
        let chest = ShopOfferArt(product: p, art: ShopOfferArt.art(for: p), side: artSide, pulse: size != .mini,
                                 oddsChip: false)
        let name = Text(L("product.starter_pack"))
            .font(Theme.heading(size == .mini ? 20 : 24))
            .foregroundColor(.white)
            .shadow(color: .black.opacity(0.5), radius: 0, y: 2)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        let exp = storeService.starterOfferExpiresAt
        let pct = ShopValue.valuePercent(p)
        return VStack(spacing: size == .full ? 10 : 8) {
            KitRibbon(title: L("offer.starter"), fontSize: size == .mini ? 17 : 20)
                .padding(.top, -36)
            if size == .mini {
                HStack(spacing: 12) {
                    chest
                    VStack(alignment: .leading, spacing: 6) {
                        name
                        HStack(spacing: 6) {
                            if let exp { ShopCountdownPill(until: exp, fontSize: 13) }
                            if let pct { ShopValueRibbon(percent: pct, fontSize: 13) }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                chest
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .topTrailing) {
                        if let pct { ShopValueRibbon(percent: pct, fontSize: size == .full ? 16 : 14) }
                    }
                    .overlay(alignment: .topLeading) {
                        if let exp { ShopCountdownPill(until: exp, fontSize: 15) }
                    }
                name
            }
            ShopContentsGrid(reward: p.contents, columns: 4, iconSize: size == .full ? 30 : 24)
                .padding(.horizontal, 8)
                .padding(.vertical, size == .full ? 10 : 7)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.creamGradient))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.gold, lineWidth: 1.5))
            ShopAnchoredBuy(product: p, placement: "shop_starter_hero", compact: size == .mini)
        }
        .padding(.top, 10)
        .shopStage()
        .padding(.top, 16)
    }

    private var starterCard: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    ShopGlow().frame(width: 80, height: 80)
                    SymbolArt(ProductID.starterPack.symbolName, art: ProductID.starterPack.artName, size: 40, color: Theme.accentDark, weight: .bold)
                }
                .frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("product.starter_pack"))
                        .font(Theme.heading(20))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundColor(Theme.ink)
                    if let exp = storeService.starterOfferExpiresAt {
                        TimerLabel(until: exp, font: Theme.font(13, .bold), color: Theme.red)
                    }
                }
                Spacer(minLength: 0)
            }
            ShopContentsGrid(reward: ProductID.starterPack.contents, columns: 4, iconSize: 24)
            BuyButton(product: .starterPack, placement: "shop_starter")
        }
        .padding(12)
        .glossyTile(.gold, highlight: true)
    }

    private func boosterRow(_ b: BoosterID) -> some View {
        HStack(spacing: 10) {
            ZStack {
                ShopGlow(color: Color(hex: "#FFE8A3")).frame(width: 70, height: 70)
                SymbolArt(b.symbolName, art: b.artName, size: 34, color: b == .ladybug ? Theme.red : Theme.ink, weight: .bold)
            }
            .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(b.displayName)
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .fixedSize(horizontal: false, vertical: true)
                Text(b.descriptionText)
                    .font(Theme.font(12, .semibold))
                    .foregroundColor(Theme.inkSoft)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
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
                            Text(CoinLabel.grouped(b.priceCoins)).monospacedDigit()
                        }
                    }
                    .buttonStyle(BulgeButtonStyle(kind: .primary, fullWidth: true, fontSize: 14))
                }
                if gemsRevealed || !economy.canBuyWithCoins(b) {
                    GemPriceButton(price: economy.boosterPriceGems(b), fontSize: 14, fullWidth: true) {
                        economy.buyBoosterWithGems(b)
                    } onShort: {
                        tab = .gems
                    }
                }
            }
            // Fixed price column: coins and gems buttons share one width, the same on every booster row.
            .frame(width: ShopPriceColumn.width)
        }
        .modifier(ShopRowStyle())
    }

    // MARK: Passes tab

    private var passesTab: some View {
        VStack(spacing: 14) {
            if let pass = events.activePass {
                passCard(art: "ev_pass", tint: .gold, title: L("pass.season.title"),
                         subtitle: LF("pass.step", events.progressValue(for: pass), events.goal(for: pass)),
                         progress: Double(events.progressValue(for: pass)) / Double(max(1, events.goal(for: pass))),
                         badge: events.hasPlatinumTrack(pass) ? L("pass.platinum") : (events.hasGoldTrack(pass) ? L("pass.gold") : nil),
                         timer: pass.end) {
                    // Router overlay (as EventsView does): its pack opening / shop pushes show above it.
                    AppRouter.shared.push(.event(pass.id))
                }
            } else if !(rc.bool(.monthlyPassEnabled) || passes.hasMonthlyPremium || passes.monthlyClaimableCount > 0
                        || rc.bool(.yearAlbumEnabled) || passes.yearClaimableCount > 0) {
                // The greyed "Next season soon" row only when the tab would be empty otherwise.
                passCard(art: "ev_upcoming", tint: .cream, title: L("pass.season.title"), subtitle: L("pass.season.none"),
                         progress: nil, badge: nil, timer: nil, action: nil)
            }
            // Round 3: monthly pass and yearly album come later through RC (owners / claimable rewards keep them).
            if rc.bool(.monthlyPassEnabled) || passes.hasMonthlyPremium || passes.monthlyClaimableCount > 0 {
                passCard(art: "medal_calendar", tint: .blue, title: L("pass.monthly.title"),
                         subtitle: LF("pass.monthly.day", passes.monthly.loginDays, passes.monthlyDays),
                         progress: Double(passes.monthly.loginDays) / Double(max(1, passes.monthlyDays)),
                         badge: passes.hasMonthlyPremium ? L("pass.premium") : nil, timer: nil,
                         claimable: passes.monthlyClaimableCount) {
                    withAnimation(.easeOut(duration: 0.25)) { showMonthly = true }
                }
            }
            if rc.bool(.yearAlbumEnabled) || passes.yearClaimableCount > 0 {
                passCard(art: "medal_album", tint: .purple, title: L("pass.year.title"),
                         subtitle: LF("pass.year.sets", passes.yearSetsDone, passes.yearConfig.totalSets),
                         progress: passes.yearProgress,
                         badge: nil, timer: nil, claimable: passes.yearClaimableCount) {
                    withAnimation(.easeOut(duration: 0.25)) { showYear = true }
                }
            }
        }
        .padding(.top, 4)
    }

    private func passCard(art: String, tint: ShopTint, title: String, subtitle: String, progress: Double?,
                          badge: String?, timer: Date?, claimable: Int = 0, action: (() -> Void)?) -> some View {
        Button {
            action?()
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    ShopGlow().frame(width: 96, height: 96)
                    if UIKitArt.has(art) {
                        KitImage(name: art).frame(width: 68, height: 68)
                    } else {
                        SymbolArt("ticket.fill", art: "it_icon_calendar", size: 32, color: Theme.accentDark)
                    }
                }
                .frame(width: 72, height: 72)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(Theme.heading(18))
                        .foregroundColor(tint.text)
                        .shadow(color: tint.text == .white ? .black.opacity(0.4) : .clear, radius: 0, y: 1)
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                        .fixedSize(horizontal: false, vertical: true)
                    if let badge {
                        Text(badge)
                            .font(Theme.font(12, .heavy))
                            .foregroundColor(Theme.ink)
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.goldGradient))
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.8), lineWidth: 1))
                    }
                    if let progress {
                        KitProgressBar(value: progress, fill: .green, height: 18, label: subtitle)
                    } else {
                        Text(subtitle)
                            .font(Theme.font(13, .semibold))
                            .foregroundColor(Theme.inkSoft)
                            .lineLimit(3)
                            .minimumScaleFactor(0.93)
                    }
                    if let timer {
                        TimerLabel(until: timer, font: Theme.font(12, .bold), color: tint.text)
                    }
                }
                Spacer(minLength: 0)
                if action != nil {
                    if UIKitArt.has("ui_round_play") {
                        KitImage(name: "ui_round_play").frame(width: 34, height: 34)
                    } else {
                        Image(systemName: "chevron.forward")
                            .font(.system(size: 16, weight: .heavy))
                            .foregroundColor(Theme.inkSoft)
                    }
                }
            }
            .padding(12)
            .glossyTile(tint, highlight: claimable > 0)
            .overlay(alignment: .topTrailing) {
                if claimable > 0 { Badge(count: claimable).offset(x: 4, y: -6) }
            }
            .mutedWhen(action == nil)
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
    }

    // MARK: Helpers

    private func spendRow(art: String, title: String, subtitle: String?, price: Int,
                          action: @escaping () -> Bool) -> some View {
        HStack(spacing: 12) {
            ZStack {
                ShopGlow(color: Color(hex: "#FFE8A3")).frame(width: 70, height: 70)
                if UIKitArt.has(art) {
                    KitImage(name: art).frame(width: 46, height: 46)
                } else if art == "it_heart" {
                    SymbolArt("heart.fill", art: nil, size: 30, color: Theme.heart)
                } else {
                    CoinIcon(size: 40)
                }
            }
            .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle {
                    Text(subtitle)
                        .font(Theme.font(12, .semibold))
                        .foregroundColor(Theme.inkSoft)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 4)
            GemPriceButton(price: price, fullWidth: true, action: action, onShort: { tab = .gems })
                .frame(width: ShopPriceColumn.width)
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

/// Glossy cream row with a gold rim (shop lists).
struct ShopRowStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(10)
            .glossyTile(.cream, cornerRadius: 16)
    }
}

/// Shop tab face: glossy gold when selected, dark glass otherwise.
struct ShopTabFace: ViewModifier {
    let selected: Bool

    func body(content: Content) -> some View {
        if selected {
            content.glossyTile(.gold, cornerRadius: 14, highlight: true)
        } else {
            content
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black.opacity(0.35)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.gold.opacity(0.6), lineWidth: 1.2))
        }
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
        VStack(spacing: 4) {
            tierArt
                .frame(height: 64 + CGFloat(tier) * 2)
                .frame(maxWidth: .infinity)
                .frame(height: 76)
                // Glow drawn behind, outside layout: a fixed-size glow must not widen the narrow tile.
                .background(ShopGlow(color: tier >= 4 ? Color(hex: "#FFE27A") : Color(hex: "#CFF2FF"))
                    .frame(width: 110, height: 96))
            .overlay(alignment: .bottomTrailing) {
                if first && k > 1 {
                    ShopValueBadge(text: "x\(k)", color: Theme.red, size: 32)
                        .directionalOffset(x: 6, y: 4)
                        .accessibilityLabel(Text(LF("shop.gems.first_bonus", k)))
                }
            }
            if first && k > 1 {
                // First-purchase bonus spelled out: the base amount crossed out above the doubled one (round 12).
                Text(Self.grouped(product.gemsAmount))
                    .font(Theme.font(14, .heavy))
                    .strikethrough(true, color: Color(hex: "#FF6A5E"))
                    .foregroundColor(.white.opacity(0.8))
                    .shadow(color: .black.opacity(0.45), radius: 0, y: 1)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)
                    .accessibilityHidden(true)
            }
            Text(Self.grouped(first && k > 1 ? product.gemsAmount * k : product.gemsAmount))
                .font(Theme.display(22))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.45), radius: 0, y: 1.5)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            BuyButton(product: product, placement: placement)
        }
        .padding(.horizontal, 7)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .glossyTile(tier == 5 ? .purple : .blue, highlight: tag != nil)
        .overlay(alignment: .topLeading) {
            if product.gemsBonusPercent > 0 {
                ShopValueBadge(text: "+\(product.gemsBonusPercent)%", color: Theme.green, size: 36)
                    .directionalOffset(x: -8, y: -10)
            }
        }
        .overlay(alignment: .top) {
            if let tag {
                ShopCornerRibbon(text: tag, color: tier == 5 ? Theme.red : Theme.accentDark)
                    .offset(y: -10)
                    .padding(.leading, product.gemsBonusPercent > 0 ? 22 : 0)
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

    /// "Popular" on the 3rd coin pack, "Best value" on the biggest one.
    private var ribbon: (text: String, color: Color)? {
        switch product {
        case .coinsL: return (L("shop.gems.popular"), Theme.accentDark)
        case .coinsXL: return (L("vip.best_value"), Theme.red)
        default: return nil
        }
    }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                if let art = Self.coinArt(product) {
                    KitImage(name: art)
                        .frame(height: 84)
                        .shadow(color: .black.opacity(0.3), radius: 2, y: 2)
                } else {
                    SymbolArt(product.symbolName, art: product.artName, size: 50, color: product == .noAds ? Theme.red : (product == .packRare ? Theme.blue : Theme.coinDark), weight: .bold)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 88)
            .background(ShopGlow().frame(width: 140, height: 110))
            Text(L("product.\(product.rawValue)"))
                .font(Theme.heading(15))
                .foregroundColor(Theme.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.center)
            if product.contents.isEmpty {
                Text(L("product.\(product.rawValue).desc"))
                    .font(Theme.font(12, .semibold))
                    .foregroundColor(Theme.inkSoft)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            } else {
                // One row when it fits the tile, otherwise wrap (never wider than the tile).
                ViewThatFits(in: .horizontal) {
                    RewardRow(reward: product.contents, iconSize: 24)
                    RewardRow(reward: product.contents, iconSize: 24, wrap: true)
                }
            }
            // Loot box rule: odds of the random packs before the purchase.
            PackOddsButton(reward: product.contents)
            Spacer(minLength: 0)
            BuyButton(product: product, placement: placement)
        }
        .padding(.horizontal, 10)
        .padding(.top, 14)
        .padding(.bottom, 10)
        // Fill the row height so both tiles of a row are equally tall (Igor, Dec 11).
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .glossyTile(.gold, highlight: ribbon != nil)
        // Value stamp from the base coin price ("+38%"), same place as on the gem tiles.
        .overlay(alignment: .topLeading) {
            if let badge = ShopValue.badge(product) {
                ShopValueBadge(text: badge, color: Theme.green, size: 40)
                    .directionalOffset(x: -8, y: -10)
            }
        }
        .overlay(alignment: .top) {
            if let ribbon {
                ShopCornerRibbon(text: ribbon.text, color: ribbon.color)
                    .offset(y: -10)
                    .padding(.leading, ShopValue.badge(product) != nil ? 22 : 0)
            }
        }
    }
}

/// Big bundle card (Packs tab): painted art on a sunburst at the leading side, name, contents or description,
/// odds link and the buy button on the trailing side.
struct BundleCard: View {
    let product: ProductID
    let placement: String

    private var tint: ShopTint {
        switch product {
        case .packRare, .boardRolls: return .blue
        case .livesUnlimited1h: return .purple
        default: return .green
        }
    }

    private var art: String? {
        let candidates: [String]
        switch product {
        case .packRare: candidates = ["ui_bundle_album", "ui_pack_purple", product.artName ?? "", "it_pack_blue"]
        case .jokerBundle: candidates = ["ui_bundle_album", "it_pack_gold", product.artName ?? ""]
        case .offerBossS, .offerBossM, .offerBossL, .nearMiss: candidates = ["ui_bundle_rescue", product.artName ?? ""]
        case .livesUnlimited1h: candidates = ["it_heart_infinite", product.artName ?? ""]
        case .noAds: candidates = [product.artName ?? "", "it_icon_ad_clapper"]
        case .greenhouseKit: candidates = ["gh_seed_t5", "gh_seed_gift", "gh_moonflower_4"]
        case .boardRolls: candidates = ["board_dice", "token_dice_3", "dice_front"]
        default: candidates = [product.artName ?? ""]
        }
        return candidates.first { !$0.isEmpty && UIKitArt.has($0) }
    }

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                ShopGlow().frame(width: 130, height: 130)
                if let art {
                    KitImage(name: art)
                        .frame(width: 88, height: 88)
                        .shadow(color: .black.opacity(0.3), radius: 2, y: 2)
                } else {
                    SymbolArt(product.symbolName, art: product.artName, size: 50, color: Theme.ink, weight: .bold)
                }
            }
            .frame(width: 96, height: 96)
            VStack(alignment: .leading, spacing: 4) {
                Text(L("product.\(product.rawValue)"))
                    .font(Theme.heading(18))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.45), radius: 0, y: 1.5)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .fixedSize(horizontal: false, vertical: true)
                if product.contents.isEmpty {
                    Text(L("product.\(product.rawValue).desc"))
                        .font(Theme.font(12, .bold))
                        .foregroundColor(.white.opacity(0.92))
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    RewardRow(reward: product.contents, iconSize: 22, textColor: .white, wrap: true)
                }
                PackOddsButton(reward: product.contents, color: .white)
                BuyButton(product: product, placement: placement)
            }
        }
        .padding(10)
        .glossyTile(tint)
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
    /// False inside a fullScreenCover (greenhouse): the router's reward reveal would open UNDER the cover,
    /// so the screen shows its own confirmation in `onSuccess`.
    var revealsReward: Bool = true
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
                    if !revealsReward {
                        onSuccess?()
                    } else if reward.displayItems.isEmpty {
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
                    // A second tap while the first purchase is still running is not a failure to report.
                    if reason == StoreService.busyReason { break }
                    AppRouter.shared.showToast(reason == "already_owned" ? L("shop.already_owned") : L("shop.failed"))
                }
            }
        } label: {
            if busy {
                ProgressView().tint(.white)
            } else if let title, let subtitle {
                // Two-line CTA (VIP trial). Round 14: nothing shrinks below 0.75 any more. The title steps
                // 21 pt -> 18 pt -> 18 pt on two lines (uk / ru / ar on iPhone SE); the billed price stays on
                // one 13 pt line when it fits and wraps to two 12 pt lines when it does not.
                VStack(spacing: 2) {
                    ViewThatFits(in: .horizontal) {
                        Text(title).font(Theme.display(21)).lineLimit(1).fixedSize()
                        Text(title).font(Theme.display(18)).lineLimit(1).fixedSize()
                        Text(title).font(Theme.display(18)).lineLimit(2).minimumScaleFactor(0.8)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ViewThatFits(in: .horizontal) {
                        Text(subtitle).font(Theme.font(13, .bold)).lineLimit(1).fixedSize()
                        Text(subtitle).font(Theme.font(12, .bold)).lineLimit(3).minimumScaleFactor(1)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .opacity(0.95)
                }
                .frame(maxWidth: .infinity)
            } else if let title {
                HStack(spacing: 6) {
                    Text(title)
                    Spacer(minLength: 4)
                    Text(priceText ?? storeService.displayPrice(product))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .layoutPriority(1)
                }
            } else {
                // Long local prices ("S$ 149.98", "1 490,00 ₽") must never end in "…": the price keeps its
                // size when it fits and steps down to 13 pt in a narrow three-column tile.
                let price = storeService.displayPrice(product)
                ViewThatFits(in: .horizontal) {
                    Text(price).lineLimit(1).fixedSize()
                    Text(price).font(Theme.display(14)).lineLimit(1).fixedSize()
                    Text(price).font(Theme.display(13)).lineLimit(1).minimumScaleFactor(0.75).allowsTightening(true)
                }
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
                // Round 14: the link carries its own dark plaque, so it reads on every card colour (gold text
                // on a cream tile and brown text on a green one were both near invisible). `color` is kept
                // for the callers but no longer decides the contrast.
                HStack(spacing: 5) {
                    Text("%")
                        .font(Theme.display(12))
                        .foregroundColor(Theme.ink)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Theme.goldGradient))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 1))
                        .accessibilityHidden(true)
                    Text(L("pack.odds"))
                        .font(Theme.font(13, .heavy))
                        .foregroundColor(Theme.cream)
                        .underline()
                        .lineLimit(1)
                        .fixedSize()
                }
                .padding(.leading, 3)
                .padding(.trailing, 10)
                .frame(height: 26)
                .background(Capsule().fill(Theme.ink.opacity(0.86)))
                .overlay(Capsule().strokeBorder(Theme.goldLight.opacity(0.55), lineWidth: 1))
                .frame(minHeight: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $shown) {
                PackOddsSheet(types: types)
            }
        }
    }
}

/// Odds table per pack type (same numbers as the pack_open "Odds" popup), in the game's own style
/// (Igor: the old system List looked like a settings screen, dark and foreign).
struct PackOddsSheet: View {
    let types: [PackType]
    @ObservedObject private var album = Album.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 18) {
                ZStack {
                    KitRibbon(title: L("pack.odds"))
                    HStack {
                        Spacer()
                        IconButton("xmark", size: 40, kind: .red) { dismiss() }
                    }
                }
                .padding(.top, 12)
                ForEach(types) { type in
                    card(type)
                }
                VStack(spacing: 6) {
                    if album.isGoldBlocked() {
                        Text(L("pack.gold_blocked"))
                            .font(Theme.font(13, .bold))
                            .foregroundColor(Theme.red)
                    }
                    Text(L("pack.dupes_note"))
                        .font(Theme.font(14, .bold))
                        .foregroundColor(Theme.inkSoft)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .kitPanel(.small)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .frame(width: geo.size.width)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .museumBackground("bg_shop")
    }

    private func card(_ type: PackType) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                KitImage(name: type == .gold ? "it_pack_gold" : type == .rare ? "it_pack_purple" : "it_pack_blue")
                    .scaledToFit()
                    .frame(width: 44, height: 44)
                Text(type.displayName)
                    .font(Theme.heading(22))
                    .foregroundColor(Theme.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            ForEach(Array(album.oddsTable(for: type).enumerated()), id: \.offset) { _, row in
                HStack(spacing: 10) {
                    RarityStars(rarity: row.rarity, size: 16)
                        .frame(width: 104, alignment: .leading)
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.black.opacity(0.08))
                            Capsule().fill(Theme.goldFrameGradient)
                                .frame(width: max(8, g.size.width * CGFloat(min(row.percent, 100)) / 100))
                        }
                    }
                    .frame(height: 10)
                    Text(String(format: "%.1f%%", row.percent))
                        .font(Theme.display(16))
                        .foregroundColor(Theme.ink)
                        .monospacedDigit()
                        .frame(width: 62, alignment: .trailing)
                }
            }
            Divider().overlay(Theme.gold.opacity(0.5))
            Text(LF("pack.odds_cards", album.cardsPerPack(type)))
                .font(Theme.font(15, .heavy))
                .foregroundColor(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            if album.guaranteedRarity(type) > 1 {
                Text(LF("pack.guaranteed", album.guaranteedRarity(type)))
                    .font(Theme.font(15, .heavy))
                    .foregroundColor(Theme.accentDark)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .kitPanel(.popup)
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
                        .lineLimit(2)
                        .minimumScaleFactor(1)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(SkinText.name(item))
                        .font(Theme.font(16, .heavy))
                        .foregroundColor(Theme.ink)
                        .readableLines(SkinText.name(item))
                }
                Spacer(minLength: 0)
                if UIKitArt.has("ui_round_play") {
                    KitImage(name: "ui_round_play").frame(width: 30, height: 30)
                } else {
                    Image(systemName: "chevron.forward").foregroundColor(Theme.inkSoft)
                }
            }
            .modifier(ShopRowStyle())
        }
        .buttonStyle(.plain)
    }
}

/// Width of the price / action column on the shop's list rows (skins, boosters, spend rows): every row's
/// button is the same size whatever the price or state ("Equip", 25, 1 200).
enum ShopPriceColumn {
    static let width: CGFloat = 104
}
