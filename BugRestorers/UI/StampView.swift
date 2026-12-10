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
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 12) {
                        ForEach(1...goal, id: \.self) { k in
                            StampSlot(number: k, stamped: k <= value, big: k == goal || k == 5,
                                      tokenArt: EventArt.tokenName(event, amount: k == goal ? 3 : (k == 5 ? 2 : 1)))
                        }
                    }
                    .passportPage()

                    VStack(spacing: 6) {
                        Text(LF("stamp.wins", wins % max(1, winsPer), winsPer))
                            .font(Theme.font(16, .heavy))
                            .foregroundColor(Theme.textOnDark)
                        KitProgressBar(value: Double(wins % max(1, winsPer)) / Double(max(1, winsPer)), fill: .purple, height: 18)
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

/// Round ink stamps (art 333-341), cycled by slot number.
enum StampArt {
    static let names = ["stamp_column", "stamp_frame", "stamp_brush", "stamp_magnifier",
                        "stamp_beetle", "stamp_star", "stamp_crown", "stamp_key"]
    static let burgundy = Color(hex: "#6E1A28")

    /// Stamp art for slot `number` (1-based), nil when the art is missing.
    static func name(for number: Int) -> String? {
        let n = names[(max(1, number) - 1) % names.count]
        return UIKitArt.has(n) ? n : nil
    }
}

extension View {
    /// Cream passport page with a burgundy border and a thin inner gold rule.
    func passportPage() -> some View {
        padding(18)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: "#F8F0DC"), Color(hex: "#EADBB8")],
                                         startPoint: .top, endPoint: .bottom))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Theme.gold.opacity(0.85), lineWidth: 1.5)
                    .padding(7)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(StampArt.burgundy, lineWidth: 4)
            )
            .shadow(color: .black.opacity(0.35), radius: 6, x: 0, y: 4)
    }
}

struct StampSlot: View {
    let number: Int
    let stamped: Bool
    let big: Bool
    /// Winter stamp card: snowflake tokens (token_snow_*) instead of the seal.
    var tokenArt: String? = nil

    var body: some View {
        let tilt = Angle.degrees(Double((number * 37) % 30) - 15)
        ZStack {
            if stamped, let art = StampArt.name(for: number) {
                KitImage(name: art)
                    .frame(width: big ? 58 : 52, height: big ? 58 : 52)
                    .rotationEffect(tilt)
                    .opacity(0.93)
            } else if stamped, let tokenArt {
                KitImage(name: tokenArt)
                    .frame(width: big ? 44 : 36, height: big ? 44 : 36)
                    .rotationEffect(tilt)
            } else if stamped {
                Image(systemName: "seal.fill")
                    .font(.system(size: big ? 40 : 32, weight: .bold))
                    .foregroundColor(big ? Theme.gold : Theme.purple)
                    .rotationEffect(tilt)
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundColor(.white)
            } else {
                Circle()
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    .foregroundColor(StampArt.burgundy.opacity(0.28))
                    .frame(width: 50, height: 50)
                Text("\(number)")
                    .font(Theme.font(15, .heavy))
                    .foregroundColor(StampArt.burgundy.opacity(0.35))
            }
        }
        .frame(height: 58)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottomTrailing) {
            if big && !stamped {
                Image(systemName: "gift.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Theme.accentDark)
            }
        }
    }
}
