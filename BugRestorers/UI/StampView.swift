//
//  StampView.swift
//  UI
//
//  event_stamp: a card of 10 stamps; a stamp for any purchase or for every N wins.
//

import SwiftUI

struct StampView: View {
    let event: LiveEventDef
    let onClose: () -> Void
    @ObservedObject private var events = LiveEvents.shared

    var body: some View {
        let goal = max(1, events.goal(for: event))
        let value = events.progressValue(for: event)
        let winsPer = event.int("wins_per_stamp", 10)
        let wins = events.progress(for: event).winsTowardStamp
        VStack(spacing: 12) {
            EventHeader(event: event, onClose: onClose)
            ScrollView {
                VStack(spacing: 16) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 5), spacing: 12) {
                        ForEach(1...goal, id: \.self) { k in
                            StampSlot(number: k, stamped: k <= value, big: k == goal || k == 5,
                                      tokenArt: EventArt.tokenName(event, amount: k == goal ? 3 : (k == 5 ? 2 : 1)))
                        }
                    }
                    .creamPanel()

                    VStack(spacing: 6) {
                        Text(LF("stamp.wins", wins % max(1, winsPer), winsPer))
                            .font(Theme.font(16, .heavy))
                            .foregroundColor(Theme.textOnDark)
                        ProgressBar(value: Double(wins % max(1, winsPer)) / Double(max(1, winsPer)), height: 14, tint: Theme.purple)
                        Text(L("stamp.description"))
                            .font(Theme.font(13, .semibold))
                            .foregroundColor(Theme.textOnDarkSoft)
                            .multilineTextAlignment(.center)
                    }

                    EventTiersList(event: event)

                    PrimaryButton(L("stamp.shop"), systemImage: "cart.fill", kind: .gold, fullWidth: true) {
                        AppRouter.shared.openShop(source: "stamp")
                    }
                }
                .padding(16)
            }
        }
        .eventBackground(event)
    }
}

struct StampSlot: View {
    let number: Int
    let stamped: Bool
    let big: Bool
    /// Winter stamp card: snowflake tokens (token_snow_*) instead of the seal.
    var tokenArt: String? = nil

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
                .foregroundColor(Theme.inkSoft.opacity(0.5))
            if stamped, let tokenArt {
                KitImage(name: tokenArt)
                    .frame(width: big ? 44 : 36, height: big ? 44 : 36)
                    .rotationEffect(.degrees(Double((number * 37) % 30) - 15))
            } else if stamped {
                Image(systemName: "seal.fill")
                    .font(.system(size: big ? 40 : 32, weight: .bold))
                    .foregroundColor(big ? Theme.gold : Theme.purple)
                    .rotationEffect(.degrees(Double((number * 37) % 30) - 15))
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundColor(.white)
            } else {
                Text("\(number)")
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(Theme.inkSoft)
            }
        }
        .frame(height: 50)
        .overlay(alignment: .bottomTrailing) {
            if big {
                Image(systemName: "gift.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Theme.accentDark)
            }
        }
    }
}
