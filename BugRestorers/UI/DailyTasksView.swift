//
//  DailyTasksView.swift
//  UI
//
//  daily_tasks: 3 tasks per day from a pool (DailyTaskPool.swift) + the bonus video task; reward: pass keys, shown as
//  "+N" pass steps on the pass ticket (coins when no pass runs: the keys convert, LiveEvents.onTokens).
//  Also daily_puzzle: one generated 8x8 level per day for everyone, result shared as a grid.
//

import SwiftUI

struct DailyTasksView: View {
    let onClose: () -> Void
    @ObservedObject private var daily = DailySystems.shared
    @ObservedObject private var events = LiveEvents.shared
    /// The bonus video row appears / hides with the ad state.
    @ObservedObject private var ads = AdsService.shared
    /// Bonus chest claim animation: lid opens, sparks, bounce.
    @State private var chestBurst = 0
    @State private var chestPop = false

    var body: some View {
        Popup(title: L("tasks.title"), onClose: onClose) {
            VStack(spacing: 10) {
                // Compact header: the reset timer chip sits right under the ribbon (the space there was empty).
                TodayChip {
                    if UIKitArt.has("ui_badge_clock") {
                        KitImage(name: "ui_badge_clock").frame(width: 22, height: 22)
                    }
                    TimerLabel(until: daily.nextResetDate, prefix: L("tasks.reset"), font: Theme.display(13), color: .white,
                               systemImage: UIKitArt.has("ui_badge_clock") ? nil : "clock.fill")
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                // Only while a Season Pass runs (empty otherwise): the old "…while a season is running" confused.
                keysInfo
                ForEach(daily.tasks) { task in
                    taskRow(task)
                }
                bonusChest
                // Round 14: the video is a bonus fourth task below the chest (it never gates the chest; hidden
                // for VIP / "no ads" and while no video is ready, `DailySystems.bonusTask`).
                if let bonus = daily.bonusTask {
                    taskRow(bonus)
                }
            }
            .padding(.top, -10)
        }
        .onAppear { Analytics.screen("daily_tasks") }
    }

    /// What the keys are for: task keys are event tokens, and tokens fill the season pass
    /// (`LiveEvents.onTokens` -> every `tokens_per_step` keys open the pass's next reward step).
    /// Shown only while a pass is running.
    @ViewBuilder
    private var keysInfo: some View {
        if let pass = events.activePass {
            HStack(spacing: 10) {
                ZStack(alignment: .bottomTrailing) {
                    if UIKitArt.has("ui_chest_gold") {
                        KitImage(name: "ui_chest_gold").frame(width: 44, height: 44)
                    } else {
                        PaintedGlyph(systemName: "shippingbox.fill")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundColor(Theme.goldDark)
                            .frame(width: 44, height: 44)
                    }
                    EventTokenIcon(size: 20)
                        .offset(x: 4, y: 4)
                }
                VStack(alignment: .leading, spacing: 4) {
                    let perStep = max(1, pass.int("tokens_per_step", 3))
                    let steps = max(1, events.goal(for: pass))
                    let reached = events.progressValue(for: pass)
                    let keys = events.progress(for: pass).progress
                    Text(L("tasks.keys_to_pass"))
                        .font(Theme.font(13, .heavy))
                        .foregroundColor(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    KitProgressBar(value: reached >= steps ? 1 : Double(keys % perStep) / Double(perStep), fill: .gold,
                                   height: 18,
                                   label: reached >= steps ? L("pass.done") : "\(keys % perStep)/\(perStep)")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(TodayTileBackground(art: "panel_gold", fallback: Theme.gold.opacity(0.3)))
            .accessibilityElement(children: .combine)
        }
    }

    /// Bonus chest for claiming all three tasks: fills 0/3 -> 3/3 with every claim, then opens with a burst.
    private var bonusChest: some View {
        let total = max(1, daily.tasks.count)
        let done = min(total, daily.claimedTasksCount)
        let opened = daily.tasksBonusClaimed
        let ready = daily.canClaimTasksBonus
        let reward = DailySystems.tasksBonusReward
        return HStack(spacing: 10) {
            ZStack {
                if ready || opened {
                    ShopGlow().frame(width: 76, height: 64).opacity(opened ? 0.5 : 1)
                }
                chestArt(open: opened)
                    .frame(width: 52, height: 52)
                    .scaleEffect(chestPop ? 1.25 : 1)
                    .rotationEffect(.degrees(ready ? -4 : 0))
                    .juicePulse(ready, amount: 0.07, period: 1.1)
                RingFlash(trigger: chestBurst, color: Theme.goldLight)
                    .frame(width: 70, height: 70)
                SparkBurst(trigger: chestBurst, count: 30, color: Theme.goldLight, speed: 170)
                    .frame(width: 10, height: 10)
            }
            .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 5) {
                Text(L("tasks.bonus.title"))
                    .font(Theme.font(14, .heavy))
                    .foregroundColor(Theme.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.86)
                    .fixedSize(horizontal: false, vertical: true)
                KitProgressBar(value: Double(done) / Double(total), fill: .gold, height: 18, label: "\(done)/\(total)")
            }
            Group {
                if opened {
                    TodayCheckBadge(size: 32)
                } else if ready {
                    Button {
                        if daily.claimTasksBonus() != nil {
                            SoundEngine.shared.play(.coin)
                            Haptics.shared.success()
                            chestBurst += 1
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.45)) { chestPop = true }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { chestPop = false }
                            }
                            if reward.packs.values.reduce(0, +) > 0 {
                                AppRouter.shared.replace(.dailyTasks, with: .packOpen)
                            }
                        }
                    } label: {
                        RewardRow(reward: reward, iconSize: 18, textColor: .white)
                    }
                    .buttonStyle(TodayPillStyle(kind: .green, fontSize: 15, height: 34))
                    .fixedSize()
                    .juicePulse(true, amount: 0.05, period: 1.3)
                } else {
                    RewardRow(reward: reward, iconSize: 22, textColor: Theme.goldDark)
                        .fixedSize()
                }
            }
            .frame(minWidth: 56)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(TodayTileBackground(art: "panel_gold", fallback: Theme.gold.opacity(0.3)))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func chestArt(open: Bool) -> some View {
        let name = open ? "ui_chest_gold_open" : "ui_chest_gold"
        if UIKitArt.has(name) {
            KitImage(name: name)
        } else {
            PaintedGlyph(systemName: open ? "shippingbox" : "shippingbox.fill")
                .font(.system(size: 30, weight: .bold))
                .foregroundColor(Theme.goldDark)
        }
    }

    // Title, medal and fallback symbol of every kind live in DailyTaskKind (DailyTaskPool.swift).
    private func title(_ t: DailyTaskProgress) -> String {
        guard let kind = DailyTaskKind(rawValue: t.kind) else { return t.kind }
        return LF(kind.titleKey, t.target)
    }

    private func symbol(_ t: DailyTaskProgress) -> String {
        DailyTaskKind(rawValue: t.kind)?.symbol ?? "star.fill"
    }

    private func taskArt(_ t: DailyTaskProgress) -> [String] {
        DailyTaskKind(rawValue: t.kind)?.art ?? ["medal_stars"]
    }

    private func taskRow(_ t: DailyTaskProgress) -> some View {
        HStack(spacing: 10) {
            TodayArtIcon(art: taskArt(t), symbol: symbol(t), size: 50)
                .grayscale(t.claimed ? 0.6 : 0)
            VStack(alignment: .leading, spacing: 5) {
                // Nunito 15 (the 16 pt serif shrank to ~11 pt in the narrow column).
                Text(title(t))
                    .font(Theme.display(15))
                    .foregroundColor(Theme.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
                KitProgressBar(value: Double(min(t.progress, t.target)) / Double(max(1, t.target)), fill: .green,
                               height: 18, label: "\(min(t.progress, t.target))/\(t.target)")
            }
            if t.claimed {
                TodayCheckBadge(size: 32)
                    .frame(minWidth: 56)
            } else if t.isDone {
                Button {
                    if daily.claimTask(t.id) != nil {
                        SoundEngine.shared.play(.coin)
                        Haptics.shared.success()
                    }
                } label: {
                    DailyTaskRewardLabel(tokens: t.rewardTokens, coins: t.rewardCoins, pass: events.activePass,
                                         iconSize: 18, fontSize: 15, color: .white)
                }
                .buttonStyle(TodayPillStyle(kind: .green, fontSize: 15, height: 34))
                .fixedSize()
                .juicePulse(true, amount: 0.05, period: 1.3)
            } else {
                // The pass ticket with "+N" pass steps (not a dice / brush token of another event).
                DailyTaskRewardLabel(tokens: t.rewardTokens, coins: t.rewardCoins, pass: events.activePass,
                                     iconSize: 22, fontSize: 16)
                    .frame(minWidth: 56)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(TodayTileBackground(art: "ui_reward_tile", fallback: Theme.cream))
        .opacity(t.claimed ? 0.8 : 1)
    }
}

struct DailyPuzzleView: View {
    let onClose: () -> Void
    @ObservedObject private var daily = DailySystems.shared
    @ObservedObject private var gameCenter = GameCenterService.shared
    /// Round 14: before level 62 the puzzle is a junior tier (fewer species, "picked for your level").
    private var tier: DailyPuzzleTier { DailyPuzzleTier.tier(maxLevel: SaveStore.shared.state.maxLevel) }

    var body: some View {
        VStack(spacing: 14) {
            ScreenHeader(title: L("daily.title"), onBack: onClose)
            // Fits one screen on every phone; scrolls only when it cannot (huge Dynamic Type).
            ViewThatFits(in: .vertical) {
                content
                ScrollView { content }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .museumBackground("bg_today")
        .onAppear { Analytics.screen("daily_puzzle") }
    }

    private var content: some View {
        VStack(spacing: 18) {
            Text(DayKey.key(for: Date()))
                .font(Theme.display(18))
                .foregroundColor(Theme.goldLight)
            HStack(spacing: -10) {
                ForEach(tier.params.species, id: \.self) { s in
                    SquadBugView(species: s).frame(width: 64, height: 64)
                }
            }
            VStack(spacing: 10) {
                Text(L(tier.isRanked ? "daily.description" : "daily.description_junior"))
                    .font(Theme.bodyFont)
                    .foregroundColor(Theme.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let r = daily.todayPuzzleResult {
                    HStack(spacing: 4) {
                        ForEach(0..<3, id: \.self) { i in
                            KitStar(kind: i < r.stars ? .gold : .empty, size: 34)
                        }
                    }
                    Text(LF("win.daily_moves", r.moves, r.par))
                        .font(Theme.font(18, .heavy))
                        .foregroundColor(Theme.ink)
                    PrimaryButton(L("daily.share"), systemImage: "square.and.arrow.up", kind: .gold, fullWidth: true) {
                        ShareRenderer.shareDaily(moves: r.moves, par: r.par,
                                                 sequence: r.moveLog.compactMap { Species(rawValue: $0) })
                    }
                    PrimaryButton(L("daily.retry"), systemImage: "arrow.counterclockwise", kind: .primary, fullWidth: true) {
                        AppRouter.shared.requestLevel(.daily)
                    }
                } else {
                    PrimaryButton(L("common.play"), systemImage: "play.fill", kind: .green, fullWidth: true, fontSize: 24) {
                        AppRouter.shared.requestLevel(.daily)
                    }
                }
                Text(LF("daily.streak", daily.dailyPuzzleStreak))
                    .font(Theme.font(14, .bold))
                    .foregroundColor(Theme.inkSoft)
            }
            .creamPanel()
            if gameCenter.isAuthenticated {
                PrimaryButton(L("profile.leaderboards"), systemImage: "list.number", kind: .blue, fullWidth: true) {
                    GameCenterService.shared.showLeaderboards()
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 30)
    }
}
