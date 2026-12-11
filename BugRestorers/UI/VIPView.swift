//
//  VIPView.swift
//  UI
//
//  VIP paywall «Клуб реставраторов» (Restorers Club): weekly / monthly / yearly auto-renewable
//  plans of one subscription group. App Store rules (Guideline 3.1.2, Schedule 2):
//  - the billed amount and period are the most prominent price on every plan and the CTA;
//  - a free trial is mentioned only when StoreKit says the player is eligible, and always as
//    "N days free, then <price> per <period>";
//  - auto-renewal terms, cancellation (at least 24 h before the period ends), Terms of Use (EULA)
//    and Privacy Policy links, Restore Purchases and Manage Subscription are on the screen.
//  Embedded in the shop VIP tab (onClose nil) or shown full screen (onClose set).
//

import SwiftUI

struct VIPView: View {
    let placement: String
    var onClose: (() -> Void)? = nil
    /// Embedded mode (shop tab): what the close X does. nil = close the shop overlay, or leave the home Shop tab.
    var onDismiss: (() -> Void)? = nil

    @ObservedObject private var storeService = StoreService.shared
    @ObservedObject private var economy = Economy.shared
    @State private var selected: ProductID = ProductID(rawValue: RemoteConfigService.shared.string(.vipDefaultPlan)) ?? .vipYearly
    @State private var restoring = false

    var body: some View {
        Group {
            if let onClose {
                VStack(spacing: 0) {
                    HStack {
                        Spacer()
                        closeButton(onClose)
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 6)
                    // Fits the screen; scrolls only when it truly cannot (iPhone SE + long languages).
                    FitOrScroll { content.padding(16) }
                }
                .museumBackground("bg_shop")
            } else {
                // Embedded in the shop: the close X stays at the top of the paywall (44 pt hit area).
                FitOrScroll {
                    content
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 8)
                }
                .overlay(alignment: .topTrailing) { closeButton(dismissEmbedded).padding(.trailing, 8) }
            }
        }
        .onAppear {
            // RC `vip_default_plan` may name a plan that is hidden (weekly): fall back to the yearly plan.
            if !visiblePlans.contains(selected) { selected = .vipYearly }
            if onClose != nil { Analytics.screen("vip_paywall") }
            storeService.paywallShown(placement: placement)
            Task {
                await storeService.loadProductsIfNeeded()
                await storeService.refreshIntroEligibility()
            }
        }
        .onDisappear { storeService.paywallClosed(placement: placement) }
    }

    /// Always-visible close X: 44 pt hit area, top-trailing (mirrors in RTL).
    private func closeButton(_ action: @escaping () -> Void) -> some View {
        IconButton("xmark", size: 44, kind: .secondary) { action() }
            .accessibilityLabel(Text(L("common.close")))
    }

    /// Embedded close: the caller's action, else close the shop overlay, else leave the home Shop tab.
    @MainActor private func dismissEmbedded() {
        if let onDismiss { onDismiss(); return }
        let router = AppRouter.shared
        if let shop = router.overlays.last(where: { if case .shop = $0 { return true } else { return false } }) {
            router.dismiss(shop)
        } else {
            withAnimation(.easeOut(duration: 0.2)) { router.homeTab = .museum }
        }
    }

    private var content: some View {
        VStack(spacing: 10) {
            hero
            if economy.isVIP { memberCard }
            benefits
            plans
            cta
            // Links right under the CTA (visible without scrolling in long languages like ru),
            // the auto-renew legal text below them in a compact caption.
            links
            terms
        }
    }

    // MARK: Sections

    private var hero: some View {
        VStack(spacing: 4) {
            if let art = ["med_vip", "it_icon_crown"].first(where: { UIKitArt.has($0) }) {
                KitImage(name: art)
                    .frame(width: 84, height: 84)
                    .shadow(color: Theme.goldLight.opacity(0.7), radius: 12)
                    .background(ShopGlow().frame(width: 170, height: 130))
            } else {
                Image(systemName: "crown.fill")
                    .font(.system(size: 44, weight: .heavy))
                    .foregroundStyle(Theme.goldGradient)
            }
            Text(L("vip.title"))
                .font(Theme.heading(26))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundColor(Theme.textOnDark)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Text(L("vip.subtitle"))
                .font(Theme.font(13, .semibold))
                .foregroundColor(Theme.textOnDarkSoft)
                .multilineTextAlignment(.center)
        }
    }

    private var memberCard: some View {
        let state = economy.vipState
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                VIPBadge(size: 15)
                Text(L("vip.member"))
                    .font(Theme.font(17, .heavy))
                    .foregroundColor(Theme.ink)
                Spacer()
            }
            if let exp = state.expiresAt {
                Text(LF(state.willAutoRenew ? "vip.renews_on" : "vip.ends_on", Self.dateText(exp)))
                    .font(Theme.font(13, .semibold))
                    .foregroundColor(Theme.inkSoft)
            }
            if state.graceUntil != nil {
                Text(L("vip.billing_issue"))
                    .font(Theme.font(13, .bold))
                    .foregroundColor(Theme.red)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { memberButtons }
                VStack(alignment: .leading, spacing: 8) { memberButtons }
            }
        }
        .creamPanel()
    }

    /// Claim gift + manage subscription; labels stay on one line (ja "サブスクリプションを管理" broke mid-word).
    @ViewBuilder private var memberButtons: some View {
        if economy.canClaimVIPDaily {
            Button {
                if economy.claimVIPDaily() != nil {
                    SoundEngine.shared.play(.coin)
                    Haptics.shared.success()
                }
            } label: {
                HStack(spacing: 4) {
                    Text(L("vip.daily.claim"))
                    GemIcon(size: 16)
                    Text("+\(economy.vipDailyGems)")
                }
            }
            .buttonStyle(BulgeButtonStyle(kind: .green, fontSize: 15))
        }
        Button {
            Task { await storeService.showManageSubscriptions() }
        } label: {
            Text(L("vip.manage"))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .buttonStyle(BulgeButtonStyle(kind: .secondary, fontSize: 15))
    }

    /// Perks as a two-column grid of painted icons with short captions (no long list to scroll).
    private var benefits: some View {
        var perks: [(String, String)] = []
        // Interstitials are off at launch (RC ads_inter_daily_cap 0): "no ads" would sell nothing then.
        if AdsService.interstitialsEnabled {
            perks.append(("nosign", L("vip.benefit.no_ads")))
        }
        perks.append(("arrow.counterclockwise.circle.fill", L("vip.benefit.free_continue")))
        perks.append(("diamond.fill", LF("vip.benefit.daily_gems", economy.vipDailyGems)))
        perks.append(("heart.fill", LF("vip.benefit.lives", RemoteConfigService.shared.int(.vipExtraLives),
                                       RemoteConfigService.shared.int(.vipRegenMin))))
        // Round 3: no paid undo by default (puzzle players read it as a paid hint); RC can bring it back.
        if RemoteConfigService.shared.int(.vipExtraFreeUndos) > 0 {
            perks.append(("arrow.uturn.backward", LF("vip.benefit.undo", RemoteConfigService.shared.int(.vipExtraFreeUndos))))
        }
        perks.append(("paintbrush.pointed.fill", L("vip.benefit.skin")))
        perks.append(("crown.fill", L("vip.benefit.frame")))
        perks.append(("play.rectangle.fill", LF("vip.benefit.ladder", RemoteConfigService.shared.int(.vipAdLadderMultiplier))))
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 8, alignment: .leading),
                                   GridItem(.flexible(), spacing: 8, alignment: .leading)],
                         alignment: .leading, spacing: 6) {
            ForEach(Array(perks.enumerated()), id: \.offset) { _, perk in benefit(perk.0, perk.1) }
        }
        .padding(10)
        .glossyTile(.cream, cornerRadius: 16)
    }

    private func benefit(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 6) {
            SymbolArt(symbol, art: Self.perkArt(symbol), size: 18, color: Theme.accentDark)
                .frame(width: 28, height: 28)
            // 12 pt floor, up to 3 lines (ru "+2 к запасу жизней, новая жизнь каждые 20 мин" was cut to "20…").
            Text(text)
                .font(Theme.font(12, .bold))
                .foregroundColor(Theme.ink)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    /// Painted icon for a perk symbol (nil = keep the SF Symbol).
    private static func perkArt(_ symbol: String) -> String? {
        switch symbol {
        case "diamond.fill": return "it_gem"
        case "heart.fill": return "it_heart"
        case "crown.fill": return "it_frame_gold"
        case "play.rectangle.fill": return "it_icon_ad_clapper"
        case "nosign": return "ui_badge_lock"
        case "arrow.counterclockwise.circle.fill": return "ui_round_play"
        case "paintbrush.pointed.fill": return "medal_brush"
        case "arrow.uturn.backward": return BoosterID.undo.artName
        default: return nil
        }
    }

    /// Round 3: weekly plan only with RC `vip_weekly_enabled` (or for a current weekly subscriber).
    private var visiblePlans: [ProductID] {
        let current = economy.isVIP ? economy.vipState.product : nil
        return ProductID.paywallPlans(weeklyEnabled: RemoteConfigService.shared.bool(.vipWeeklyEnabled),
                                      currentPlan: current)
    }

    private var plans: some View {
        VStack(spacing: 8) {
            ForEach(visiblePlans) { pid in
                planRow(pid)
            }
        }
    }

    private func planName(_ pid: ProductID) -> some View {
        Text(L("vip.plan.\(pid.rawValue)"))
            .font(Theme.font(17, .heavy))
            .foregroundColor(Theme.ink)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder private func planBadges(_ pid: ProductID, isCurrent: Bool) -> some View {
        if pid == .vipYearly {
            // Sized to its text (de "Bester Wert" was cut to "Bester W…"): never truncates.
            Text(L("vip.best_value"))
                .font(Theme.font(12, .heavy))
                .foregroundColor(.white)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(Theme.red))
        }
        if isCurrent {
            Text(L("vip.current"))
                .font(Theme.font(12, .heavy))
                .foregroundColor(Theme.ink)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(Theme.goldGradient))
        }
    }

    private func planRow(_ pid: ProductID) -> some View {
        let isSelected = selected == pid
        let isCurrent = economy.isVIP && economy.vipState.productId == pid.rawValue
        let trial = storeService.trialDaysIfEligible(pid)
        return Button {
            selected = pid
            Haptics.shared.selection()
        } label: {
            HStack(spacing: 12) {
                Group {
                    if isSelected, UIKitArt.has("ui_badge_check") {
                        KitImage(name: "ui_badge_check")
                    } else {
                        Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(isSelected ? Theme.green : Theme.inkSoft)
                    }
                }
                .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 2) {
                    // Plan name and its badges on one row when they fit, else the badges go under the name
                    // (pt-BR "Anual" was squeezed to "A…" by "Melhor custo-benefício").
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) {
                            planName(pid)
                            planBadges(pid, isCurrent: isCurrent)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            planName(pid)
                            HStack(spacing: 6) { planBadges(pid, isCurrent: isCurrent) }
                        }
                    }
                    if let perWeek = storeService.pricePerWeek(pid), pid != .vipWeekly {
                        Text(LF("vip.per_week", perWeek))
                            .font(Theme.font(12, .semibold))
                            .foregroundColor(Theme.inkSoft)
                    }
                    if let trial {
                        Text(LF("vip.trial_then", trial, priceLine(pid)))
                            .font(Theme.font(12, .bold))
                            .foregroundColor(Theme.greenDark)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 4)
                // The billed amount and period: the most prominent price.
                Text(priceLine(pid))
                    .font(Theme.font(17, .heavy))
                    .foregroundColor(Theme.ink)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .layoutPriority(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .glossyTile(isSelected ? .gold : .cream, cornerRadius: 16, highlight: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var cta: some View {
        let trial = storeService.trialDaysIfEligible(selected)
        let title = trial != nil ? LF("vip.cta_trial", trial ?? 0) : L("vip.cta")
        // Trial: "Try 3 days free" + "then $49.99 / year, cancel anytime" under it (the trial is stated once,
        // no extra note below); otherwise the price per period on the button and the auto-renew note below.
        let subtitle: String? = trial.map { _ in LF("vip.cta_trial_sub", priceLine(selected)) }
        let canBuy = storeService.canPurchase(selected)
        return VStack(spacing: 6) {
            BuyButton(product: selected, placement: "paywall_\(placement)", title: title,
                      subtitle: subtitle, priceText: priceLine(selected)) {
                AppRouter.shared.showToast(L("vip.welcome"))
            }
            .disabled(!canBuy)
            .opacity(canBuy ? 1 : 0.5)
            if trial == nil {
                Text(LF("vip.cta_note", priceLine(selected)))
                    .font(Theme.font(13, .heavy))
                    .foregroundColor(Theme.textOnDark)
                    .multilineTextAlignment(.center)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)   // ru "Отмена в любой момент…" wraps, never "…"
            }
        }
    }

    private var terms: some View {
        Text(LF("vip.terms", L("vip.group_name")))
            .font(Theme.font(9.5, .medium))
            .foregroundColor(Theme.textOnDarkSoft)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var links: some View {
        // One row when it fits, else two centered rows; each link may wrap to 2 lines (never "...").
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { legalLinks; sep; restoreLinks }
                .lineLimit(1).fixedSize()
            // Two centered rows; each link stays on one line and shrinks a little (ja "サブスクリプショ/ン" wrapped
            // mid-word when it was allowed a 2nd line).
            VStack(spacing: 6) {
                HStack(spacing: 10) { legalLinks }
                HStack(spacing: 10) { restoreLinks }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .multilineTextAlignment(.center)
        }
        .font(Theme.font(12, .bold))
        .foregroundColor(Theme.goldLight)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
    }

    private var sep: some View { Text("|").foregroundColor(Theme.textOnDarkSoft) }

    @ViewBuilder private var legalLinks: some View {
        // Short labels (ru "Условия использования (EULA)" was cut to "Условия использования (EU…").
        Link(L("vip.link.terms"), destination: AppLinks.terms)
        sep
        Link(L("vip.link.privacy"), destination: AppLinks.privacyPolicy)
    }

    @ViewBuilder private var restoreLinks: some View {
        Button(restoring ? L("common.wait") : L("shop.restore")) {
            guard !restoring else { return }
            restoring = true
            Task { @MainActor in
                let n = await storeService.restore()
                restoring = false
                AppRouter.shared.showToast(n > 0 ? LF("shop.restored", n) : L("shop.restored_none"))
            }
        }
        if economy.vipState.product != nil {
            sep
            Button(L("vip.manage")) { Task { await storeService.showManageSubscriptions() } }
        }
    }

    // MARK: Text helpers

    /// "$49.99 / year".
    private func priceLine(_ pid: ProductID) -> String {
        LF("vip.price_per.\(pid.vipPeriod?.rawValue ?? "month")", storeService.displayPrice(pid))
    }

    private static func dateText(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Loc.locale
        f.dateStyle = .medium
        f.timeStyle = .none
        return f.string(from: d)
    }
}
