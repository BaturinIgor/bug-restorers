//
//  PassSaleBlock.swift
//  UI
//
//  Purchase block of the season pass screen (review round 14, item 1; maths in GameCore/PassSaleGuard.swift):
//  - `PassSaleBlockedNote` stands where the "Gold track $4.99" button was when the grand prize is out of
//    reach: a timer to the next pass and the honest forecast "you will get to about N of 20 steps";
//  - `PassGemsToPrizeLabel` under "Next step for gems": the gems it takes to buy every remaining step.
//  Text only, on the pass screen's dark background (the gem is the painted it_gem icon).
//

import SwiftUI

struct PassSaleBlockedNote: View {
    let eventId: String
    let reachable: Int
    let total: Int
    let nextPassStart: Date?

    var body: some View {
        VStack(spacing: 4) {
            if let nextPassStart {
                TimerLabel(until: nextPassStart, prefix: L("pass.guard.next"), font: Theme.font(15, .heavy),
                           color: Theme.textOnDark)
            }
            Text(LF("pass.guard.reach", reachable, total))
                .font(Theme.font(13, .bold))
                .foregroundColor(Theme.textOnDark)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black.opacity(0.28)))
        .accessibilityElement(children: .combine)
        .onAppear {
            Analytics.log(name: "pass_sale_blocked", params: ["event_id": eventId, "reachable": reachable, "total": total])
        }
    }
}

struct PassGemsToPrizeLabel: View {
    let gems: Int

    var body: some View {
        if gems > 0 {
            HStack(spacing: 4) {
                Text(LF("pass.guard.gems_to_prize", gems))
                    .font(Theme.font(12, .bold))
                    .foregroundColor(Theme.textOnDark)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                GemIcon(size: 14)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
