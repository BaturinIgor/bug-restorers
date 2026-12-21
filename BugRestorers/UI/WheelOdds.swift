//
//  WheelOdds.swift
//  UI
//
//  "Odds" of the lucky wheel (review round 14): the wheel is free, but the game shows the chances of every
//  other random reward (card packs, pass tracks) and the sectors look equal while their weights differ
//  (RC `lucky_wheel`: 10 gems = 3 of 93). The same look as the pack odds (ShopView PackOddsButton /
//  PackOddsSheet): a "% Odds" link and a sheet in the game's style, no system List.
//  Numbers: `LuckyWheelConfig.oddsRows` from the config the open wheel was drawn from.
//

import SwiftUI

struct WheelOddsButton: View {
    let config: LuckyWheelConfig
    var color: Color = Theme.accentDark
    @State private var shown = false

    var body: some View {
        if !config.oddsRows.isEmpty {
            Button {
                Analytics.log(name: "wheel_odds_view", params: [:])
                shown = true
            } label: {
                HStack(spacing: 5) {
                    Text("%")
                        .font(Theme.display(12))
                        .foregroundColor(Theme.ink)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Theme.goldGradient))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 1))
                    Text(L("pack.odds"))
                        .font(Theme.font(13, .heavy))
                        .foregroundColor(color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.9)
                }
                .frame(minHeight: 30)
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $shown) {
                WheelOddsSheet(config: config)
            }
        }
    }
}

struct WheelOddsSheet: View {
    let config: LuckyWheelConfig
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 18) {
                ZStack {
                    KitRibbon(title: L("pack.odds"))
                    HStack {
                        Spacer()
                        IconButton("xmark", size: 40, kind: .red) { dismiss() }
                    }
                }
                .padding(.top, 12)
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        KitImage(name: "med_wheel")
                            .scaledToFit()
                            .frame(width: 44, height: 44)
                        Text(L("wheel.title"))
                            .font(Theme.heading(22))
                            .foregroundColor(Theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                    }
                    ForEach(Array(config.oddsRows.enumerated()), id: \.offset) { _, row in
                        self.row(row)
                    }
                }
                .kitPanel(.popup)
                VStack(spacing: 6) {
                    Text(L("wheel.odds.note"))
                        .font(Theme.font(14, .bold))
                        .foregroundColor(Theme.inkSoft)
                    if config.guaranteedBigEvery > 0 {
                        Text(LF("wheel.odds.pity", config.guaranteedBigEvery))
                            .font(Theme.font(14, .bold))
                            .foregroundColor(Theme.accentDark)
                    }
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .kitPanel(.small)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .frame(width: geo.size.width)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .museumBackground("bg_shop")
    }

    private func row(_ row: WheelOddsRow) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                if let item = row.reward.displayItems.first {
                    RewardIcon(item: item, size: 24)
                    Text(item.amount)
                        .font(Theme.display(16))
                        .foregroundColor(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .frame(width: 92, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.black.opacity(0.08))
                    Capsule().fill(Theme.goldFrameGradient)
                        .frame(width: max(8, g.size.width * CGFloat(min(row.percent, 100)) / 100))
                }
            }
            .frame(height: 10)
            Text(String(format: "%.1f%%", row.percent))
                .font(Theme.display(16))
                .foregroundColor(row.big ? Theme.accentDark : Theme.ink)
                .monospacedDigit()
                .frame(width: 62, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}
