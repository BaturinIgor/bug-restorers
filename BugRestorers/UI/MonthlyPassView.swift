//
//  MonthlyPassView.swift
//  UI
//
//  «Месячный пропуск»: 30 login days, a free and a premium (monthly_pass) reward per day.
//  «Годовой альбом»: album sets collected across the 6 album seasons of the year, milestones
//  and the final legendary reward (skin + profile frame).
//

import SwiftUI

struct MonthlyPassView: View {
    let onClose: () -> Void
    @ObservedObject private var passes = Passes.shared
    @ObservedObject private var storeService = StoreService.shared

    var body: some View {
        let m = passes.monthly
        let days = passes.monthlyDays
        VStack(spacing: 10) {
            ScreenHeader(title: L("pass.monthly.title"), onBack: onClose)
            VStack(spacing: 6) {
                Text(LF("pass.monthly.day", m.loginDays, days))
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.textOnDark)
                ProgressBar(value: Double(m.loginDays) / Double(max(1, days)), height: 14, tint: Theme.gold, label: nil)
                Text(L("pass.monthly.rule"))
                    .font(Theme.font(12, .semibold))
                    .foregroundColor(Theme.textOnDarkSoft)
                    .multilineTextAlignment(.center)
                if !m.premium {
                    BuyButton(product: .monthlyPass, placement: "monthly_pass", title: L("pass.monthly.buy"))
                    // The premium track contains card packs: odds before the purchase (loot box rule).
                    PackOddsButton(types: premiumPackTypes, color: Theme.goldLight)
                } else if m.premiumCarry == 0 {
                    Text(L("pass.monthly.premium_active"))
                        .font(Theme.font(14, .heavy))
                        .foregroundColor(Theme.goldLight)
                }
            }
            .padding(.horizontal, 16)

            HStack(spacing: 6) {
                Text("").frame(width: 34)
                Text(L("pass.free")).frame(maxWidth: .infinity)
                Text(L("pass.premium")).frame(maxWidth: .infinity)
            }
            .font(Theme.font(13, .heavy))
            .foregroundColor(Theme.goldLight)
            .padding(.horizontal, 12)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(1...max(1, days), id: \.self) { d in
                            dayRow(d, reached: d <= m.loginDays, premium: m.premium).id(d)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 30)
                }
                .onAppear { proxy.scrollTo(max(1, m.loginDays), anchor: .center) }
            }
        }
        .museumBackground("bg_shop")
        .onAppear {
            Analytics.screen("monthly_pass")
            passes.registerLogin()
        }
    }

    /// Pack types on the premium track of the current config.
    private var premiumPackTypes: [PackType] {
        let premium = passes.monthlyConfig.premium
        return PackType.allCases.filter { t in premium.contains { $0.packCount(t) > 0 } }
    }

    private func dayRow(_ d: Int, reached: Bool, premium: Bool) -> some View {
        let cfg = passes.monthlyConfig
        return HStack(spacing: 6) {
            Text("\(d)")
                .font(Theme.font(14, .heavy))
                .foregroundColor(reached ? .white : Theme.textOnDarkSoft)
                .frame(width: 34, height: 34)
                .background(Circle().fill(reached ? Theme.green : Theme.backgroundLift))
                .overlay(Circle().strokeBorder(Theme.gold, lineWidth: 2))
            cell(cfg.reward(day: d, premium: false), day: d, isPremium: false, reached: reached, unlocked: true)
            cell(cfg.reward(day: d, premium: true), day: d, isPremium: true, reached: reached, unlocked: premium)
        }
    }

    private func cell(_ reward: RewardBundle, day: Int, isPremium: Bool, reached: Bool, unlocked: Bool) -> some View {
        let claimed = passes.isMonthlyClaimed(day: day, premium: isPremium)
        let canClaim = passes.canClaimMonthly(day: day, premium: isPremium)
        return Button {
            if let r = passes.claimMonthly(day: day, premium: isPremium) {
                SoundEngine.shared.play(.coin)
                Haptics.shared.success()
                if r.packs.values.reduce(0, +) > 0 { AppRouter.shared.push(.packOpen) }
            }
        } label: {
            HStack(spacing: 6) {
                RewardRow(reward: reward, iconSize: 15)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                Image(systemName: claimed ? "checkmark.circle.fill" : (unlocked ? (reached ? "gift.fill" : "lock.open") : "lock.fill"))
                    .foregroundColor(claimed ? Theme.green : (canClaim ? Theme.accentDark : Theme.inkSoft))
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isPremium ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.creamGradient)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(canClaim ? Theme.green : Color.clear, lineWidth: 3))
            .opacity(unlocked ? 1 : 0.6)
        }
        .buttonStyle(.plain)
        .disabled(!canClaim)
    }
}

struct YearAlbumView: View {
    let onClose: () -> Void
    @ObservedObject private var passes = Passes.shared

    var body: some View {
        let cfg = passes.yearConfig
        let done = passes.yearSetsDone
        VStack(spacing: 10) {
            ScreenHeader(title: L("pass.year.title"), onBack: onClose)
            ScrollView {
                VStack(spacing: 12) {
                    VStack(spacing: 6) {
                        Text(LF("pass.year.sets", done, cfg.totalSets))
                            .font(Theme.font(18, .heavy))
                            .foregroundColor(Theme.textOnDark)
                        ProgressBar(value: passes.yearProgress, height: 16, tint: Theme.gold, label: nil)
                        Text(LF("pass.year.rule", max(1, cfg.seasons.count), cfg.setsPerSeason))
                            .font(Theme.font(12, .semibold))
                            .foregroundColor(Theme.textOnDarkSoft)
                            .multilineTextAlignment(.center)
                    }
                    ForEach(cfg.milestones, id: \.sets) { m in
                        milestoneRow(sets: m.sets, reward: m.reward, done: done,
                                     claimed: passes.yearAlbum.claimedMilestones.contains(m.sets),
                                     canClaim: passes.canClaimYearMilestone(m.sets), legendary: false) {
                            passes.claimYearMilestone(m.sets)
                        }
                    }
                    milestoneRow(sets: cfg.finalReward.sets, reward: cfg.finalReward.reward, done: done,
                                 claimed: passes.yearAlbum.finalClaimed, canClaim: passes.canClaimYearFinal,
                                 legendary: true) {
                        passes.claimYearFinal()
                    }
                }
                .padding(16)
            }
        }
        .museumBackground("bg_shop")
        .onAppear { Analytics.screen("year_album") }
    }

    private func milestoneRow(sets: Int, reward: RewardBundle, done: Int, claimed: Bool, canClaim: Bool,
                              legendary: Bool, claim: @escaping () -> RewardBundle?) -> some View {
        HStack(spacing: 12) {
            VStack(spacing: 2) {
                Image(systemName: legendary ? "crown.fill" : "books.vertical.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(legendary ? Theme.goldDark : Theme.accentDark)
                Text("\(sets)")
                    .font(Theme.font(14, .heavy))
                    .foregroundColor(Theme.ink)
            }
            .frame(width: 48)
            VStack(alignment: .leading, spacing: 4) {
                if legendary {
                    Text(L("pass.year.legendary"))
                        .font(Theme.font(15, .heavy))
                        .foregroundColor(Theme.ink)
                }
                RewardRow(reward: reward, iconSize: 16)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                ProgressBar(value: min(1, Double(done) / Double(max(1, sets))), height: 8, tint: Theme.green, label: nil)
            }
            Spacer(minLength: 4)
            if claimed {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(Theme.green)
            } else {
                Button(L("common.claim")) {
                    if let r = claim() {
                        SoundEngine.shared.play(.coin)
                        Haptics.shared.success()
                        if r.packs.values.reduce(0, +) > 0 { AppRouter.shared.push(.packOpen) }
                    }
                }
                .buttonStyle(BulgeButtonStyle(kind: .green, fontSize: 14))
                .disabled(!canClaim)
                .opacity(canClaim ? 1 : 0.5)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(legendary ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.creamGradient)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.gold, lineWidth: 1.5))
    }
}
