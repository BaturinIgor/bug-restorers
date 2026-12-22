//
//  BoosterUI.swift
//  UI
//
//  v2 boosters (doc 09 2.1, doc 10 change 7):
//  - in-level bar: at most 4 buttons - Undo, Magnifier (long press = X-ray), Ladybug, "+" (Vacuum, Rainbow);
//    each one appears only once unlocked (`Economy.isBoosterUnlocked`); free undos show even before;
//  - Vacuum / Rainbow placement mode (frame follows the finger, colour picked by a tap) with Apply / Cancel;
//  - pre-level picker on level_start: only Net and Anthill, max 2, buy with coins or gems, Anthill
//    "Recommended" on a boss;
//  - boss intro card "Boss! Take a boost", the mercy plaque, the red / orange frame of hard levels;
//  - in-game toasts: anthill / mercy plaque, rescue grant, X-ray "the star is already gone".
//

import SwiftUI

// MARK: - In-level bar

struct BoosterBarV2: View {
    @ObservedObject var controller: GameController
    @ObservedObject var session: GameSession
    @ObservedObject private var economy = Economy.shared

    /// Daily / event / photo levels (id 0) keep the old 3 boosters.
    private var campaign: Bool { controller.launch.context.isCampaign }
    private func unlocked(_ b: BoosterID) -> Bool { !campaign || economy.isBoosterUnlocked(b) }
    private var playing: Bool { session.phase == .playing && controller.anim == nil }

    var body: some View {
        HStack(spacing: 14) {
            if unlocked(.undo) || session.freeUndosLeft > 0 {
                BoosterCircle(booster: .undo, count: economy.boosterCount(.undo),
                              free: session.freeUndosLeft > 0 && session.canUndo, enabled: session.canUndo,
                              pulse: controller.undoPulse) { controller.useUndo() }
            }
            if unlocked(.magnifier) {
                BoosterCircle(booster: .magnifier, count: economy.boosterCount(.magnifier), enabled: playing,
                              longPressBadge: unlocked(.xray) && campaign,
                              onLongPress: unlocked(.xray) && campaign ? { controller.useXRay() } : nil) {
                    controller.useHint()
                }
            }
            if unlocked(.ladybug) {
                BoosterCircle(booster: .ladybug, count: economy.boosterCount(.ladybug), enabled: playing) {
                    controller.useLadybug()
                }
            }
            if campaign && (economy.isBoosterUnlocked(.vacuum) || economy.isBoosterUnlocked(.rainbow)) {
                MoreBoostersButton(count: economy.boosterCount(.vacuum) + economy.boosterCount(.rainbow), enabled: playing) {
                    withAnimation(.easeOut(duration: 0.2)) { controller.showMoreBoosters = true }
                }
            }
        }
        .frame(minHeight: 58)
    }
}

/// Round booster button with its stock / price / "free" label.
struct BoosterCircle: View {
    let booster: BoosterID
    let count: Int
    var free = false
    var enabled = true
    var pulse = false
    var longPressBadge = false
    var onLongPress: (() -> Void)? = nil
    let action: () -> Void

    var body: some View {
        circle
            .contentShape(Circle())
            .onTapGesture {
                guard enabled else { return }
                SoundEngine.shared.play(.click)
                Haptics.shared.tap()
                action()
            }
            .onLongPressGesture(minimumDuration: 0.45) {
                guard enabled, let onLongPress else { return }
                Haptics.shared.heavy()
                onLongPress()
            }
            .juicePulse(pulse && enabled, amount: 0.12, period: 0.9)
            .overlay {
                if pulse && enabled {
                    Circle()
                        .strokeBorder(Theme.goldLight, lineWidth: 3)
                        .frame(width: 66, height: 66)
                        .allowsHitTesting(false)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(booster.displayName))
            // VoiceOver (round 14): what the small label under the button shows (free / stock / price).
            .accessibilityValue(Text(a11yValue))
            .accessibilityHint(Text(L(booster.ruleKey)))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { if enabled { action() } }
    }

    @MainActor private var a11yValue: String {
        if free { return L("game.free") }
        if count > 0 { return LF("a11y.in_stock", count) }
        if Economy.shared.canBuyWithCoins(booster) { return LF("a11y.coins_amount", booster.priceCoins) }
        return LF("gems.price_a11y", Economy.shared.boosterPriceGems(booster))
    }

    private var circle: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(colors: [ButtonKind.secondary.top, ButtonKind.secondary.bottom], startPoint: .top, endPoint: .bottom))
                .background(Circle().fill(ButtonKind.secondary.shadow).offset(y: 3))
                .overlay(Circle().strokeBorder(Theme.gold, lineWidth: 2))
            SymbolArt(booster.symbolName, art: booster.artName, size: 24, color: booster == .ladybug ? Theme.red : Theme.ink, weight: .bold)
        }
        .frame(width: 58, height: 58)
        .overlay(alignment: .topTrailing) {
            if longPressBadge {
                SymbolArt(BoosterID.xray.symbolName, art: BoosterID.xray.artName, size: 13, color: .white, weight: .heavy)
                    .padding(3)
                    .background(Circle().fill(Theme.blueDark))
                    .offset(x: 4, y: -4)
            }
        }
        .overlay(alignment: .bottom) { label.offset(y: 10) }
        .opacity(enabled ? 1 : 0.45)
    }

    @MainActor private var label: some View {
        Group {
            if free {
                Text(L("game.free"))
            } else if count > 0 {
                Text("x\(count)")
            } else if Economy.shared.canBuyWithCoins(booster) {
                HStack(spacing: 2) {
                    CoinIcon(size: 12)
                    Text(CoinLabel.grouped(booster.priceCoins))
                }
            } else {
                HStack(spacing: 2) {
                    GemIcon(size: 12)
                    Text(CoinLabel.grouped(Economy.shared.boosterPriceGems(booster)))
                }
            }
        }
        .font(Theme.font(12, .heavy))
        .lineLimit(1)
        // 12 pt and never smaller: the capsule sizes to its text (it overlaps the 58 pt circle's edge anyway).
        .fixedSize()
        .foregroundColor(.white)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(free ? Theme.green : (count > 0 ? Theme.accentDark : Theme.ink)))
    }
}

struct MoreBoostersButton: View {
    let count: Int
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button {
            SoundEngine.shared.play(.click)
            Haptics.shared.tap()
            action()
        } label: {
            ZStack {
                if UIKitArt.has("ui_round_plus") {
                    KitImage(name: "ui_round_plus")
                } else {
                    Circle()
                        .fill(Theme.goldGradient)
                        .background(Circle().fill(Theme.goldDark).offset(y: 3))
                        .overlay(Circle().strokeBorder(Theme.goldDark, lineWidth: 2))
                    Image(systemName: "plus")
                        .font(.system(size: 24, weight: .heavy))
                        .foregroundColor(Theme.ink)
                }
            }
            .frame(width: 58, height: 58)
            .overlay(alignment: .topTrailing) {
                if count > 0 {
                    Badge(count: count).offset(x: 4, y: -4)
                }
            }
            .opacity(enabled ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(Text(L("booster.more")))
    }
}

/// "+" sheet: Vacuum and Rainbow bug with their rule, stock and price.
struct MoreBoostersSheet: View {
    @ObservedObject var controller: GameController
    @ObservedObject private var economy = Economy.shared

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.dim
                .ignoresSafeArea()
                .onTapGesture { close() }
            VStack(spacing: 10) {
                Text(L("booster.more"))
                    .font(Theme.font(18, .heavy))
                    .foregroundColor(Theme.ink)
                ForEach([BoosterID.vacuum, .rainbow]) { b in
                    row(b)
                }
                Button(L("common.close")) { close() }
                    .buttonStyle(BulgeButtonStyle(kind: .secondary, fullWidth: true, fontSize: 16))
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: Theme.panelCornerRadius, style: .continuous).fill(Theme.creamGradient))
            .overlay(RoundedRectangle(cornerRadius: Theme.panelCornerRadius, style: .continuous).strokeBorder(Theme.gold, lineWidth: 3))
            .padding(.horizontal, 12)
            .padding(.bottom, 20)
        }
    }

    private func close() {
        withAnimation(.easeOut(duration: 0.2)) { controller.showMoreBoosters = false }
    }

    @ViewBuilder private func row(_ b: BoosterID) -> some View {
        let unlocked = economy.isBoosterUnlocked(b)
        let count = economy.boosterCount(b)
        HStack(spacing: 12) {
            SymbolArt(b.symbolName, art: b.artName, size: 26, color: b == .rainbow ? Theme.purple : Theme.blueDark, weight: .bold)
                .frame(width: 48, height: 48)
                .background(Circle().fill(Theme.creamDark))
            VStack(alignment: .leading, spacing: 2) {
                Text(b.displayName)
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.ink)
                Text(unlocked ? L(b.ruleKey) : LF("booster.unlock_at", economy.boosterUnlockLevel(b)))
                    .font(Theme.font(12, .semibold))
                    .foregroundColor(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            if unlocked {
                Button {
                    controller.beginMode(b)
                } label: {
                    if count > 0 {
                        Text("x\(count)")
                    } else {
                        HStack(spacing: 3) {
                            GemIcon(size: 15)
                            Text(CoinLabel.grouped(economy.boosterPriceGems(b))).monospacedDigit()
                        }
                    }
                }
                .buttonStyle(BulgeButtonStyle(kind: count > 0 ? .green : .blue, fontSize: 15))
            } else {
                PaintedGlyph(systemName: "lock.fill").foregroundColor(Theme.inkSoft)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.5)))
        .opacity(unlocked ? 1 : 0.6)
    }
}

// MARK: - Placement mode

struct BoosterModeBar: View {
    @ObservedObject var controller: GameController

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                SymbolArt((controller.boosterMode?.booster ?? .vacuum).symbolName, art: (controller.boosterMode?.booster ?? .vacuum).artName, size: 20, color: Theme.goldLight, weight: .bold)
                Text(instruction)
                    .font(Theme.font(15, .heavy))
                    .foregroundColor(Theme.textOnDark)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                Button(L("common.cancel")) { controller.cancelMode() }
                    .buttonStyle(BulgeButtonStyle(kind: .secondary, fullWidth: true, fontSize: 17))
                Button(LF("booster.apply_cells", controller.modeCells.count)) {
                    SoundEngine.shared.play(.click)
                    controller.applyMode()
                }
                .buttonStyle(BulgeButtonStyle(kind: .green, fullWidth: true, fontSize: 17))
                .disabled(!controller.canApplyMode)
                .opacity(controller.canApplyMode ? 1 : 0.5)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black.opacity(0.55)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.gold.opacity(0.8), lineWidth: 1.5))
    }

    private var instruction: String {
        switch controller.boosterMode {
        case .vacuum: return L("booster.vacuum.place")
        case .rainbow(let c): return c == nil ? L("booster.rainbow.pick") : L("booster.rainbow.picked")
        case nil: return ""
        }
    }
}

/// Cells the pending Vacuum / Rainbow would clear; the vacuum's 3x3 frame.
/// Round 14 (heat): it was a 20 fps timeline for as long as the player aimed (no scenePhase / on-screen pause).
/// Now a still highlight; every 5 s the glow breathes twice and the dashes take two steps (1.6 s, `PeriodicBurst`:
/// ticks only during the burst and only while on screen, active, not `decorPaused`, not eco, Reduce Motion off).
struct BoosterModeHighlight: View {
    let mode: GameController.BoosterMode
    let cells: [Pos]
    let cell: CGFloat
    let board: Board

    private static let sweep = 1.6

    var body: some View {
        PeriodicBurst(period: 5, sweep: Self.sweep) { burst in
            Canvas { ctx, _ in
                // Both end on their start values, so the burst joins the still picture without a jump.
                let glow = 0.3 + (burst.map { 0.12 * sin($0 * 2 * .pi / 0.8) } ?? 0)
                let dash: [CGFloat] = [cell * 0.3, cell * 0.15]
                let phase = CGFloat((burst ?? 0) / Self.sweep) * 2 * (dash[0] + dash[1])
                for p in cells {
                    let r = BoardRenderer.cellRect(p, cell: cell).insetBy(dx: 2, dy: 2)
                    ctx.fill(Path(roundedRect: r, cornerRadius: cell * 0.2), with: .color(Color.white.opacity(glow)))
                    ctx.stroke(Path(roundedRect: r, cornerRadius: cell * 0.2), with: .color(Theme.goldLight),
                               lineWidth: max(1.5, cell * 0.06))
                }
                if case .vacuum(let tl) = mode {
                    let r0 = max(0, min(tl.r, board.height - 3)), c0 = max(0, min(tl.c, board.width - 3))
                    let frame = CGRect(x: CGFloat(c0) * cell, y: CGFloat(r0) * cell,
                                       width: cell * CGFloat(min(3, board.width)), height: cell * CGFloat(min(3, board.height)))
                    ctx.stroke(Path(roundedRect: frame.insetBy(dx: 1, dy: 1), cornerRadius: cell * 0.25),
                               with: .color(Theme.accent),
                               style: StrokeStyle(lineWidth: max(3, cell * 0.1), dash: dash, dashPhase: phase))
                }
            }
        }
    }
}

/// X-ray: the second optimal move (the first one is the normal hint frame).
struct XRaySecondMark: View {
    let cell: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cell * 0.2, style: .continuous)
                .strokeBorder(Theme.blue, style: StrokeStyle(lineWidth: 3, dash: [cell * 0.15, cell * 0.1]))
            Text("2")
                .font(Theme.font(max(12, cell * 0.4), .heavy))
                .foregroundColor(.white)
                .padding(4)
                .background(Circle().fill(Theme.blueDark))
                .offset(x: cell * 0.35, y: -cell * 0.35)
        }
        .frame(width: cell, height: cell)
    }
}

// MARK: - Hard / boss frame and toasts

/// Red frame of a boss, orange of a "hard restoration" (doc 09 3, doc 10 change 13). Soft breathing glow.
struct HardLevelFrame: View {
    let boss: Bool
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        RoundedRectangle(cornerRadius: 28, style: .continuous)
            .strokeBorder(boss ? Theme.red : Theme.hardLabel, lineWidth: boss ? 6 : 4)
            // shadow first, opacity last: the breathing only fades the finished layer instead of
            // re-rendering a full-screen blurred shadow every frame (heat audit, Dec 11)
            .shadow(color: (boss ? Theme.red : Theme.hardLabel).opacity(0.6), radius: 10)
            .opacity(reduceMotion ? 0.8 : (on ? 0.95 : 0.5))
            .ignoresSafeArea()
            .decorLoop(start: {
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { on = true }
            }, stop: { on = false })
    }
}

struct GameToasts: View {
    @ObservedObject var controller: GameController

    var body: some View {
        VStack(spacing: 8) {
            if let text = controller.startPlaque {
                toast(text, icon: "sparkles", fill: Theme.greenDark)
            }
            if let text = controller.rescueToast {
                toast(text, icon: "heart.circle.fill", fill: Theme.accentDark)
            }
            if let x = controller.xray, x.threeStarsLost {
                toast(L("booster.xray.star_gone"), icon: "star.slash.fill", fill: Theme.blueDark)
            }
            Spacer()
        }
        .padding(.top, 70)
        .padding(.horizontal, 24)
        .allowsHitTesting(false)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: controller.startPlaque)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: controller.rescueToast)
    }

    private func toast(_ text: String, icon: String, fill: Color) -> some View {
        HStack(spacing: 8) {
            PaintedGlyph(systemName: icon)
            Text(text)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(Theme.font(14, .heavy))
        .foregroundColor(Theme.cream)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Capsule().fill(fill.opacity(0.95)))
        .overlay(Capsule().strokeBorder(Theme.goldLight.opacity(0.7), lineWidth: 1))
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

// MARK: - Pre-level (level_start)

/// Net / Anthill on level_start: max 2, from stock or bought right here (coins where sold, else gems).
struct PreLevelBoosterPicker: View {
    @Binding var selected: Set<BoosterID>
    let level: Int
    let isBoss: Bool
    @ObservedObject private var economy = Economy.shared

    static let maxSelected = 2

    private var available: [BoosterID] { BoosterID.preLevel.filter { economy.isBoosterUnlocked($0) } }

    var body: some View {
        if !available.isEmpty {
            VStack(spacing: 6) {
                Text(L("level.boosters"))
                    .font(Theme.font(14, .heavy))
                    .foregroundColor(Theme.inkSoft)
                HStack(alignment: .top, spacing: 12) {
                    ForEach(available) { b in
                        tile(b)
                    }
                }
            }
        }
    }

    private func toggle(_ b: BoosterID) {
        if selected.contains(b) {
            selected.remove(b)
        } else if selected.count < PreLevelBoosterPicker.maxSelected {
            selected.insert(b)
        }
        Haptics.shared.selection()
    }

    private func buy(_ b: BoosterID, gems: Bool) {
        let ok = gems ? economy.buyBoosterWithGems(b) : economy.buyBoosterWithCoins(b)
        if ok {
            SoundEngine.shared.play(.coin)
            Haptics.shared.success()
            selected.insert(b)
        } else if gems {
            GemsFeedback.notEnoughGems()
        } else {
            Haptics.shared.warning()
            AppRouter.shared.showToast(L("common.not_enough_coins"))
        }
    }

    @ViewBuilder private func tile(_ b: BoosterID) -> some View {
        let count = economy.boosterCount(b)
        let on = selected.contains(b)
        let recommended = isBoss && b == .anthill
        VStack(spacing: 4) {
            Button {
                if count > 0 { toggle(b) } else { Haptics.shared.warning() }
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(on ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.creamDark))
                        .frame(width: 66, height: 66)
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(recommended ? Theme.red : (on ? Theme.accentDark : Theme.inkSoft.opacity(0.4)),
                                          lineWidth: on || recommended ? 3 : 1.5))
                    SymbolArt(b.symbolName, art: b.artName, size: 26, color: Theme.ink, weight: .bold)
                    if on {
                        PaintedGlyph(systemName: "checkmark.circle.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(Theme.green)
                            .offset(x: 26, y: -26)
                    }
                }
            }
            .buttonStyle(.plain)
            if recommended {
                Text(L("level.recommended"))
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Theme.red))
            }
            // Review 8: captions >= 12 pt ("Сеть" read at 11 pt under the tile).
            Text(b.displayName)
                .font(Theme.font(14, .heavy))
                .foregroundColor(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(L(b.ruleKey))
                .font(Theme.font(12, .semibold))
                .foregroundColor(Theme.inkSoft)
                .multilineTextAlignment(.center)
                .lineLimit(5)
                .minimumScaleFactor(0.75)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 140)
            if count > 0 {
                Text("x\(count)")
                    .font(Theme.font(13, .heavy))
                    .foregroundColor(Theme.ink)
            } else {
                buyButtons(b)
            }
        }
    }

    @ViewBuilder private func buyButtons(_ b: BoosterID) -> some View {
        HStack(spacing: 4) {
            if economy.canBuyWithCoins(b) {
                Button {
                    buy(b, gems: false)
                } label: {
                    HStack(spacing: 2) {
                        CoinIcon(size: 13)
                        Text(CoinLabel.grouped(economy.boosterPrice(b))).monospacedDigit()
                    }
                }
                .buttonStyle(BulgeButtonStyle(kind: .primary, fontSize: 12))
            }
            if FeatureGate.shared.isRevealed(.gems) || !economy.canBuyWithCoins(b) {
                Button {
                    buy(b, gems: true)
                } label: {
                    HStack(spacing: 2) {
                        GemIcon(size: 13)
                        Text(CoinLabel.grouped(economy.boosterPriceGems(b))).monospacedDigit()
                    }
                }
                .buttonStyle(BulgeButtonStyle(kind: .blue, fontSize: 12))
            }
        }
    }
}

/// Boss intro on level_start: "Boss! Take a boost" (doc 09 3).
struct BossIntroCard: View {
    let level: Int
    @ObservedObject private var economy = Economy.shared
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                PaintedGlyph(systemName: "crown.fill")
                    .foregroundColor(Theme.coin)
                Text(L("boss.intro_title"))
                    .font(Theme.display(20))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(Theme.cream)
                PaintedGlyph(systemName: "crown.fill")
                    .foregroundColor(Theme.coin)
            }
            Text(L("boss.intro_text"))
                .font(Theme.font(13, .semibold))
                .foregroundColor(Theme.cream.opacity(0.9))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if economy.bossMercyAvailable(level: level) {
                MercyPlaque()
            }
            if economy.bossFailStreak(level: level) > 0 {
                Text(LF("boss.fail_streak", economy.bossFailStreak(level: level)))
                    .font(Theme.font(12, .bold))
                    .foregroundColor(Theme.cream.opacity(0.75))
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(LinearGradient(colors: [Theme.red, Theme.redDark], startPoint: .top, endPoint: .bottom)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.coin, lineWidth: 2))
        .scaleEffect(shown || reduceMotion ? 1 : 0.85)
        .opacity(shown || reduceMotion ? 1 : 0)
        .onAppear {
            SoundEngine.shared.play(.thud)
            Haptics.shared.heavy()
            withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { shown = true }
        }
    }
}

/// "The restorer helps: +1 charge on this boss" (after 4 fails in a row, once per boss).
struct MercyPlaque: View {
    var body: some View {
        HStack(spacing: 6) {
            PaintedGlyph(systemName: "hand.raised.fill")
            Text(L("boss.mercy"))
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(Theme.font(12, .heavy))
        .foregroundColor(Theme.ink)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(Theme.goldGradient))
    }
}
