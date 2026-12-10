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
                    ScrollView { content.padding(16) }
                }
                .museumBackground("bg_shop")
            } else {
                // Embedded in the shop: the close X stays at the top of the paywall (44 pt hit area).
                content
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .overlay(alignment: .topTrailing) { closeButton(dismissEmbedded) }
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
        VStack(spacing: 14) {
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
        VStack(spacing: 6) {
            if UIKitArt.has("it_icon_crown") {
                KitImage(name: "it_icon_crown")
                    .frame(width: 64, height: 64)
                    .shadow(color: Theme.goldLight.opacity(0.6), radius: 10)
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
                .font(Theme.font(14, .semibold))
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
            HStack(spacing: 10) {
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
                Button(L("vip.manage")) {
                    Task { await storeService.showManageSubscriptions() }
                }
                .buttonStyle(BulgeButtonStyle(kind: .secondary, fontSize: 15))
            }
        }
        .creamPanel()
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Interstitials are off at launch (RC ads_inter_daily_cap 0): "no ads" would sell nothing then.
            if AdsService.interstitialsEnabled {
                benefit("nosign", L("vip.benefit.no_ads"))
            }
            benefit("arrow.counterclockwise.circle.fill", L("vip.benefit.free_continue"))
            benefit("diamond.fill", LF("vip.benefit.daily_gems", economy.vipDailyGems))
            benefit("heart.fill", LF("vip.benefit.lives", RemoteConfigService.shared.int(.vipExtraLives),
                                      RemoteConfigService.shared.int(.vipRegenMin)))
            // Round 3: no paid undo by default (puzzle players read it as a paid hint); RC can bring it back.
            if RemoteConfigService.shared.int(.vipExtraFreeUndos) > 0 {
                benefit("arrow.uturn.backward", LF("vip.benefit.undo", RemoteConfigService.shared.int(.vipExtraFreeUndos)))
            }
            benefit("paintbrush.pointed.fill", L("vip.benefit.skin"))
            benefit("crown.fill", L("vip.benefit.frame"))
            benefit("play.rectangle.fill", LF("vip.benefit.ladder", RemoteConfigService.shared.int(.vipAdLadderMultiplier)))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .creamPanel()
    }

    private func benefit(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 10) {
            SymbolArt(symbol, art: Self.perkArt(symbol), size: 17, color: Theme.accentDark)
                .frame(width: 26)
            Text(text)
                .font(Theme.font(15, .semibold))
                .foregroundColor(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Painted icon for a perk symbol (nil = keep the SF Symbol).
    private static func perkArt(_ symbol: String) -> String? {
        switch symbol {
        case "diamond.fill": return "it_gem"
        case "heart.fill": return "it_heart"
        case "crown.fill": return "it_icon_crown"
        case "play.rectangle.fill": return "it_icon_ad_clapper"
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
        VStack(spacing: 10) {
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
                .font(Theme.font(11, .heavy))
                .foregroundColor(.white)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(Theme.red))
        }
        if isCurrent {
            Text(L("vip.current"))
                .font(Theme.font(11, .heavy))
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
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(isSelected ? Theme.green : Theme.inkSoft)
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
            .padding(12)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.creamGradient))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isSelected ? Theme.green : Theme.gold, lineWidth: isSelected ? 3 : 1.5))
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
            VStack(spacing: 6) {
                HStack(spacing: 10) { legalLinks }
                HStack(spacing: 10) { restoreLinks }
            }
            .lineLimit(2)
            .minimumScaleFactor(0.6)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)   // takes the 2nd line instead of "…"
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
