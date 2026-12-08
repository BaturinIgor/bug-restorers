//
//  StarReviewView.swift
//  UI
//
//  Round-3 playtest fix "the star is lost silently" (reports/player_panel_round3.md, item 2):
//  - StarSlipToast: gentle toast right after the move that put 3 stars out of reach
//    ("The star is slipping - undo?"); tapping it undoes the move. GameController shows it with the
//    pulsing undo button (GameSession.starSlipCount, RC `star_slip_hint_enabled`).
//  - StarReviewView: "Where did I lose a move?" from the win screen (< 3 stars). Shows the board before the
//    first suboptimal move (GameSession.starLossReview()): the player's move in red, the optimal move as a
//    gold ghost preview; the two views alternate every 1.8 s until the player picks one. "Replay for 3 stars"
//    starts the level again as a free attempt (campaign only).
//

import SwiftUI

/// "The star is slipping - undo?" (tap = undo). Shown for 3.5 s by GameController.
struct StarSlipToast: View {
    let onUndo: () -> Void

    var body: some View {
        Button {
            SoundEngine.shared.play(.click)
            onUndo()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "star.leadinghalf.filled")
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundColor(Theme.coinDark)
                Text(L("game.star_slip"))
                    .font(Theme.font(15, .heavy))
                    .foregroundColor(Theme.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
                Image(systemName: "arrow.uturn.backward.circle.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(Theme.accentDark)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Capsule().fill(Theme.creamGradient))
            .overlay(Capsule().strokeBorder(Theme.gold, lineWidth: 2))
            .shadow(color: .black.opacity(0.3), radius: 6, x: 0, y: 3)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 24)
        .accessibilityHint(Text(L("game.dead_end.undo")))
    }
}

/// "Where did I lose a move?" overlay over the win screen.
struct StarReviewView: View {
    @ObservedObject var controller: GameController
    @ObservedObject private var store = SaveStore.shared
    @State private var showBetter = false
    @State private var userPicked = false

    private var review: StarLossReview? { controller.review }

    var body: some View {
        Popup(title: L("review.title"), onClose: close) {
            VStack(spacing: 12) {
                if let r = review {
                    Text(LF("review.lost_at", r.moveIndex))
                        .font(Theme.font(16, .heavy))
                        .foregroundColor(Theme.ink)
                        .multilineTextAlignment(.center)
                    toggle(r)
                    board(r)
                    caption(r)
                } else {
                    Text(L("review.not_found"))
                        .font(Theme.bodyFont)
                        .foregroundColor(Theme.ink)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if controller.launch.context == .campaign {
                    PrimaryButton(L("review.replay"), systemImage: "arrow.counterclockwise", kind: .green,
                                  fullWidth: true, fontSize: 18) {
                        controller.replayForStars()
                    }
                }
                PrimaryButton(L("common.close"), kind: .secondary, fullWidth: true, fontSize: 16) {
                    close()
                }
            }
        }
        .task {
            // Alternate "your move" / "better" until the player picks one.
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_800_000_000)
                if Task.isCancelled || userPicked || review?.better == nil { continue }
                withAnimation(.easeInOut(duration: 0.25)) { showBetter.toggle() }
            }
        }
    }

    private func close() {
        withAnimation(.easeOut(duration: 0.2)) { controller.showReview = false }
    }

    private func toggle(_ r: StarLossReview) -> some View {
        HStack(spacing: 6) {
            segment(L("review.yours"), on: !showBetter, tint: Theme.red) { showBetter = false }
            if r.better != nil {
                segment(L("review.better"), on: showBetter, tint: Theme.green) { showBetter = true }
            }
        }
    }

    private func segment(_ title: String, on: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        Button {
            userPicked = true
            Haptics.shared.selection()
            withAnimation(.easeInOut(duration: 0.2)) { action() }
        } label: {
            Text(title)
                .font(Theme.font(14, .heavy))
                .foregroundColor(on ? .white : Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Capsule().fill(on ? tint : Theme.creamDark))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func board(_ r: StarLossReview) -> some View {
        let b = r.board
        let cells = showBetter ? r.betterCells : r.playedCells
        let tap = showBetter ? r.better?.pos : r.played.pos
        let tint = showBetter ? Theme.goldLight : Theme.red
        let snap = BoardSnapshot(board: b, pixels: controller.launch.pixels,
                                 colorBlind: store.state.settings.colorBlindMode,
                                 preview: showBetter ? Set(cells.map { b.index($0) }) : [])
        return Canvas { ctx, size in
            BoardRenderer.draw(ctx, size: size, snap: snap, anim: nil, t: 0)
            let cell = min(size.width / CGFloat(max(1, b.width)), size.height / CGFloat(max(1, b.height)))
            if !showBetter {
                // the player's move: red cells
                for p in cells {
                    let rect = BoardRenderer.cellRect(p, cell: cell).insetBy(dx: 2, dy: 2)
                    ctx.fill(Path(roundedRect: rect, cornerRadius: cell * 0.2), with: .color(tint.opacity(0.35)))
                    ctx.stroke(Path(roundedRect: rect, cornerRadius: cell * 0.2), with: .color(tint),
                               lineWidth: max(1.5, cell * 0.06))
                }
            }
            if let tap {
                // the tapped cell: a thick ring
                let rect = BoardRenderer.cellRect(tap, cell: cell).insetBy(dx: -cell * 0.08, dy: -cell * 0.08)
                ctx.stroke(Path(ellipseIn: rect), with: .color(Color.white), lineWidth: max(2, cell * 0.12))
                ctx.stroke(Path(ellipseIn: rect), with: .color(tint), lineWidth: max(1.5, cell * 0.07))
            }
        }
        .aspectRatio(CGFloat(b.width) / CGFloat(max(1, b.height)), contentMode: .fit)
        .frame(maxWidth: 300)
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.goldFrameGradient))
        .accessibilityElement()
        .accessibilityLabel(Text(showBetter ? L("review.better") : L("review.yours")))
    }

    @ViewBuilder private func caption(_ r: StarLossReview) -> some View {
        if showBetter, let m = r.better {
            Text(LF("review.better_move", L(m.species.nameKey), r.betterCells.count))
                .font(Theme.font(14, .bold))
                .foregroundColor(Theme.greenDark)
                .multilineTextAlignment(.center)
            if let left = r.optimalLeft {
                Text(LF("review.optimal_left", left))
                    .font(Theme.font(13, .semibold))
                    .foregroundColor(Theme.inkSoft)
            }
        } else {
            Text(LF("review.your_move", L(r.played.species.nameKey), r.playedCells.count))
                .font(Theme.font(14, .bold))
                .foregroundColor(Theme.red)
                .multilineTextAlignment(.center)
        }
    }
}

// MARK: - Colour chips (round 3, item 5: 10x10 readability)

/// "Left by colour" above a big board (width >= 9): one swatch per grime colour still on the board with its
/// number of cells (a two-tone cell counts for both colours). Deliberately not a "need / have" counter by bug:
/// that would solve the puzzle for the player.
struct ColorChips: View {
    let board: Board
    let colorBlind: Bool

    struct Entry: Identifiable, Equatable {
        let color: Int
        let count: Int
        var id: Int { color }
    }

    static func counts(_ b: Board) -> [Entry] {
        var n = [Int: Int]()
        for i in 0..<b.cells.count {
            guard let g = b.cells[i].grime, b.cells[i].special != .frame else { continue }
            n[g, default: 0] += 1
            if let g2 = b.secondColor(i), g2 != g { n[g2, default: 0] += 1 }
        }
        return n.keys.sorted().map { Entry(color: $0, count: n[$0] ?? 0) }
    }

    var body: some View {
        let entries = ColorChips.counts(board)
        HStack(spacing: 6) {
            ForEach(entries) { e in
                HStack(spacing: 3) {
                    Canvas { ctx, size in
                        let r = CGRect(origin: .zero, size: size)
                        let path = Path(roundedRect: r, cornerRadius: 3)
                        ctx.fill(path, with: .color(Theme.grimeColors[e.color % Theme.grimeColors.count]))
                        var c = ctx
                        c.clip(to: path)
                        BoardRenderer.drawPattern(c, rect: r, index: e.color, opacity: colorBlind ? 0.62 : 0.35,
                                                  ink: Theme.grimeIsLight[e.color % Theme.grimeIsLight.count])
                    }
                    .frame(width: 14, height: 14)
                    Text("\(e.count)")
                        .font(Theme.font(13, .heavy))
                        .foregroundColor(Theme.textOnDark)
                        .monospacedDigit()
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.black.opacity(0.35)))
            }
        }
        .animation(.easeOut(duration: 0.2), value: entries)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(LF("game.colors_left", entries.count)))
    }
}
