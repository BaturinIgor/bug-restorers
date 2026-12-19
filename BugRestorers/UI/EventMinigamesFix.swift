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

// MARK: - Board review round 9 (device feedback: "looks cheap")
//
//    • `BoardTileTier` / `BoardTilePreview`: rarity of every ring tile (bronze coin / heart / star, blue-purple
//      gem / pack, gold chest / mystery / key) and the reward it holds, read from `BoardRules` / `BoardEngine` only.
//    • `BoardTileRim`: rarity rim around the painted board_* tile (gold one with a slow shimmer).
//    • `BoardDiceFace`: dice_front with the pips centred on its front face (the art's face sits low in the image).
//    • `BoardRollButton`: the whole green pill (and not just its icon) is the hit area.
//    • `BoardDustPuff`, `BoardRewardBadge`, `BoardRewardCard`, `BoardTileTip`, `BoardRewardTicker`, `BoardHeader`.

/// Rarity of a ring tile: decides the rim drawn around its art.
enum BoardTileTier: Equatable {
    /// Small rewards: coins, a life, blestki. Bronze rim.
    case common
    /// Gems and card packs. Blue-purple glow.
    case rare
    /// Chest, mystery and keys (3 keys open a rare pack). Gold shimmering rim.
    case epic
    /// Trap: loses coins. Dull red rim.
    case hazard
    /// Movement / roll tiles (shortcut, step back, x2, extra roll). Soft silver rim.
    case move
    /// The start tile. Gold rim, no shimmer.
    case start

    static func of(_ t: BoardTile) -> BoardTileTier {
        switch t {
        case .coin, .heart, .star, .plain: return .common
        case .gem, .pack: return .rare
        case .chest, .mystery, .key: return .epic
        case .trap: return .hazard
        case .arrow, .back, .double, .dice: return .move
        case .start: return .start
        }
    }
}

/// What a ring tile gives, for the tap tooltip and the tile rims. Reads only the existing rules.
enum BoardTilePreview {
    /// Reward granted on landing (nil for tiles without a fixed reward: mystery, key, movement, trap, start).
    static func reward(_ t: BoardTile) -> RewardBundle? {
        let r = BoardRules.tileReward(t)
        return r.isEmpty ? nil : r
    }

    /// Rewards a mystery tile can give (`BoardEngine.move`, `rolls % 4`); the fourth outcome is an extra roll.
    static let mysteryRewards: [RewardBundle] = [.coins(50), .gems(2), .booster(.ladybug, 1)]

    /// Reward of the key chest (opened by the third key).
    static let keyChestReward: RewardBundle = .pack(.rare)
}

/// Rim / glow around a painted ring tile by its rarity. Purely decorative (no hit testing).
struct BoardTileRim: View {
    let tier: BoardTileTier
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spin = false

    var body: some View {
        ZStack {
            switch tier {
            case .common:
                Circle().strokeBorder(LinearGradient(colors: [Color(hex: "#F0B985"), Color(hex: "#A0602E"), Color(hex: "#6E3E1C")],
                                                     startPoint: .top, endPoint: .bottom), lineWidth: size * 0.06)
            case .rare:
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: "#7FB4FF").opacity(0), Color(hex: "#9C6BFF").opacity(0.55)],
                                         center: .center, startRadius: size * 0.36, endRadius: size * 0.56))
                    .frame(width: size * 1.12, height: size * 1.12)
                Circle().strokeBorder(LinearGradient(colors: [Color(hex: "#BFE0FF"), Color(hex: "#5B8CFF"), Color(hex: "#8A4FE0")],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: size * 0.065)
                    .shadow(color: Color(hex: "#8A6BFF").opacity(0.9), radius: size * 0.08)
            case .epic, .start:
                Circle()
                    .fill(RadialGradient(colors: [Theme.goldLight.opacity(0), Theme.goldLight.opacity(tier == .epic ? 0.6 : 0.35)],
                                         center: .center, startRadius: size * 0.38, endRadius: size * 0.58))
                    .frame(width: size * 1.16, height: size * 1.16)
                if UIKitArt.has("board_rim_gold") {
                    // Painted ornate gold ring (prompt 415); the tile art covers its hollow centre.
                    KitImage(name: "board_rim_gold")
                        .frame(width: size, height: size)
                        .shadow(color: Theme.goldLight.opacity(0.9), radius: size * 0.07)
                } else {
                    Circle().strokeBorder(Theme.goldFrameGradient, lineWidth: size * 0.07)
                        .shadow(color: Theme.goldLight.opacity(0.9), radius: size * 0.07)
                }
                if tier == .epic {
                    // A bright highlight running round the rim (CoreAnimation rotation, off with Reduce Motion).
                    Circle()
                        .strokeBorder(AngularGradient(colors: [.white.opacity(0), .white.opacity(0), .white.opacity(0.95),
                                                               .white.opacity(0), .white.opacity(0)],
                                                      center: .center), lineWidth: size * 0.07)
                        .rotationEffect(.degrees(spin ? 360 : 0))
                        .decorLoop(start: {
                            withAnimation(.linear(duration: 2.6).repeatForever(autoreverses: false)) { spin = true }
                        }, stop: { spin = false })
                }
            case .hazard:
                Circle().strokeBorder(LinearGradient(colors: [Color(hex: "#E2735E"), Color(hex: "#7A1E14")],
                                                     startPoint: .top, endPoint: .bottom), lineWidth: size * 0.055)
            case .move:
                Circle().strokeBorder(LinearGradient(colors: [Color.white.opacity(0.85), Color(hex: "#8E9AA8")],
                                                     startPoint: .top, endPoint: .bottom), lineWidth: size * 0.045)
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Dice pips (1...6): symmetric layouts on a unit square, carved red dots with a highlight.
struct DicePips: View {
    let value: Int

    /// Pip centres (fractions of the face) for `value`; every layout is symmetric about the centre.
    static func spots(_ value: Int) -> [CGPoint] {
        let l: CGFloat = 0.2, m: CGFloat = 0.5, r: CGFloat = 0.8
        switch max(1, min(6, value)) {
        case 1: return [CGPoint(x: m, y: m)]
        case 2: return [CGPoint(x: r, y: l), CGPoint(x: l, y: r)]
        case 3: return [CGPoint(x: r, y: l), CGPoint(x: m, y: m), CGPoint(x: l, y: r)]
        case 4: return [CGPoint(x: l, y: l), CGPoint(x: r, y: l), CGPoint(x: l, y: r), CGPoint(x: r, y: r)]
        case 5: return [CGPoint(x: l, y: l), CGPoint(x: r, y: l), CGPoint(x: m, y: m), CGPoint(x: l, y: r), CGPoint(x: r, y: r)]
        default: return [CGPoint(x: l, y: l), CGPoint(x: r, y: l), CGPoint(x: l, y: m), CGPoint(x: r, y: m),
                         CGPoint(x: l, y: r), CGPoint(x: r, y: r)]
        }
    }

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            let d = s * (value == 1 ? 0.3 : 0.22)
            let ox = (geo.size.width - s) / 2, oy = (geo.size.height - s) / 2
            ForEach(Array(Self.spots(value).enumerated()), id: \.offset) { _, p in
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: "#5E0E0A"), Color(hex: "#A4231A"), Color(hex: "#C8392C")],
                                         center: UnitPoint(x: 0.4, y: 0.35), startRadius: 0, endRadius: d * 0.6))
                    .overlay(Circle().stroke(Color.white.opacity(0.55), lineWidth: max(0.8, d * 0.08)).offset(y: d * 0.06).mask(Circle()))
                    .frame(width: d, height: d)
                    .position(x: ox + p.x * s, y: oy + p.y * s)
            }
        }
    }
}

/// The dice showing `value`: dice_front art (228x256, its front face spans x 0.09...0.91, y 0.25...0.94) with the
/// pips centred on that face; a drawn ivory dice when the art is missing.
struct BoardDiceFace: View {
    let value: Int

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                if UIKitArt.has("dice_front") {
                    KitImage(name: "dice_front")
                        .frame(width: s * 228 / 256, height: s)
                    DicePips(value: value)
                        .frame(width: s * 0.54, height: s * 0.54)
                        .offset(y: s * 0.094)
                } else {
                    RoundedRectangle(cornerRadius: s * 0.2, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: "#FFF8EA"), Color(hex: "#E8D7B8")], startPoint: .top, endPoint: .bottom))
                        .overlay(RoundedRectangle(cornerRadius: s * 0.2, style: .continuous).strokeBorder(Theme.ink, lineWidth: 3))
                        .frame(width: s * 0.86, height: s * 0.86)
                    DicePips(value: value)
                        .frame(width: s * 0.62, height: s * 0.62)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .accessibilityLabel(Text("\(value)"))
    }
}

/// Press feedback for the board's own buttons (no TimelineView around them, so a tap is never lost).
struct BoardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .brightness(configuration.isPressed ? -0.06 : 0)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

/// Green "Roll" pill: the painted ui_btn_green face is part of the label and the whole capsule is the hit area
/// (device: only the dice icon reacted). A soft breathing halo (not a TimelineView) when a roll is available.
struct BoardRollButton: View {
    let title: String
    var height: CGFloat = 56
    /// Fixed width (from the board cell, not from the text): the pill never resizes when the label changes (x1 -> x2).
    var width: CGFloat? = nil
    var enabled: Bool
    var glowing: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathe = false

    var body: some View {
        Button {
            SoundEngine.shared.play(.click)
            Haptics.shared.tap()
            action()
        } label: {
            HStack(spacing: height * 0.16) {
                if UIKitArt.has("token_dice_1") {
                    KitImage(name: "token_dice_1")
                        .frame(width: height * 0.66, height: height * 0.66)
                        .shadow(color: .black.opacity(0.3), radius: 1.5, y: 1.5)
                }
                Text(title)
                    .font(Theme.display(height * 0.42))
                    .foregroundColor(.white)
                    .shadow(color: Color(hex: "#2F6B12").opacity(0.8), radius: 0, y: 1.5)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .allowsTightening(true)
            }
            .padding(.horizontal, width == nil ? height * 0.5 : height * 0.3)
            .padding(.bottom, height * 0.07)
            .frame(width: width, height: width == nil ? nil : height)
            .frame(minWidth: width == nil ? height * 3.4 : nil, minHeight: height)
            .background(
                Group {
                    if UIKitArt.has("ui_btn_green") {
                        PillArt(name: "ui_btn_green")
                    } else {
                        Capsule().fill(LinearGradient(colors: [Color(hex: "#8EE05A"), Theme.green], startPoint: .top, endPoint: .bottom))
                            .overlay(Capsule().strokeBorder(Color(hex: "#2F6B12"), lineWidth: 2))
                    }
                }
            )
            .contentShape(Capsule())
        }
        .buttonStyle(BoardPressStyle())
        .background(
            Capsule()
                .fill(Theme.goldLight)
                .blur(radius: height * 0.22)
                .opacity(glowing ? (breathe ? 0.75 : 0.25) : 0)
                .scaleEffect(x: 1.04, y: 1.1)
                .allowsHitTesting(false)
        )
        .opacity(enabled ? 1 : 0.8)
        // the blurred halo breathes only while it is lit, visible and the phone is cool (heat audit, Dec 11)
        .decorLoop(enabled: glowing, start: {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { breathe = true }
        }, stop: { breathe = true })
        .accessibilityLabel(Text(title))
    }
}

/// Small dust cloud where the token lands (plays once per `trigger`).
struct BoardDustPuff: View {
    var trigger: Int
    @State private var k: CGFloat = 1

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                ForEach(0..<5, id: \.self) { i in
                    let a: Double = Double(i) / 5.0 * Double.pi + Double.pi * 0.1
                    let side: CGFloat = i % 2 == 0 ? 1 : -1
                    let dx: CGFloat = CGFloat(cos(a)) * s * 0.42 * k * side
                    let dy: CGFloat = -CGFloat(sin(a)) * s * 0.12 * k
                    Circle()
                        .fill(Color(hex: "#EADCC4"))
                        .frame(width: s * 0.26, height: s * 0.26)
                        .scaleEffect(0.5 + k * 0.7)
                        .offset(x: dx, y: dy)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .offset(y: s * 0.28)
            .opacity(Double(1 - k) * 0.85)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger) { _ in
            k = 0
            withAnimation(.easeOut(duration: 0.38)) { k = 1 }
        }
    }
}

/// Reward as big painted icons with "+amount" (coins and gems grouped by the app language).
struct BoardRewardBadge: View {
    let reward: RewardBundle
    var iconSize: CGFloat = 30
    var color: Color = .white
    var negative = false

    var body: some View {
        HStack(spacing: iconSize * 0.3) {
            ForEach(reward.displayItems) { item in
                HStack(spacing: iconSize * 0.14) {
                    RewardIcon(item: item, size: iconSize)
                    Text(Self.amount(item, reward: reward, negative: negative))
                        .font(Theme.display(iconSize * 0.78))
                        .foregroundColor(color)
                        .shadow(color: .black.opacity(0.7), radius: 1.5, y: 1.5)
                        .lineLimit(1)
                        .fixedSize()
                        .monospacedDigit()
                }
            }
        }
    }

    static func amount(_ item: RewardItem, reward: RewardBundle, negative: Bool) -> String {
        let sign = negative ? "−" : "+"
        switch item.id {
        case "coins": return sign + CoinLabel.grouped(reward.coins)
        case "gems": return sign + CoinLabel.grouped(reward.gems)
        default:
            let digits = item.amount.trimmingCharacters(in: CharacterSet(charactersIn: "+x×"))
            return sign + digits
        }
    }
}

/// What the token got on its tile: painted panel with the tile art, a title and the reward (or the tile effect).
struct BoardRewardCard: View {
    let tileArt: String
    let title: String
    var reward: RewardBundle? = nil
    var negative = false
    var width: CGFloat

    var body: some View {
        VStack(spacing: width * 0.03) {
            HStack(spacing: width * 0.04) {
                BoardTileArt(name: tileArt)
                    .frame(width: width * 0.2, height: width * 0.2)
                Text(title)
                    .font(Theme.heading(max(15, width * 0.075)))
                    .foregroundColor(negative ? Color(hex: "#8E1F14") : Theme.ink)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let reward, !reward.isEmpty {
                BoardRewardBadge(reward: reward, iconSize: max(22, width * 0.11), color: negative ? Color(hex: "#FFB4A6") : .white, negative: negative)
                    .padding(.horizontal, width * 0.05)
                    .padding(.vertical, width * 0.018)
                    .background(Capsule().fill(Color.black.opacity(0.55)))
                    .overlay(Capsule().strokeBorder(Theme.goldFrameGradient, lineWidth: 1.5))
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(.horizontal, width * 0.06)
        .padding(.vertical, width * 0.05)
        .frame(maxWidth: width)
        .background(TodayTileBackground(art: negative ? "ui_reward_tile" : (UIKitArt.has("panel_gold") ? "panel_gold" : "ui_reward_tile"),
                                         fallback: Theme.cream))
        .shadow(color: .black.opacity(0.45), radius: 8, y: 4)
    }
}

/// Tooltip of a tapped ring tile: exactly what the cell holds.
struct BoardTileTip: View {
    let tile: BoardTile
    let keys: Int
    let lapReward: RewardBundle
    let lapTitle: String

    var body: some View {
        VStack(spacing: 4) {
            switch tile {
            case .start:
                caption(lapTitle)
                BoardRewardBadge(reward: lapReward, iconSize: 20)
            case .mystery:
                HStack(spacing: 6) {
                    ForEach(0..<BoardTilePreview.mysteryRewards.count, id: \.self) { i in
                        BoardRewardBadge(reward: BoardTilePreview.mysteryRewards[i], iconSize: 18)
                    }
                }
                caption(L("board.tile.extra"))
            case .key:
                caption(LF("board.tile.key", keys, BoardRules.keysForChest))
                BoardRewardBadge(reward: BoardTilePreview.keyChestReward, iconSize: 20)
            case .trap:
                caption(LF("board.tile.trap", BoardRules.trapCoins))
            case .arrow: caption(L("board.tile.shortcut"))
            case .back: caption(L("board.tile.back"))
            case .double: caption(L("board.tile.double"))
            case .dice: caption(L("board.tile.extra"))
            default:
                if let r = BoardTilePreview.reward(tile) {
                    BoardRewardBadge(reward: r, iconSize: 22)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(LinearGradient(colors: [Color(hex: "#3B2A1E"), Color(hex: "#1E140D")], startPoint: .top, endPoint: .bottom)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 2))
        .shadow(color: .black.opacity(0.5), radius: 5, y: 3)
        .fixedSize()
    }

    private func caption(_ s: String) -> some View {
        Text(s)
            .font(Theme.font(13, .heavy))
            .foregroundColor(Theme.goldLight)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: 200)
    }
}

/// One line of the "last rewards" ticker.
struct BoardTickerEntry: Identifiable, Equatable {
    let id: Int
    let tileArt: String
    let reward: RewardBundle
    var negative = false
}

/// Strip under the board: the last rewards of this visit, newest first (empty sockets until then).
struct BoardRewardTicker: View {
    let entries: [BoardTickerEntry]
    var height: CGFloat = 46
    // 3 slots and no tile picture: a 2-item reward ("+80 coins, +1 magnifier") overflowed the screen at 4.
    static let slots = 3

    var body: some View {
        ZStack {
            if entries.isEmpty {
                emptyHint
            } else {
                slotsRow
            }
        }
        .padding(.horizontal, 8)
        .frame(height: height)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: "#3B2A1E").opacity(0.9), Color(hex: "#1E140D").opacity(0.9)],
                                     startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 2))
        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: entries)
        .accessibilityElement(children: .combine)
    }

    /// Before the first roll of the visit: say what the strip is for instead of three dark empty sockets.
    private var emptyHint: some View {
        HStack(spacing: 8) {
            KitImage(name: UIKitArt.has("token_dice_1") ? "token_dice_1" : "it_sparkle")
                .frame(width: height * 0.6, height: height * 0.6)
                .shadow(color: .black.opacity(0.3), radius: 1.5, y: 1)
            Text(L("board.ticker_empty"))
                .font(Theme.font(15, .bold))
                .foregroundColor(Theme.goldLight)
                .shadow(color: .black.opacity(0.6), radius: 1, y: 1)
                .labelLines(L("board.ticker_empty"), 2, minScale: 0.8)
                .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity)
        .transition(.opacity)
    }

    private var slotsRow: some View {
        HStack(spacing: 6) {
            ForEach(0..<Self.slots, id: \.self) { i in
                ZStack {
                    Capsule()
                        .fill(Color.black.opacity(i < entries.count ? 0.5 : 0.28))
                        .overlay(Capsule().strokeBorder(Theme.gold.opacity(i < entries.count ? 0.9 : 0.35), lineWidth: 1.5))
                    if i < entries.count {
                        let e = entries[i]
                        let tint = e.negative ? Color(hex: "#FFB4A6") : .white
                        // Biggest size that fits the slot; never wider than it.
                        ViewThatFits(in: .horizontal) {
                            BoardRewardBadge(reward: e.reward, iconSize: height * 0.36, color: tint, negative: e.negative)
                            BoardRewardBadge(reward: e.reward, iconSize: height * 0.28, color: tint, negative: e.negative)
                                .scaleEffect(0.85)
                            BoardRewardBadge(reward: e.reward, iconSize: height * 0.24, color: tint, negative: e.negative)
                                .scaleEffect(0.7)
                                .frame(maxWidth: .infinity)
                        }
                        .padding(.horizontal, 6)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                        .id(e.id)
                    }
                }
                .frame(height: height * 0.78)
                .frame(maxWidth: .infinity)
                .clipShape(Capsule())
            }
        }
    }
}

/// Event header with the title on one line (shrinks instead of wrapping) and the time left.
struct BoardHeader: View {
    let event: LiveEventDef
    let onClose: () -> Void

    var body: some View {
        let kind = event.kind ?? .race
        VStack(spacing: 4) {
            HStack(spacing: 10) {
                IconButton("chevron.backward", size: 40, action: onClose)
                Text(event.theme == nil ? kind.title : event.displayTitle)
                    .font(Theme.heading(24))
                    .foregroundColor(Theme.textOnDark)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .shadow(color: .black.opacity(0.75), radius: 2, y: 1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.top, 6)
            if event.end > LiveEvents.shared.now {
                TimerLabel(until: LiveEvents.shared.displayEnd(event), prefix: L("events.ends_in"), font: Theme.font(15, .bold), color: Theme.goldLight)
            } else {
                Text(L("events.finished"))
                    .font(Theme.font(15, .bold))
                    .foregroundColor(Theme.red)
            }
        }
    }
}

/// Frames of board-screen pieces in the screen's coordinate space (reward flights).
struct BoardFrameKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

extension View {
    func boardFrame(_ id: String, space: String) -> some View {
        background(GeometryReader { g in
            Color.clear.preference(key: BoardFrameKey.self, value: [id: g.frame(in: .named(space))])
        })
    }
}
