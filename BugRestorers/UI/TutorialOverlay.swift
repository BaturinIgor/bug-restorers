//
//  TutorialOverlay.swift
//  UI
//
//  Tutorial texts (spec 02, section 12) and the hand pointer. Levels 1-3 show a hand on the
//  stored solution's next move (GameSession.hint() follows the generator solution while the
//  board still matches it). New mechanics show a bubble on their first level (first attempt, and every
//  retry until the level is won). Levels 201+: lock 201, resin 251, arrow 301, mold 351, bridge 401,
//  tunnel 451 (spec 02 section 12, items 13-18).
//

import SwiftUI

@MainActor
enum TutorialOverlay {
    /// Mechanics of levels 201+ with their own tutorial text `tut.<key>`.
    static let mechanics201 = ["lock", "resin", "arrow", "mold", "bridge", "tunnel"]

    /// Catalog key of the tutorial text for a launch, or nil.
    static func textKey(for launch: GameLaunch) -> String? {
        guard launch.context.isCampaign else { return nil }
        let lv = launch.level
        if lv.id == 1 { return "tut.level1" }
        if lv.id == 2 { return "tut.level2" }
        guard let m = lv.newMechanic,
              launch.attempt == 1 || Economy.shared.stars(forLevel: lv.id) == 0 else { return nil }
        switch m {
        case "ladybug": return "tut.ladybug"
        case "longhorn", "bee", "caterpillar", "scarab": return "tut.new_\(m)"
        case "guest_caterpillar": return "tut.guest_caterpillar"   // level 4: one-move guest, first "Glutton!"
        case "undo": return "tut.undo"
        case "double": return "tut.double"
        case "sleeper": return "tut.sleeper"
        case "crumb": return "tut.crumb"
        case "frame": return "tut.frame"
        case "varnish": return "tut.varnish"
        case _ where mechanics201.contains(m): return "tut.\(m)"
        default: return nil
        }
    }
}

/// Speech bubble with a small bug, above the board.
struct TutorialBubble: View {
    let text: String

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            SquadBugView(species: .ant)
                .frame(width: 40, height: 40)
            Text(text)
                .font(Theme.font(15, .bold))
                .foregroundColor(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.creamGradient))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.gold, lineWidth: 2))
        .shadow(color: .black.opacity(0.3), radius: 4, x: 0, y: 2)
    }
}

/// Tapping hand pointer (SF Symbol), bobbing toward the target cell.
struct TutorialHand: View {
    @State private var tap = false

    var body: some View {
        hand
            .scaleEffect(tap ? 0.88 : 1)
            .offset(x: tap ? -6 : 0, y: tap ? -8 : 0)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { tap = true }
            }
    }

    /// Painted pointer hand (ui_hand_pointer); the outlined SF hand stays as the fallback.
    @ViewBuilder private var hand: some View {
        if UIKitArt.has("ui_hand_pointer") {
            KitImage(name: "ui_hand_pointer")
                .frame(width: 58, height: 58)
                .shadow(color: .black.opacity(0.5), radius: 3, x: 1, y: 2)
        } else {
            Image(systemName: "hand.point.up.left.fill")
                .font(.system(size: 44, weight: .bold))
                .foregroundColor(Theme.cream)
                .shadow(color: .black.opacity(0.6), radius: 3, x: 1, y: 2)
                .overlay(
                    Image(systemName: "hand.point.up.left")
                        .font(.system(size: 44, weight: .bold))
                        .foregroundColor(Theme.ink.opacity(0.7))
                )
        }
    }
}
