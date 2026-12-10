//
//  DailyTasksView.swift
//  UI
//
//  daily_tasks: 3 tasks per day (win levels, use boosters, watch a video); reward: event keys.
//  Also daily_puzzle: one generated 8x8 level per day for everyone, result shared as a grid.
//

import SwiftUI

struct DailyTasksView: View {
    let onClose: () -> Void
    @ObservedObject private var daily = DailySystems.shared
    @ObservedObject private var events = LiveEvents.shared

    var body: some View {
        Popup(title: L("tasks.title"), onClose: onClose) {
            VStack(spacing: 12) {
                keysInfo
                ForEach(daily.tasks) { task in
                    taskRow(task)
                }
                TimerLabel(until: daily.nextResetDate, prefix: L("tasks.reset"), font: Theme.font(13, .bold), color: Theme.inkSoft)
            }
        }
        .onAppear { Analytics.screen("daily_tasks") }
    }

    /// What the keys are for: task keys are event tokens, and tokens fill the season pass
    /// (`LiveEvents.onTokens` -> every `tokens_per_step` keys open the pass's next reward step).
    @ViewBuilder
    private var keysInfo: some View {
        let pass = events.activePass
        HStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                if UIKitArt.has("ui_chest_gold") {
                    KitImage(name: "ui_chest_gold").frame(width: 44, height: 44)
                } else {
                    Image(systemName: "shippingbox.fill")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(Theme.goldDark)
                        .frame(width: 44, height: 44)
                }
                EventTokenIcon(size: 20)
                    .offset(x: 4, y: 4)
            }
            VStack(alignment: .leading, spacing: 4) {
                if let pass {
                    let perStep = max(1, pass.int("tokens_per_step", 3))
                    let steps = max(1, events.goal(for: pass))
                    let reached = events.progressValue(for: pass)
                    let keys = events.progress(for: pass).progress
                    Text(LF("tasks.keys_hint", perStep))
                        .font(Theme.font(13, .heavy))
                        .foregroundColor(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    ProgressBar(value: reached >= steps ? 1 : Double(keys % perStep) / Double(perStep), height: 12,
                                tint: Theme.gold,
                                label: reached >= steps ? L("pass.done") : "\(keys % perStep)/\(perStep)")
                } else {
                    Text(L("tasks.keys_hint_off"))
                        .font(Theme.font(13, .heavy))
                        .foregroundColor(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.gold.opacity(0.18)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.goldDark.opacity(0.35), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private func title(_ t: DailyTaskProgress) -> String {
        switch DailyTaskKind(rawValue: t.kind) {
        case .winLevels: return LF("tasks.win", t.target)
        case .useBoosters: return LF("tasks.boosters", t.target)
        case .watchAd: return LF("tasks.video", t.target)
        case .none: return t.kind
        }
    }

    private func symbol(_ t: DailyTaskProgress) -> String {
        switch DailyTaskKind(rawValue: t.kind) {
        case .winLevels: return "checkmark.seal.fill"
        case .useBoosters: return "wand.and.stars"
        case .watchAd: return "play.rectangle.fill"
        case .none: return "star.fill"
        }
    }

    private func taskArt(_ t: DailyTaskProgress) -> String? {
        switch DailyTaskKind(rawValue: t.kind) {
        case .winLevels: return "medal_checkered"
        case .useBoosters: return "medal_magnifier"
        case .watchAd: return "medal_play"
        case .none: return "medal_stars"
        }
    }

    private func taskRow(_ t: DailyTaskProgress) -> some View {
        HStack(spacing: 10) {
            SymbolArt(symbol(t), art: taskArt(t), size: 26, color: Theme.accentDark)
                .frame(width: 40)
            VStack(alignment: .leading, spacing: 4) {
                Text(title(t))
                    .font(Theme.font(15, .heavy))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                ProgressBar(value: Double(min(t.progress, t.target)) / Double(max(1, t.target)), height: 14,
                            tint: Theme.green, label: "\(min(t.progress, t.target))/\(t.target)")
            }
            if t.claimed {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(Theme.green)
            } else if t.isDone {
                Button {
                    if daily.claimTask(t.id) != nil {
                        SoundEngine.shared.play(.coin)
                        Haptics.shared.success()
                    }
                } label: {
                    HStack(spacing: 3) {
                        EventTokenIcon(size: 16)
                        Text("\(t.rewardTokens)")
                    }
                }
                .buttonStyle(BulgeButtonStyle(kind: .green, fontSize: 15))
            } else {
                HStack(spacing: 3) {
                    EventTokenIcon(size: 16)
                    Text("\(t.rewardTokens)")
                }
                .font(Theme.font(15, .heavy))
                .foregroundColor(Theme.goldDark)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.cream))
    }
}

struct DailyPuzzleView: View {
    let onClose: () -> Void
    @ObservedObject private var daily = DailySystems.shared
    @ObservedObject private var gameCenter = GameCenterService.shared

    var body: some View {
        VStack(spacing: 14) {
            ScreenHeader(title: L("daily.title"), onBack: onClose)
            ScrollView {
                VStack(spacing: 18) {
                    Text(DayKey.key(for: Date()))
                        .font(Theme.font(18, .heavy))
                        .foregroundColor(Theme.goldLight)
                    HStack(spacing: -10) {
                        ForEach([Species.ant, .longhorn, .bee, .caterpillar], id: \.self) { s in
                            SquadBugView(species: s).frame(width: 64, height: 64)
                        }
                    }
                    VStack(spacing: 10) {
                        Text(L("daily.description"))
                            .font(Theme.bodyFont)
                            .foregroundColor(Theme.ink)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        if let r = daily.todayPuzzleResult {
                            HStack(spacing: 4) {
                                ForEach(0..<3, id: \.self) { i in
                                    Image(systemName: "star.fill")
                                        .font(.system(size: 26, weight: .heavy))
                                        .foregroundColor(i < r.stars ? Theme.coin : Theme.inkSoft.opacity(0.4))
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
        .museumBackground()
        .onAppear { Analytics.screen("daily_puzzle") }
    }
}
