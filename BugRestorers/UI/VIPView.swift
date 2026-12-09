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
                        IconButton("xmark", size: 38, kind: .secondary) {
                            onClose()
                        }
                        .accessibilityLabel(Text(L("common.close")))
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 6)
                    ScrollView { content.padding(16) }
                }
                .museumBackground()
            } else {
                content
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

    private var content: some View {
        VStack(spacing: 14) {
            hero
            if economy.isVIP { memberCard }
            benefits
            plans
            cta
            terms
            links
        }
    }

    // MARK: Sections

    private var hero: some View {
        VStack(spacing: 6) {
            Image(systemName: "crown.fill")
                .font(.system(size: 44, weight: .heavy))
                .foregroundStyle(Theme.goldGradient)
            Text(L("vip.title"))
                .font(Theme.font(26, .heavy))
                .foregroundColor(Theme.textOnDark)
                .multilineTextAlignment(.center)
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
            benefit("nosign", L("vip.benefit.no_ads"))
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
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(Theme.accentDark)
                .frame(width: 26)
            Text(text)
                .font(Theme.font(15, .semibold))
                .foregroundColor(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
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
                    HStack(spacing: 6) {
                        Text(L("vip.plan.\(pid.rawValue)"))
                            .font(Theme.font(17, .heavy))
                            .foregroundColor(Theme.ink)
                        if pid == .vipYearly {
                            Text(L("vip.best_value"))
                                .font(Theme.font(11, .heavy))
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Theme.red))
                        }
                        if isCurrent {
                            Text(L("vip.current"))
                                .font(Theme.font(11, .heavy))
                                .foregroundColor(Theme.ink)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Theme.goldGradient))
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
                    .minimumScaleFactor(0.7)
            }
            .padding(12)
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
        let canBuy = storeService.canPurchase(selected)
        return VStack(spacing: 6) {
            BuyButton(product: selected, placement: "paywall_\(placement)", title: title) {
                AppRouter.shared.showToast(L("vip.welcome"))
            }
            .disabled(!canBuy)
            .opacity(canBuy ? 1 : 0.5)
            Text(trial != nil ? LF("vip.cta_note_trial", trial ?? 0, priceLine(selected)) : LF("vip.cta_note", priceLine(selected)))
                .font(Theme.font(13, .heavy))
                .foregroundColor(Theme.textOnDark)
                .multilineTextAlignment(.center)
        }
    }

    private var terms: some View {
        Text(LF("vip.terms", L("vip.group_name")))
            .font(Theme.font(11, .medium))
            .foregroundColor(Theme.textOnDarkSoft)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var links: some View {
        // One row when it fits, else two rows (long languages: no "..." in legal links).
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { legalLinks; sep; restoreLinks }
                .lineLimit(1).fixedSize()
            VStack(spacing: 6) {
                HStack(spacing: 14) { legalLinks }
                HStack(spacing: 14) { restoreLinks }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .font(Theme.font(12, .bold))
        .foregroundColor(Theme.goldLight)
    }

    private var sep: some View { Text("|").foregroundColor(Theme.textOnDarkSoft) }

    @ViewBuilder private var legalLinks: some View {
        Link(L("settings.terms"), destination: AppLinks.terms)
        sep
        Link(L("settings.privacy"), destination: AppLinks.privacyPolicy)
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
