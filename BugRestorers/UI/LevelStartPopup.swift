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

    var body: some View {
        Popup(title: title, onClose: onClose) {
            VStack(spacing: 14) {
                if isBoss {
                    BossIntroCard(level: preview.level.id)
                }
                if let color = preview.level.hardnessColor {
                    HStack(spacing: 6) {
                        Image(systemName: preview.level.difficulty == 2 ? "flame.fill" : "bolt.fill")
                        Text(preview.level.difficulty == 2 ? L("level.very_hard_long") : L("level.hard_long"))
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
                        Image(systemName: "sparkles")
                        Text(LF("level.new_mechanic", L("mech.\(m).name")))
                    }
                    .font(Theme.font(15, .heavy))
                    .foregroundColor(Theme.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Theme.goldGradient))
                }

                Text(L("level.goal"))
                    .font(Theme.bodyFont)
                    .foregroundColor(Theme.ink)
                    .multilineTextAlignment(.center)

                HStack(spacing: 10) {
                    ForEach(preview.level.squad) { s in
                        VStack(spacing: 2) {
                            SquadBugView(species: s)
                                .frame(width: 46, height: 46)
                            Text("\(preview.level.typedCharges[s] ?? 0)")
                                .font(Theme.font(14, .heavy))
                                .foregroundColor(Theme.ink)
                        }
                    }
                }

                HStack(spacing: 6) {
                    Image(systemName: "star.fill").foregroundColor(Theme.coin)
                    Text(LF("level.par", preview.level.par))
                        .font(Theme.font(15, .bold))
                        .foregroundColor(Theme.inkSoft)
                }

                if economy.streakNetActive && preview.context.isCampaign {
                    HStack(spacing: 6) {
                        Image(systemName: "flame.fill").foregroundColor(Theme.accent)
                        Text(L("level.streak_net"))
                    }
                    .font(Theme.font(14, .bold))
                    .foregroundColor(Theme.accentDark)
                }

                if preview.context.isCampaign {
                    PreLevelBoosterPicker(selected: $selected, level: preview.level.id, isBoss: isBoss)
                }

                PrimaryButton(L("common.play"), systemImage: "play.fill", kind: .green, fullWidth: true, fontSize: 24) {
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

    var body: some View {
        Popup(title: L("lives.title"), onClose: onClose) {
            VStack(spacing: 14) {
                ZStack {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 70, weight: .bold))
                        .foregroundColor(Theme.heart)
                    if economy.hasUnlimitedLives {
                        Image(systemName: "infinity")
                            .font(.system(size: 26, weight: .heavy))
                            .foregroundColor(.white)
                    } else {
                        Text("\(economy.lives)")
                            .font(Theme.font(30, .heavy))
                            .foregroundColor(.white)
                    }
                }
                if let next = economy.nextLifeDate, economy.lives < economy.maxLives {
                    TimerLabel(until: next, prefix: L("lives.next"), color: Theme.ink)
                } else {
                    Text(L("lives.full"))
                        .font(Theme.bodyFont)
                        .foregroundColor(Theme.ink)
                }

                if economy.lives > 0 || economy.hasUnlimitedLives {
                    if let retry {
                        PrimaryButton(L("common.play"), systemImage: "play.fill", kind: .green, fullWidth: true) {
                            AppRouter.shared.replace(.livesEmpty(retry), with: .levelStart(retry))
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
                            Text("\(economy.livesRefillCostCoins)")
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

                Button {
                    guard !buying else { return }
                    buying = true
                    Task { @MainActor in
                        _ = await storeService.purchase(.livesUnlimited1h, placement: "lives_empty")
                        buying = false
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "infinity.circle.fill")
                        Text(L("lives.unlimited"))
                        Spacer(minLength: 4)
                        Text(storeService.displayPrice(.livesUnlimited1h))
                    }
                }
                .buttonStyle(BulgeButtonStyle(kind: .gold, fullWidth: true, fontSize: 17))
                .disabled(buying)
            }
        }
        .onAppear { Analytics.screen("lives_empty") }
    }
}
