//
//  LevelStartPopup.swift
//  UI
//
//  level_start: level number, goal, squad, difficulty, pre-level boosters (v2: Net / Anthill, max 2,
//  bought here for coins or gems), boss intro card "Boss! Take a boost", Play.
//  A life is only taken on fail / quit.
//

import SwiftUI

/// Resolves the level once per popup (daily / event levels are generated).
@MainActor
final class LevelPreview: ObservableObject {
    let level: LevelDef
    let painting: Painting
    let context: GameContext

    init(_ request: LevelStartRequest) {
        let r = GameLauncher.resolve(request)
        level = r.0
        painting = r.1
        context = r.3
    }
}

struct LevelStartPopup: View {
    let request: LevelStartRequest
    let onClose: () -> Void

    @StateObject private var preview: LevelPreview
    @ObservedObject private var economy = Economy.shared
    @State private var selected: Set<BoosterID> = []

    init(request: LevelStartRequest, onClose: @escaping () -> Void) {
        self.request = request
        self.onClose = onClose
        _preview = StateObject(wrappedValue: LevelPreview(request))
    }

    private var title: String {
        switch request {
        case .campaign(let n): return LF("level.title", n)
        case .daily: return L("daily.title")
        case .masterpiece(_, let f): return LF("masterpiece.fragment_title", f + 1)
        case .photo(_, let f): return LF("photo.fragment_title", f + 1)
        }
    }

    private var isBoss: Bool { preview.context.isCampaign && preview.level.isBoss }

    /// A short screen and an extra plate on top (boss card or the 501+ "new mix").
    private var tight: Bool {
        guard UIScreen.main.bounds.height < 700 else { return false }
        if isBoss { return true }
        if let m = preview.level.newMechanic { return MechanicPair.nameKeys(m) != nil }
        return false
    }

    var body: some View {
        Popup(title: title, onClose: onClose) {
            VStack(spacing: 14) {
                if isBoss {
                    BossIntroCard(level: preview.level.id)
                }
                if let color = preview.level.hardnessColor, let longKey = LevelDifficulty.of(preview.level).longKey {
                    // Same tier as the home Play button (GameCore/LevelDifficulty.swift).
                    let veryHard = LevelDifficulty.of(preview.level) == .veryHard
                    HStack(spacing: 6) {
                        // Painted difficulty medallion (SF fallback when the art is missing).
                        SymbolArt(veryHard ? "flame.fill" : "bolt.fill",
                                  art: veryHard ? "ui_diff_very_hard" : "ui_diff_hard",
                                  size: 17, color: .white)
                        Text(L(longKey))
                    }
                    .font(Theme.font(15, .heavy))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(color))
                }

                // First level of a 201+ mechanic: "New: Lock and key" (mech.<key>.name).
                if let m = preview.level.newMechanic, TutorialOverlay.mechanics201.contains(m) {
                    HStack(spacing: 6) {
                        PaintedGlyph(systemName: "sparkles")
                        Text(LF("level.new_mechanic", L("mech.\(m).name")))
                    }
                    .font(Theme.font(15, .heavy))
                    .foregroundColor(Theme.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Theme.goldGradient))
                } else if let m = preview.level.newMechanic, let names = MechanicPair.nameKeys(m),
                          let lineKey = MechanicPair.tutorialKey(m) {
                    // Round 14 (item 21): the first level of a 501+ block mixes two known mechanics. It gets its
                    // own title ("New mix" + both names) and one line on how the two work together.
                    VStack(spacing: 6) {
                        VStack(spacing: 1) {
                            HStack(spacing: 6) {
                                PaintedGlyph(systemName: "sparkles")
                                Text(L("level.new_pair"))
                            }
                            .font(Theme.font(15, .heavy))
                            Text("\(L(names.0)) + \(L(names.1))")
                                .font(Theme.font(14, .bold))
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundColor(Theme.ink)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.goldGradient))
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)
                        Text(L(lineKey))
                            .font(Theme.font(13, .bold))
                            .foregroundColor(Theme.inkSoft)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                // iPhone SE: a boss card or a "new mix" plate on top makes the popup taller than the screen (the
                // Play button fell off the bottom edge), so the two generic rows give way there.
                if !tight {
                HStack(spacing: 8) {
                    // The thing to clean: painted grime plaque (it_grime; drawn fallback inside GrimeBadgeIcon).
                    GrimeBadgeIcon(size: 26)
                    Text(L("level.goal"))
                        .font(Theme.bodyFont)
                        .foregroundColor(Theme.ink)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                }

                // Review 9: painted bug tiles with name + "x N" charges, the tapped bug's ability under the row
                // (the bare numbers 1-4 under the bugs read as nothing).
                LevelStartSquadRow(squad: preview.level.squad, charges: preview.level.typedCharges)

                if !tight {
                HStack(spacing: 6) {
                    KitStar(kind: .gold, size: 20)
                    Text(LF("level.par", preview.level.par))
                        .font(Theme.font(15, .bold))
                        .foregroundColor(Theme.inkSoft)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .infoTip(LF("tip.par", preview.level.par), id: "par")
                }

                if preview.context.isCampaign && economy.store.state.firstTryStreak > 0 {
                    StreakTierPanel(streak: economy.store.state.firstTryStreak)
                }

                if preview.context.isCampaign {
                    // Review 9: painted booster cards with a tick and a one-line effect (was a bare icon + rule).
                    LevelStartBoosterCards(selected: $selected, isBoss: isBoss)
                }

                // Review 9: painted play art, no SF triangle.
                PrimaryButton(L("common.play"), art: "ic_play", kind: .green, fullWidth: true, fontSize: 24) {
                    AppRouter.shared.startLevel(request, boosters: BoosterID.preLevel.filter { selected.contains($0) })
                }
            }
        }
        .onAppear { Analytics.screen("level_start") }
    }
}

// MARK: - Lives empty

struct LivesEmptyView: View {
    let retry: LevelStartRequest?
    let onClose: () -> Void
    @ObservedObject private var economy = Economy.shared
    @ObservedObject private var ads = AdsService.shared
    @ObservedObject private var storeService = StoreService.shared
    @State private var buying = false

    /// VIP is on in RC, not owned, and its shop tab is already revealed (RC shop_reveal_levels.vip_passes).
    private var showsVIPLink: Bool {
        let rc = RemoteConfigService.shared
        guard rc.bool(.vipEnabled), !economy.isVIP else { return false }
        let reveal = rc.json(.shopRevealLevels, as: ShopReveal.self) ?? ShopReveal()
        return reveal.vipPassesOpen(maxLevel: economy.maxLevel)
    }

    var body: some View {
        Popup(title: L("lives.title"), onClose: onClose) {
            VStack(spacing: 14) {
                ZStack {
                    SymbolArt("heart.fill", art: "it_heart", size: 62, color: Theme.heart)
                    if economy.hasUnlimitedLives {
                        PaintedGlyph(systemName: "infinity")
                            .font(.system(size: 26, weight: .heavy))
                            .foregroundColor(.white)
                    } else {
                        Text("\(economy.lives)")
                            .font(Theme.display(30))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .foregroundColor(.white)
                    }
                }
                if let next = economy.nextLifeDate, economy.lives < economy.maxLives {
                    TimerLabel(until: next, prefix: L("lives.next"), color: Theme.ink)
                } else {
                    Text(L("lives.full"))
                        .font(Theme.font(18, .heavy))
                        .foregroundColor(Theme.ink)
                    Text(LF("lives.full_hint", economy.maxLives))
                        .font(Theme.font(14, .semibold))
                        .foregroundColor(Theme.inkSoft)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if economy.lives > 0 || economy.hasUnlimitedLives {
                    if let retry {
                        PrimaryButton(L("common.play"), systemImage: "play.fill", kind: .green, fullWidth: true) {
                            AppRouter.shared.replace(.livesEmpty(retry), with: .levelStart(retry))
                        }
                    } else {
                        PrimaryButton(L("common.play"), systemImage: "play.fill", kind: .green, fullWidth: true) {
                            onClose()
                            AppRouter.shared.playCampaign(CampaignCursor.current)
                        }
                    }
                }

                if economy.lives < economy.maxLives && !economy.hasUnlimitedLives {
                    PrimaryButton(L("lives.video"), systemImage: "play.rectangle.fill", kind: .blue, fullWidth: true) {
                        ads.showRewarded(.extraLife) { ok in
                            if ok {
                                economy.addLives(1, method: .ad)
                                Haptics.shared.success()
                            }
                        }
                    }
                    .disabled(!ads.canOfferRewarded(.extraLife))
                    .mutedWhen(!ads.canOfferRewarded(.extraLife))
                    .onAppear { ads.rewardedOfferShown(.extraLife) }

                    Button {
                        if economy.refillLivesWithCoins() {
                            SoundEngine.shared.play(.coin)
                        } else {
                            AppRouter.shared.openShop(source: "lives_empty")
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(L("lives.refill"))
                            CoinIcon(size: 20)
                            Text(CoinLabel.grouped(economy.livesRefillCostCoins))
                        }
                    }
                    .buttonStyle(BulgeButtonStyle(kind: .primary, fullWidth: true))

                    // Full refill for gems (RC gems_lives_refill); short -> toast + low_gems offer.
                    if economy.livesRefillCostGems > 0 {
                        GemPriceButton(price: economy.livesRefillCostGems, kind: .blue, fullWidth: true,
                                       title: L("lives.refill")) {
                            economy.refillLivesWithGems()
                        }
                    }
                }

                // Round-12 review: lives sold 0% of IAP because the hour of unlimited lives hid on a full bar.
                // Round 14: on a full bar it is still shown, but dimmed with a note and not sold (it gives next
                // to nothing there; RC `lives_full_sale_guard`).
                if !economy.hasUnlimitedLives {
                    let blocked = economy.unlimitedLivesSaleBlocked
                    Button {
                        guard !buying, !blocked else { return }
                        buying = true
                        Task { @MainActor in
                            _ = await storeService.purchase(.livesUnlimited1h, placement: "lives_empty")
                            buying = false
                        }
                    } label: {
                        HStack(spacing: 6) {
                            SymbolArt("infinity.circle.fill", art: "it_heart_infinite", size: 18, color: Theme.ink)
                            Text(L("lives.unlimited")).lineLimit(1).minimumScaleFactor(0.75)
                            Spacer(minLength: 4)
                            Text(storeService.displayPrice(.livesUnlimited1h))
                        }
                    }
                    .buttonStyle(BulgeButtonStyle(kind: .gold, fullWidth: true, fontSize: 17))
                    .disabled(buying || blocked)
                    .grayscale(blocked ? 1 : 0)
                    .opacity(blocked ? 0.6 : 1)
                    if blocked {
                        Text(L("lives.unlimited.full_note"))
                            .font(Theme.font(13, .bold))
                            .foregroundColor(Theme.inkSoft)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                // VIP link (more lives, faster regen) for players who can already see the VIP tab.
                if showsVIPLink {
                    Button {
                        onClose()
                        AppRouter.shared.openShop(source: "lives_vip")
                    } label: {
                        HStack(spacing: 6) {
                            SymbolArt("crown.fill", art: "it_icon_crown", size: 18, color: Theme.goldDark)
                            Text(LF("vip.benefit.lives", RemoteConfigService.shared.int(.vipExtraLives),
                                    RemoteConfigService.shared.int(.vipRegenMin)))
                                .font(Theme.font(13, .heavy))
                                .foregroundColor(Theme.accentDark)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            PaintedGlyph(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .heavy))
                                .foregroundColor(Theme.accentDark)
                        }
                        .padding(.horizontal, 6)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .onAppear { Analytics.screen("lives_empty") }
    }
}

// MARK: - Win-streak tiers

/// "Streak N" with the 3 gifts (Net / Anthill / Ladybug): gifts of this launch lit, the others show the
/// streak they come at, plus how many wins are left to the nearest one. Shown on the level-start popup while the streak is > 0.
struct StreakTierPanel: View {
    let streak: Int

    /// What this launch gets (lit) and at which streak each gift comes next (label).
    /// Net: always on from 3 wins. Anthill / Ladybug: gift moments (6, 18, 30... / 10, 20, 30...).
    private var gifts: [(id: BoosterID, on: Bool, at: Int)] {
        let net = Economy.streakTierThresholds[0]
        return [
            (.net, streak >= net, net),
            (.anthill, Economy.streakGiftsAnthill(for: streak), Economy.nextAnthillStreak(from: streak)),
            (.ladybug, Economy.streakGiftsLadybug(for: streak), Economy.nextLadybugStreak(from: streak))
        ]
    }

    /// Tap on a gift: when it comes (real thresholds from Economy, never hard-coded in the text).
    static func giftTip(_ id: BoosterID) -> String {
        let t = Economy.streakTierThresholds
        switch id {
        case .anthill: return LF("tip.streak.every", t[1], Economy.streakAnthillEvery)
        case .ladybug: return LF("tip.streak.every", t[2], Economy.streakLadybugEvery)
        default: return LF("tip.streak.net", t[0])
        }
    }

    var body: some View {
        let list = gifts
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                PaintedGlyph(systemName: "flame.fill").foregroundColor(Theme.accent)
                Text(LF("win.streak", streak))
            }
            .font(Theme.font(15, .heavy))
            .foregroundColor(Theme.accentDark)
            .infoTip(L("tip.streak"), title: L("tip.streak.title"), id: "streak")
            HStack(spacing: 10) {
                ForEach(list, id: \.id) { g in
                    VStack(spacing: 2) {
                        ZStack {
                            Circle().fill(g.on ? Theme.accent : Color.black.opacity(0.15))
                            SymbolArt(g.id.symbolName, art: g.id.artName, size: 18, color: g.on ? .white : Theme.inkSoft, weight: .bold)
                        }
                        .frame(width: 40, height: 40)
                        .overlay(Circle().strokeBorder(Theme.gold, lineWidth: g.on ? 2 : 1))
                        .juicePulse(g.on, amount: 0.05, period: 1.2)
                        // Build 93 feedback: bare "3 / 54 / 50" read as nonsense. Now: «Сейчас» or «через N».
                        Text(g.on ? L("level.streak_now") : LF("level.streak_in", max(1, g.at - streak)))
                            .font(Theme.font(12, .heavy))
                            .foregroundColor(g.on ? Theme.accentDark : Theme.inkSoft)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .infoTip(Self.giftTip(g.id), title: L("booster.\(g.id.rawValue).name"), id: "streak_\(g.id.rawValue)")
                }
            }
            Text(L("level.streak_hint"))
                .font(Theme.font(12, .bold))
                .foregroundColor(Theme.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 8)
        }
        .padding(.vertical, 6)
    }
}
