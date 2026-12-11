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
        let days = max(1, passes.monthlyDays)
        // Pinned to the screen width (round 10: the header ran edge to edge, the back button sat at x = 0).
        GeometryReader { geo in
            VStack(spacing: 8) {
                ScreenHeader(title: L("pass.monthly.title"), onBack: onClose)
                    .padding(.horizontal, 4)
                VStack(spacing: 8) {
                    Text(LF("pass.monthly.day", m.loginDays, days))
                        .font(Theme.font(16, .heavy))
                        .foregroundColor(Theme.textOnDark)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    KitProgressBar(value: Double(m.loginDays) / Double(days), fill: .gold, height: 18)
                    PassPrizeBanner(grandPrize: passes.monthlyConfig.reward(day: days, premium: true),
                                    caption: LF("pass.banner.grand_day", days),
                                    headline: m.premium ? L("pass.banner.owned") : L("pass.banner.premium_more"),
                                    total: premiumTotal)
                    if !m.premium {
                        BuyButton(product: .monthlyPass, placement: "monthly_pass", title: L("pass.monthly.buy"))
                        // The premium track contains card packs: odds before the purchase (loot box rule).
                        PackOddsButton(types: premiumPackTypes, color: Theme.goldLight)
                    } else if m.premiumCarry == 0 {
                        Text(L("pass.monthly.premium_active"))
                            .font(Theme.font(14, .heavy))
                            .foregroundColor(Theme.goldLight)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(L("pass.monthly.rule"))
                        .font(Theme.font(12, .semibold))
                        .foregroundColor(Theme.textOnDarkSoft)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 16)

                // Vertical track over the rest of the screen: free on the left, the day rail, premium on the
                // right; opens on today.
                PassTrackList(steps: days, reached: m.loginDays, current: max(1, m.loginDays),
                              columns: [(title: L("pass.free"), tint: ShopTint.blue, art: "it_icon_gift"),
                                        (title: L("pass.premium"), tint: ShopTint.gold, art: "it_icon_crown")]) { c, d in
                    cell(passes.monthlyConfig.reward(day: d, premium: c == 1), day: d, isPremium: c == 1,
                         reached: d <= m.loginDays, unlocked: c == 0 || m.premium)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .frame(maxHeight: .infinity)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
        .museumBackground("bg_shop")
        .onAppear {
            Analytics.screen("monthly_pass")
            passes.registerLogin()
        }
    }

    /// Everything the premium track gives over the month.
    private var premiumTotal: RewardBundle {
        passes.monthlyConfig.premium.reduce(RewardBundle.empty, +)
    }

    /// Pack types on the premium track of the current config.
    private var premiumPackTypes: [PackType] {
        let premium = passes.monthlyConfig.premium
        return PackType.allCases.filter { t in premium.contains { $0.packCount(t) > 0 } }
    }

    private func cell(_ reward: RewardBundle, day: Int, isPremium: Bool, reached: Bool, unlocked: Bool) -> some View {
        let claimed = passes.isMonthlyClaimed(day: day, premium: isPremium)
        let canClaim = passes.canClaimMonthly(day: day, premium: isPremium)
        let state: TrackCellState = claimed ? .claimed : (canClaim ? .claimable : (unlocked ? .pending : .locked))
        return PassRewardTile(reward: reward, tint: isPremium ? .gold : .blue, state: state) {
            if let r = passes.claimMonthly(day: day, premium: isPremium) {
                SoundEngine.shared.play(.coin)
                Haptics.shared.success()
                if r.packs.values.reduce(0, +) > 0 { AppRouter.shared.push(.packOpen) }
            }
        }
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
            // Fits the screen; scrolls only when a long milestone list truly cannot fit.
            FitOrScroll {
                VStack(spacing: 10) {
                    VStack(spacing: 6) {
                        if UIKitArt.has("medal_album") {
                            KitImage(name: "medal_album")
                                .frame(width: 72, height: 72)
                                .background(ShopGlow().frame(width: 150, height: 110))
                        }
                        Text(LF("pass.year.sets", done, cfg.totalSets))
                            .font(Theme.font(18, .heavy))
                            .foregroundColor(Theme.textOnDark)
                        KitProgressBar(value: passes.yearProgress, fill: .gold, height: 18)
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
                SymbolArt(legendary ? "crown.fill" : "books.vertical.fill",
                          art: legendary ? "it_icon_crown" : "ic_album", size: 22,
                          color: legendary ? Theme.goldDark : Theme.accentDark)
                Text("\(sets)")
                    .font(Theme.display(15))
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
                KitProgressBar(value: min(1, Double(done) / Double(max(1, sets))), fill: .green, height: 12)
            }
            Spacer(minLength: 4)
            // Fixed action column: "Claim" and the check after it take the same width, the row does not reflow.
            Group {
                if claimed {
                    TrackRewardCell.badgeArt("ui_badge_check", fallback: "checkmark.circle.fill", color: Theme.green)
                        .scaleEffect(1.3)
                } else {
                    Button(L("common.claim")) {
                        if let r = claim() {
                            SoundEngine.shared.play(.coin)
                            Haptics.shared.success()
                            if r.packs.values.reduce(0, +) > 0 { AppRouter.shared.push(.packOpen) }
                        }
                    }
                    .buttonStyle(BulgeButtonStyle(kind: .green, fullWidth: true, fontSize: 14))
                    .disabled(!canClaim)
                    .opacity(canClaim ? 1 : 0.5)
                }
            }
            .frame(width: 96)
        }
        .padding(10)
        .glossyTile(legendary ? .gold : .cream, cornerRadius: 16, highlight: canClaim && !claimed)
    }
}
