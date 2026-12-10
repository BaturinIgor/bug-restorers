//
//  PurchaseRewardView.swift
//  UI
//
//  Reward reveal after a successful in-app purchase (BuyButton -> AppRouter overlay `.purchaseReward`).
//  Dimmed backdrop, the wooden popup panel with the "Thank you!" ribbon and turning light rays, then every
//  item of the bundle pops in one by one (spring + sparks + ring) as a big icon whose amount counts up.
//  "Claim" closes it; when the bundle holds card packs the pack opening follows (replaces this overlay).
//  Reduce motion: everything is shown at once, no count-up, no sparks.
//

import SwiftUI

struct PurchaseRewardView: View {
    let reward: RewardBundle
    let onClose: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var shown = 0
    @State private var panelScale: CGFloat = 0.6
    @State private var closing = false

    private var items: [RewardItem] { reward.displayItems }

    /// 1 item: one column; 2 or 4: two; otherwise three (fits a 375-pt phone: ~85 pt per column).
    private var columns: Int {
        let n = items.count
        if n <= 1 { return 1 }
        if n == 2 || n == 4 { return 2 }
        return 3
    }

    private var iconSize: CGFloat {
        switch columns {
        case 1: return 96
        case 2: return 88
        default: return 72
        }
    }

    private var allShown: Bool { shown >= items.count }

    var body: some View {
        ZStack {
            Color.black.opacity(0.75).ignoresSafeArea()
                .onTapGesture { if allShown { claim() } }
            panel
                .frame(maxWidth: 440)
                .padding(.horizontal, 20)
                .scaleEffect(panelScale)
        }
        .onAppear(perform: start)
    }

    private var panel: some View {
        VStack(spacing: 14) {
            Text(L("common.reward_received"))
                .font(Theme.heading(24))
                .foregroundColor(Theme.ink)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 14) {
                ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                    PurchaseRewardTile(item: item, reward: reward, size: iconSize,
                                       revealed: i < shown, reduceMotion: reduceMotion)
                }
            }
            .padding(.vertical, 6)
            PrimaryButton(L("common.claim"), kind: .green, fullWidth: true, fontSize: 22) { claim() }
                .opacity(allShown ? 1 : 0)
                .disabled(!allShown)
        }
        .padding(.top, 34)
        .frame(maxWidth: .infinity)
        .kitPanel(.popup)
        .overlay(alignment: .top) {
            KitRibbon(title: L("shop.thanks"))
                .offset(y: -24)
        }
        // Rays behind the panel: a background never widens the layout past the screen.
        .background(
            BurstRays(color: Theme.goldLight.opacity(0.4), rays: 16)
                .frame(width: 460, height: 460)
                .allowsHitTesting(false)
        )
    }

    private func start() {
        Analytics.screen("purchase_reward")
        if reduceMotion {
            panelScale = 1
            shown = items.count
            return
        }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { panelScale = 1 }
        for i in items.indices {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35 + 0.3 * Double(i)) {
                SoundEngine.shared.play(i == 0 ? .coin : .sparkle)
                Haptics.shared.light()
                withAnimation(.spring(response: 0.42, dampingFraction: 0.55)) { shown = max(shown, i + 1) }
            }
        }
    }

    private func claim() {
        guard !closing else { return }
        closing = true
        if reward.packs.values.reduce(0, +) > 0 {
            // Packs open right after (as before the popup existed), without reopening the queue in between.
            AppRouter.shared.replace(.purchaseReward(reward), with: .packOpen)
        } else {
            onClose()
        }
    }
}

/// One big reward icon with a glow, sparks and a ring when it lands, and its amount counting up.
private struct PurchaseRewardTile: View {
    let item: RewardItem
    let reward: RewardBundle
    let size: CGFloat
    let revealed: Bool
    let reduceMotion: Bool

    @State private var count: Double = 0
    @State private var burst = 0

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                RadialGradient(colors: [Color(hex: "#FFF3B0").opacity(0.95), Color(hex: "#FFC94A").opacity(0.45), .clear],
                               center: .center, startRadius: 2, endRadius: size * 0.62)
                    .frame(width: size * 1.2, height: size * 1.2)
                icon
                    .frame(width: size, height: size)
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 2)
                RingFlash(trigger: burst, color: Theme.goldLight)
                    .frame(width: size, height: size)
                SparkBurst(trigger: burst, count: 18, color: Theme.goldLight, speed: 170)
                    .frame(width: size, height: size)
            }
            .frame(width: size, height: size)
            amount
        }
        .frame(maxWidth: .infinity)
        .scaleEffect(revealed ? 1 : 0.2)
        .opacity(revealed ? 1 : 0)
        .onAppear {
            if revealed { count = Double(parsed?.target ?? 0) }
        }
        .onChange(of: revealed) { now in
            guard now else { return }
            let target = Double(parsed?.target ?? 0)
            if reduceMotion {
                count = target
            } else {
                burst += 1
                withAnimation(.easeOut(duration: 0.8)) { count = target }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(item.amount))
    }

    // MARK: Icon

    @ViewBuilder private var icon: some View {
        if item.id == "coins" {
            if let art = Self.coinArt(reward.coins) {
                KitImage(name: art)
            } else {
                CoinIcon(size: size * 0.85)
            }
        } else if item.id == "gems" {
            if let art = Self.gemArt(reward.gems) {
                KitImage(name: art)
            } else {
                GemIcon(size: size * 0.85)
            }
        } else if item.id == "tokens" {
            EventTokenIcon(size: size * 0.85)
        } else {
            // SymbolArt draws art at 1.35 x size: this fills the icon box.
            SymbolArt(item.systemImage, art: item.art,
                      size: size / 1.35, color: item.color, weight: .heavy)
        }
    }

    /// The coin pack picture (coins_1...6) of the biggest coin pack not above `amount`.
    static func coinArt(_ amount: Int) -> String? {
        let packs: [ProductID] = [.coinsS, .coinsM, .coinsL, .coinsXL]
        let i = packs.lastIndex(where: { $0.contents.coins <= amount }) ?? 0
        return ProductTile.coinArt(packs[i])
    }

    /// The gem pack picture (gems_1...6) of the biggest gem pack not above `amount`.
    static func gemArt(_ amount: Int) -> String? {
        let packs = ProductID.gemPacks
        let i = packs.lastIndex(where: { $0.gemsAmount <= amount }) ?? 0
        let name = "gems_\(i + 1)"
        return UIKitArt.has(name) ? name : nil
    }

    // MARK: Amount

    /// Number to count up to, with the text around it ("x3", "+5", "2h"); coins / gems use the grouped format.
    private var parsed: (prefix: String, target: Int, suffix: String, grouped: Bool)? {
        if item.id == "coins" { return ("", reward.coins, "", true) }
        if item.id == "gems" { return ("", reward.gems, "", true) }
        let s = item.amount
        guard let first = s.firstIndex(where: { $0.isASCII && $0.isNumber }),
              let last = s.lastIndex(where: { $0.isASCII && $0.isNumber }),
              first <= last,
              let n = Int(String(s[first...last])) else { return nil }
        return (String(s[..<first]), n, String(s[s.index(after: last)...]), false)
    }

    @ViewBuilder private var amount: some View {
        let font = Theme.display(size * 0.4)
        Group {
            if let p = parsed {
                PurchaseCountText(value: count, prefix: p.prefix, suffix: p.suffix, grouped: p.grouped, font: font)
            } else {
                Text(item.amount).font(font)
            }
        }
        .foregroundColor(Theme.ink)
        .shadow(color: Color.white.opacity(0.7), radius: 0, x: 0, y: 1)
        .lineLimit(1)
        .minimumScaleFactor(0.45)
        .frame(maxWidth: .infinity)
    }
}

/// A number that rolls while animated, with fixed text around it.
private struct PurchaseCountText: View, Animatable {
    var value: Double
    let prefix: String
    let suffix: String
    let grouped: Bool
    let font: Font

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        let n = Int(value.rounded())
        Text(grouped ? CoinLabel.grouped(n) : prefix + "\(n)" + suffix)
            .font(font)
            .monospacedDigit()
    }
}
