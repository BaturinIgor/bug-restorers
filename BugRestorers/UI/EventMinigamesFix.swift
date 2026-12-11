//
//  EventMinigamesFix.swift
//  UI
//
//  Review round 8 helpers for the board and merge events:
//    • `BoardTileArtName` / `BoardTileArt`: every ring tile is painted board_* art (the start tile turns into
//      board_finish on the last lap); a drawn medallion only when the art is missing.
//    • `MergeEmptyCell`: empty workbench cells are dusty recesses (tile_dust in a dark wooden socket); the
//      unused rows at the bottom show stacked storage crates (dig_crate) instead of flat beige squares. Both stay
//      ordinary empty cells (drop targets), so the rules do not change.
//

import SwiftUI

enum BoardTileArtName {
    /// Art of ring tile `i`: board_<tile>, board_finish on the start tile during the last lap.
    static func name(_ i: Int, laps: Int, goal: Int) -> String {
        let n = BoardRules.path.count
        let k = ((i % n) + n) % n
        let tile = BoardRules.path[k]
        if tile == .start && laps + 1 >= goal && UIKitArt.has("board_finish") { return "board_finish" }
        return tile.art
    }
}

/// One painted ring tile; a drawn stone medallion as the fallback (never a blank grey square).
struct BoardTileArt: View {
    let name: String

    var body: some View {
        if UIKitArt.has(name) {
            KitImage(name: name)
                .shadow(color: .black.opacity(0.35), radius: 1.5, y: 1.5)
        } else {
            Circle()
                .fill(LinearGradient(colors: [Color(hex: "#E9DFCF"), Color(hex: "#B9AA94")], startPoint: .top, endPoint: .bottom))
                .overlay(Circle().strokeBorder(Theme.gold, lineWidth: 2))
                .padding(2)
        }
    }
}

/// An empty merge cell: a dusty recess, or a storage crate in the unused bottom rows.
struct MergeEmptyCell: View {
    let cell: CGFloat
    let crate: Bool
    let selected: Bool

    var body: some View {
        let r = cell * 0.16
        ZStack {
            RoundedRectangle(cornerRadius: r)
                .fill(LinearGradient(colors: [Color(hex: "#2A1C12"), Color(hex: "#4A3322")], startPoint: .top, endPoint: .bottom))
            if UIKitArt.has("tile_dust") {
                KitImage(name: "tile_dust")
                    .opacity(0.42)
                    .clipShape(RoundedRectangle(cornerRadius: r))
            }
            // Inner shadow: darker top edge, light bottom lip -> reads as a carved socket.
            RoundedRectangle(cornerRadius: r)
                .strokeBorder(LinearGradient(colors: [Color.black.opacity(0.55), Color(hex: "#C9A46A").opacity(0.45)],
                                             startPoint: .top, endPoint: .bottom), lineWidth: max(1, cell * 0.05))
            if crate && UIKitArt.has("dig_crate") {
                KitImage(name: "dig_crate")
                    .padding(cell * 0.1)
                    .opacity(0.85)
                    .shadow(color: .black.opacity(0.4), radius: 1.5, y: 1.5)
            }
            if selected {
                RoundedRectangle(cornerRadius: r).strokeBorder(Theme.goldLight, lineWidth: 3)
            }
        }
        .padding(cell * 0.04)
        .frame(width: cell, height: cell)
    }

    /// First row (0-based) whose empty cells show storage crates: two rows below the lowest item, never above
    /// row 7 of the 9-row bench.
    static func crateRow(_ state: MergeProgress) -> Int {
        let w = MergeRules.width
        let lowest = state.cells.indices.last { state.cells[$0] != 0 }.map { $0 / w } ?? 0
        return max(lowest + 2, MergeRules.height - 2)
    }
}
