//
//  LevelScreensFix.swift
//  UI
//
//  Review round 8 helpers for the level screens (game HUD, rescue, level start, win):
//  - `CampaignCursor`: the one "current campaign level" the home / museum Play button and level_start use;
//  - `CellsLeftStrip`: "Cells left 21" + the cleaned-share bar, the same concept on the game screen (under the
//    board) and on the rescue screen (replaces "Cleared 36%");
//  - `CompactCountingText`: animatable counter in the HUD's number format (`CoinLabel.format`, 12.3K);
//  - `WinRewardTile`: big painted reward tile for the win screen reward row.
//

import SwiftUI
import UIKit
import CoreImage

/// The level the home / museum "Play · N" button starts (HomeView.currentLevel, MuseumView.level).
enum CampaignCursor {
    @MainActor static var current: Int {
        min(Economy.shared.maxLevel, max(1, LevelStore.shared.count))
    }
}

/// "Cells left  21  [=====---]": grime cells still on the board and the cleaned share as a painted bar.
/// One concept on both the game screen and the rescue screen (no "Cleared N%" next to "Cells left").
struct CellsLeftStrip: View {
    let left: Int
    let total: Int
    /// Dark museum background (game screen) or the cream popup (rescue screen).
    var onDark = true
    var tint: KitBarFill = .green

    private var cleared: Double {
        guard total > 0 else { return 0 }
        return Double(max(0, min(total, total - left))) / Double(total)
    }

    var body: some View {
        HStack(spacing: 8) {
            icon
            Text(L("game.cells_left"))
                .font(Theme.font(14, .heavy))
                .foregroundColor(onDark ? Theme.textOnDarkSoft : Theme.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .layoutPriority(1)
            Text("\(left)")
                .font(Theme.display(22))
                .foregroundColor(onDark ? Theme.textOnDark : Theme.ink)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                .contentTransition(.numericText())
                .layoutPriority(2)
            KitProgressBar(value: cleared, fill: tint, height: 16)
                .frame(minWidth: 64, maxWidth: .infinity)
                // The bar fills left to right in every language (it mirrors the board, which never flips).
                .environment(\.layoutDirection, .leftToRight)
        }
        .padding(.horizontal, onDark ? 12 : 4)
        .padding(.vertical, onDark ? 6 : 2)
        .background {
            if onDark {
                Capsule().fill(Color.black.opacity(0.35))
                    .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.7), lineWidth: 1.5))
            }
        }
        .animation(.easeOut(duration: 0.3), value: left)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(L("game.cells_left")))
        .accessibilityValue(Text("\(left)"))
    }

    /// Audit Dec 11 (2.3): painted grime mosaic + brush (BoardLookFix) instead of the dark soot square.
    private var icon: some View {
        GrimeBadgeIcon(size: 26)
    }
}

/// Animated counter in the HUD number format: "980", "1,234", "12.3K" (`CoinLabel.format`).
struct CompactCountingText: View, Animatable {
    var value: Double
    var font: Font = Theme.display(18)
    var color: Color = Theme.textOnDark

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(CoinLabel.format(Int(value.rounded())))
            .font(font)
            .foregroundColor(color)
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
    }
}

/// Win screen reward: painted tile (`ui_reward_tile`), a big icon on top and a big "+N" under it.
struct WinRewardTile<Icon: View, Value: View>: View {
    let highlight: Bool
    let icon: () -> Icon
    let value: () -> Value

    init(highlight: Bool = false, @ViewBuilder icon: @escaping () -> Icon, @ViewBuilder value: @escaping () -> Value) {
        self.highlight = highlight
        self.icon = icon
        self.value = value
    }

    var body: some View {
        VStack(spacing: 2) {
            icon()
                .frame(height: 36)
            value()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 6)
        .padding(.top, 7)
        .padding(.bottom, 6)
        .frame(minWidth: 62, maxWidth: 84)
        .background(TodayTileBackground(art: highlight ? "panel_gold" : "ui_reward_tile", fallback: Theme.cream))
    }
}

/// Win screen: centre of the coin reward tile in the "win" coordinate space (the coin flight starts there).
struct WinCoinTileKey: PreferenceKey {
    static let defaultValue: CGPoint? = nil
    static func reduce(value: inout CGPoint?, nextValue: () -> CGPoint?) {
        value = value ?? nextValue()
    }
}

// MARK: - Review 9: game screen backdrop

/// Game screen background: the restorer's workshop (`bg_office`: bookcases, lamps, window; audit Dec 11 2.4), else the
/// current painting's hall (`hall_<id>_restored`) / `bg_home`; downscaled + lightly softened once off the main
/// thread, with a vignette. Flat museum brown until it is ready.
struct GameBackdrop: View {
    let hall: String
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            // Review 11: no flat brown. A painted "bg_game" wins when present; otherwise a warm lamp-lit gradient
            // (amber centre, umber walls) sits under the softened hall render.
            LinearGradient(colors: [Color(hex: "#5A3A22"), Color(hex: "#3E2716"), Color(hex: "#2A1A10")],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(hex: "#B07A3C").opacity(0.55), Color(hex: "#7A4E28").opacity(0.25), Color.clear],
                           center: UnitPoint(x: 0.5, y: 0.42), startRadius: 20, endRadius: 420)
            if UIKitArt.has("bg_game") {
                Color.clear
                    .overlay(KitImage(name: "bg_game").scaledToFill())
                    .clipped()
            } else if let image {
                Color.clear
                    .overlay(Image(uiImage: image).resizable().interpolation(.medium).scaledToFill())
                    .clipped()
                    .transition(.opacity)
            }
            Color.black.opacity(0.12)
            RadialGradient(colors: [Color.clear, Color.black.opacity(0.55)], center: .center,
                           startRadius: 160, endRadius: 600)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: hall) {
            if UIKitArt.has("bg_game") { return }
            if let cached = GameBackdropRenderer.cached(hall) {
                image = cached
                return
            }
            let key = hall
            let made: CGImage? = await Task.detached(priority: .userInitiated) {
                GameBackdropRenderer.render(hall: key)
            }.value
            guard let made else { return }
            let ui = UIImage(cgImage: made)
            GameBackdropRenderer.store(ui, for: key)
            withAnimation(.easeOut(duration: 0.25)) { image = ui }
        }
    }
}

/// Soft (blurred, darkened) copy of a hall painting for the game backdrop. One entry cached (the current hall).
enum GameBackdropRenderer {
    private static let context = CIContext(options: nil)
    private static let lock = NSLock()
    private static var last: (hall: String, image: UIImage)?

    static func cached(_ hall: String) -> UIImage? {
        lock.lock(); defer { lock.unlock() }
        return last?.hall == hall ? last?.image : nil
    }

    static func store(_ image: UIImage, for hall: String) {
        lock.lock(); defer { lock.unlock() }
        last = (hall, image)
    }

    static func render(hall: String) -> CGImage? {
        // The workshop is a portrait scene with a calm centre (the board sits there), so it stays readable with a
        // light softening; a hall picture is busy and landscape, so it keeps the strong blur.
        for name in ["bg_office", "hall_\(hall)_restored", "bg_home"] where UIKitArt.has(name) {
            guard let cg = UIKitArt.image(name)?.cgImage else { continue }
            if let out = soften(cg, workshop: name == "bg_office") { return out }
        }
        return nil
    }

    private static func soften(_ cg: CGImage, workshop: Bool = false) -> CGImage? {
        let src = CIImage(cgImage: cg)
        let s = min(1, (workshop ? 640 : 420) / CGFloat(max(1, cg.width)))
        let small = src.transformed(by: CGAffineTransform(scaleX: s, y: s))
        let rect = small.extent.integral
        let out = small.clampedToExtent()
            .applyingGaussianBlur(sigma: workshop ? 1.2 : 6)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: workshop ? 1.0 : 0.9,
                                                            kCIInputBrightnessKey: workshop ? -0.06 : -0.1])
            .cropped(to: rect)
        return context.createCGImage(out, from: rect)
    }
}

/// Warm light behind the board's gold frame (the "stage" on the backdrop).
struct GameBoardStageGlow: View {
    var body: some View {
        RadialGradient(colors: [Theme.goldLight.opacity(0.22), Theme.goldLight.opacity(0.06), Color.clear],
                       center: .center, startRadius: 30, endRadius: 280)
            .padding(-24)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: - Review 9: level start

/// The squad on level_start: painted tiles with the bug, its name and a "x N" charge badge; tapping a tile shows
/// that bug's ability under the row (first bug by default).
struct LevelStartSquadRow: View {
    let squad: [Species]
    let charges: [Species: Int]
    @State private var picked: Species?

    var body: some View {
        let shown = picked ?? squad.first
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(squad) { s in
                    tile(s, on: s == shown)
                }
            }
            if let shown {
                // The squad's longest rule reserves the height (hidden copies), so the popup does not jump
                // when a bug with a one-line rule is tapped after a two-line one.
                ZStack(alignment: .top) {
                    ForEach(squad) { s in
                        rule(s).hidden().accessibilityHidden(true)
                    }
                    rule(shown)
                        .id(shown)
                        .transition(.opacity)
                }
            }
        }
        .animation(.easeOut(duration: 0.2), value: picked)
    }

    private func rule(_ s: Species) -> some View {
        Text(L(s.ruleKey))
            .font(Theme.font(13, .bold))
            .foregroundColor(Theme.inkSoft)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }

    private func tile(_ s: Species, on: Bool) -> some View {
        Button {
            picked = s
            Haptics.shared.selection()
        } label: {
            // Review round 10: no name on the tile (it shrank to ~7 pt to fit 74 pt). The bug's name opens the
            // rule line under the row ("Муравей: клетка и ряд..."), and the tile is the bug alone, larger.
            SquadBugView(species: s)
                .frame(width: 44, height: 44)
                .padding(7)
                .frame(maxWidth: 70, minHeight: 58)
            .background(TodayTileBackground(art: on ? "panel_gold" : "ui_reward_tile", fallback: Theme.cream))
            .overlay(alignment: .topTrailing) {
                Text("x\(charges[s] ?? 0)")
                    .font(Theme.display(14))
                    .foregroundColor(.white)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Theme.green))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.9), lineWidth: 1.5))
                    .offset(x: 4, y: -6)
                    .environment(\.layoutDirection, .leftToRight)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("\(s.displayName), x\(charges[s] ?? 0)"))
        .accessibilityHint(Text(L(s.ruleKey)))
    }
}

/// Net / Anthill on level_start (review 9): one painted card per unlocked pre-level booster, with the booster art,
/// name, a one-line effect and a tick socket; out of stock -> the coin / gem buy buttons (same economy as
/// `PreLevelBoosterPicker`: max 2, bought here and selected at once).
struct LevelStartBoosterCards: View {
    @Binding var selected: Set<BoosterID>
    let isBoss: Bool
    @ObservedObject private var economy = Economy.shared

    private var available: [BoosterID] { BoosterID.preLevel.filter { economy.isBoosterUnlocked($0) } }

    var body: some View {
        if !available.isEmpty {
            VStack(spacing: 6) {
                Text(L("level.boosters"))
                    .font(Theme.font(14, .heavy))
                    .foregroundColor(Theme.inkSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                ForEach(available) { b in
                    card(b)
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

    private func card(_ b: BoosterID) -> some View {
        let count = economy.boosterCount(b)
        let on = selected.contains(b)
        let recommended = isBoss && b == .anthill
        return VStack(spacing: 8) {
            Button {
                if count > 0 { toggle(b) } else { Haptics.shared.warning() }
            } label: {
                HStack(spacing: 8) {
                    SymbolArt(b.symbolName, art: b.artName, size: 30, color: Theme.ink, weight: .bold)
                        .frame(width: 46, height: 46)
                        .overlay(alignment: .bottomTrailing) {
                            if count > 0 {
                                Text("x\(count)")
                                    .font(Theme.display(13))
                                    .foregroundColor(.white)
                                    .monospacedDigit()
                                    .fixedSize()
                                    .padding(.horizontal, 5)
                                    .background(Capsule().fill(Theme.ink.opacity(0.8)))
                                    .offset(x: 4, y: 2)
                                    .environment(\.layoutDirection, .leftToRight)
                            }
                        }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(b.displayName)
                            .font(Theme.font(16, .heavy))
                            .foregroundColor(Theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text(b.descriptionText)
                            .font(Theme.font(13, .bold))
                            .foregroundColor(Theme.inkSoft)
                            .lineLimit(2)
                            .minimumScaleFactor(0.92)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if count > 0 { tick(on) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(b.displayName))
            .accessibilityHint(Text(L(b.ruleKey)))
            .accessibilityAddTraits(on ? .isSelected : [])
            // Review round 10: out of stock -> the coin / gem prices as one row of equal pills under the text
            // (two big stacked buttons on the right left the text squeezed and the card half empty).
            if count == 0 {
                buyRow(b)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(TodayTileBackground(art: on ? "panel_gold" : "ui_reward_tile", fallback: Theme.cream))
        .overlay {
            if recommended {
                RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.red, lineWidth: 2.5)
            }
        }
        .overlay(alignment: .top) {
            if recommended {
                Text(L("level.recommended"))
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Theme.red))
                    .offset(y: -9)
            }
        }
        .padding(.top, recommended ? 6 : 0)
    }

    /// Painted check (ui_badge_check) when selected, an empty gold socket otherwise.
    @ViewBuilder private func tick(_ on: Bool) -> some View {
        ZStack {
            Circle().fill(Color.black.opacity(0.12))
            Circle().strokeBorder(Theme.goldDark, lineWidth: 2)
            if on { TodayCheckBadge(size: 30) }
        }
        .frame(width: 30, height: 30)
    }

    /// Coin and gem prices side by side, each half the card wide (one price -> centred, at most half width).
    private func buyRow(_ b: BoosterID) -> some View {
        HStack(spacing: 10) {
            if economy.canBuyWithCoins(b) {
                Button {
                    buy(b, gems: false)
                } label: {
                    HStack(spacing: 4) {
                        CoinIcon(size: 16)
                        Text(CoinLabel.grouped(economy.boosterPrice(b))).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(BulgeButtonStyle(kind: .primary, fontSize: 15))
            }
            if FeatureGate.shared.isRevealed(.gems) || !economy.canBuyWithCoins(b) {
                Button {
                    buy(b, gems: true)
                } label: {
                    HStack(spacing: 4) {
                        GemIcon(size: 16)
                        Text(CoinLabel.grouped(economy.boosterPriceGems(b))).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(BulgeButtonStyle(kind: .blue, fontSize: 15))
            }
        }
        .frame(maxWidth: 280)
    }
}

// MARK: - Review 9: rescue preview frame

/// The rescue screen's mini board in the painted gold frame (`it_frame_gold`, 9-slice), gold-gradient fallback.
struct RescueBoardFrame<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        if UIKitArt.has("it_frame_gold") {
            content
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: "#2A1D16")).padding(5))
                .overlay(SlicedArt(name: "it_frame_gold", caps: EdgeInsets(top: 48, leading: 48, bottom: 48, trailing: 48),
                                   scale: 3).allowsHitTesting(false))
                .shadow(color: .black.opacity(0.3), radius: 3, x: 0, y: 2)
        } else {
            content
                .padding(3)
                .background(RoundedRectangle(cornerRadius: 6).fill(Theme.goldFrameGradient))
        }
    }
}

// MARK: - Review 9: win gift tiles

/// Win screen gifts (booster gifts "x2", blestki) as painted reward tiles with a bow badge, like the reward row.
struct WinGiftTile: View {
    let art: String?
    let symbol: String
    let value: String
    let a11y: String

    var body: some View {
        WinRewardTile {
            SymbolArt(symbol, art: art, size: 26, color: Theme.blueDark, weight: .heavy)
        } value: {
            Text(value)
                .font(Theme.display(22))
                .foregroundColor(Theme.ink)
                .monospacedDigit()
                .environment(\.layoutDirection, .leftToRight)
        }
        .overlay(alignment: .topTrailing) {
            if UIKitArt.has("ui_badge_bow") {
                KitImage(name: "ui_badge_bow")
                    .frame(width: 24, height: 24)
                    .offset(x: 6, y: -6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(a11y))
    }
}
