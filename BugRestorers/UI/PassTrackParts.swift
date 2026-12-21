//
//  PassTrackParts.swift
//  UI
//
//  Round 10 redesign of the Season pass and the Monthly pass (reviews: "40% empty, grey tiles, two columns
//  visible, 9 pt labels"):
//  - `PassPrizeBanner`: the grand prize art on a glow + everything the paid track adds ("Премиум даёт ещё");
//  - `PassTrackList`: a vertical list of steps that fills the screen (scrolls for long tracks): free cell on
//    the left, the step node on a vertical rail, paid cells on the right; column labels >= 14 pt on top;
//    the current step is highlighted and the list opens on it;
//  - `PassRewardTile`: a big tile in its track's colour; locked tiles stay in colour (lock badge only),
//    claimable tiles glow with a "Claim" pill, claimed ones are dimmed with a tick.
//  Round 14: only the first claimable tile pulses (`hero`, short series with a rest); the pill and the badges
//  sit inside the tile; a claimed tile hops and its tick springs in; other tiles explain their reward on a
//  tap or a hold; `PassClaimAllButton` claims everything ready at once.
//

import SwiftUI

// MARK: - Reward tile

struct PassRewardTile: View {
    let reward: RewardBundle?
    let tint: ShopTint
    let state: TrackCellState
    var height: CGFloat = 80
    /// The first claimable tile of the page: the only one that pulses (round 14: one pulse per screen).
    var hero = false
    /// Keeps the tile's global frame: the claim burst pops out of it.
    var frame: ClaimFrameBox? = nil
    let action: () -> Void

    var body: some View {
        // Round 11: no `.disabled` here — a disabled plain button is drawn at half opacity, which made every
        // future reward look switched off. Only claimed (tick) and locked premium (lock) tiles are dimmed.
        // Round 14: a claimable tile is a button with a press state; every other tile explains its reward on
        // a tap or a hold. The tick springs in and the tile hops when the reward is claimed.
        Group {
            if state == .claimable {
                Button(action: action) { face }
                    .buttonStyle(TodayPressStyle())
                    .claimPulse(hero, amount: 0.04)
                    .accessibilityAddTraits(.isButton)
            } else {
                face.rewardTip(bundle: reward ?? .empty)
            }
        }
        .overlay(alignment: .topTrailing) { badge.padding(3).allowsHitTesting(false) }
        .claimHop(state == .claimed ? 1 : 0)
        .animation(.spring(response: 0.3, dampingFraction: 0.55), value: state)
        .modifier(OptionalClaimFrame(box: frame))
    }

    private var face: some View {
        let items = reward?.displayItems ?? []
        let compact = state == .claimable
        // Claimable: the "Claim" pill sits inside the tile under smaller icons (it used to hang over the
        // bottom border): 4 + 49 (icon 30 + amount) + 2 + 22 (pill) + 3 = 80 pt.
        return VStack(spacing: 2) {
            ViewThatFits(in: .horizontal) {
                itemsRow(Array(items.prefix(3)), extra: max(0, items.count - 3), iconSize: 30, compact: compact)
                itemsRow(Array(items.prefix(2)), extra: max(0, items.count - 2), iconSize: 28, compact: compact)
                itemsRow(Array(items.prefix(1)), extra: max(0, items.count - 1), iconSize: 30, compact: compact)
            }
            if compact {
                TodayPillLabel(kind: .green, fontSize: 13, height: 22) {
                    Text(L("common.claim"))
                }
                .fixedSize()
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 4)
        .padding(.bottom, compact ? 3 : 4)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .glossyTile(tint, cornerRadius: 14, highlight: state == .claimable)
        .overlay {
            if state == .claimed {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black.opacity(0.32))
            } else if state == .locked {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black.opacity(0.08))
            }
        }
        .saturation(state == .locked ? 0.85 : 1)
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func itemsRow(_ items: [RewardItem], extra: Int, iconSize: CGFloat, compact: Bool) -> some View {
        let single = items.count == 1
        return HStack(spacing: 6) {
            ForEach(items) { item in
                VStack(spacing: 2) {
                    RewardIcon(item: item, size: compact ? (single ? 28 : 24) : (single ? iconSize + 8 : iconSize))
                        .frame(height: compact ? 30 : 40)
                    Text(item.amount)
                        .font(Theme.display(single && !compact ? 17 : 14))
                        .foregroundColor(tint.text)
                        .shadow(color: tint.text == .white ? .black.opacity(0.45) : .clear, radius: 0, y: 1)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            if extra > 0 {
                Text("+\(extra)")
                    .font(Theme.display(13))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 6)
                    .frame(height: 22)
                    .background(Capsule().fill(Theme.accentDark))
            }
        }
    }

    /// Lock / tick / sparkle in the tile's top right corner, inside the tile (review round 14).
    @ViewBuilder private var badge: some View {
        switch state {
        case .locked: TrackRewardCell.badgeArt("ui_badge_lock", fallback: "lock.fill", color: Theme.inkSoft)
        case .claimed:
            TrackRewardCell.badgeArt("ui_badge_check", fallback: "checkmark.circle.fill", color: Theme.green)
                .transition(.scale(scale: 0.2).combined(with: .opacity))
        case .claimable: TrackRewardCell.badgeArt("ui_badge_sparkle", fallback: "gift.fill", color: Theme.accentDark)
        case .pending: EmptyView()
        }
    }
}

/// `claimFrame` only when a box is given.
private struct OptionalClaimFrame: ViewModifier {
    let box: ClaimFrameBox?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let box {
            content.claimFrame(box)
        } else {
            content
        }
    }
}

/// "Claim all (N)" floating over the bottom of a pass track (shown when two or more rewards are ready).
struct PassClaimAllButton: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(LF("claim.all", count))
        }
        .buttonStyle(TodayPillStyle(kind: .green, fontSize: 16, height: 40))
        .fixedSize()
        .shadow(color: .black.opacity(0.45), radius: 6, y: 3)
        .transition(.scale(scale: 0.7).combined(with: .opacity))
    }
}

// MARK: - Vertical track

/// Vertical pass track: one row per step (free cell, node on the rail, paid cells), column labels on top.
struct PassTrackList<Cell: View>: View {
    let steps: Int
    /// Steps reached (rail filled up to here).
    let reached: Int
    /// Step highlighted as "you are here" (the list opens on it).
    let current: Int
    /// Column 0 is the free track (left of the rail), the others are paid tracks (right of the rail).
    let columns: [(title: String, tint: ShopTint, art: String?)]
    /// Extra room under the last row (a floating "Claim all" button must never hide it for good).
    let bottomInset: CGFloat
    let cell: (_ column: Int, _ step: Int) -> Cell

    init(steps: Int, reached: Int, current: Int, columns: [(title: String, tint: ShopTint, art: String?)],
         bottomInset: CGFloat = 0, @ViewBuilder cell: @escaping (_ column: Int, _ step: Int) -> Cell) {
        self.steps = steps
        self.reached = reached
        self.current = current
        self.columns = columns
        self.bottomInset = bottomInset
        self.cell = cell
    }

    private let nodeWidth: CGFloat = 44
    private var paidColumns: [Int] { Array(columns.indices.dropFirst()) }

    var body: some View {
        VStack(spacing: 6) {
            header
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(1...max(1, steps), id: \.self) { k in
                            row(k).id(k)
                        }
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 8 + bottomInset)
                }
                .onAppear {
                    let target = max(1, min(steps, current))
                    DispatchQueue.main.async { proxy.scrollTo(target, anchor: .center) }
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            if !columns.isEmpty { label(0) }
            Color.clear.frame(width: nodeWidth, height: 1)
            ForEach(paidColumns, id: \.self) { c in label(c) }
        }
    }

    private func label(_ c: Int) -> some View {
        let col = columns[c]
        return HStack(spacing: 5) {
            if let art = col.art, UIKitArt.has(art) {
                KitImage(name: art).frame(width: 24, height: 24)
            }
            // Round 11: one label shape and one font for every track (Nunito, never below 13.5 pt).
            Text(col.title)
                .font(Theme.display(15))
                .foregroundColor(col.tint.text)
                .shadow(color: col.tint.text == .white ? .black.opacity(0.45) : .clear, radius: 0, y: 1)
                .labelLines(col.title, 2, minScale: 0.9)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 36)
        .glossyTile(col.tint, cornerRadius: 10)
    }

    private func row(_ k: Int) -> some View {
        let isCurrent = k == max(1, min(steps, current))
        return HStack(spacing: 8) {
            if !columns.isEmpty {
                cell(0, k).frame(maxWidth: .infinity)
            }
            node(k, isCurrent: isCurrent)
            ForEach(paidColumns, id: \.self) { c in
                cell(c, k).frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(isCurrent ? Theme.goldLight.opacity(0.22) : Color.clear)
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(isCurrent ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.clear), lineWidth: 2.5))
        )
    }

    /// Step node on the vertical rail: the rail runs the full row height, gold up to the reached step.
    private func node(_ k: Int, isCurrent: Bool) -> some View {
        ZStack {
            VStack(spacing: 0) {
                Rectangle()
                    .fill(k <= reached ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.black.opacity(0.35)))
                    .frame(width: 8)
                    .opacity(k == 1 ? 0 : 1)
                Rectangle()
                    .fill(k < reached ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.black.opacity(0.35)))
                    .frame(width: 8)
                    .opacity(k == steps ? 0 : 1)
            }
            .padding(.vertical, -7)
            TrackNode(step: k, reached: k <= reached, current: isCurrent)
            if isCurrent, UIKitArt.has("ic_beetle") {
                // "You are here": the beetle sits on the current step.
                KitImage(name: "ic_beetle")
                    .frame(width: 22, height: 22)
                    .offset(x: 16, y: -20)
            }
        }
        .frame(width: nodeWidth)
        .frame(maxHeight: .infinity)
    }
}

// MARK: - Grand prize banner

/// Top banner of a pass: the grand prize on a glow, and what the paid track adds in total.
struct PassPrizeBanner: View {
    /// Reward of the last paid step (the grand prize).
    let grandPrize: RewardBundle
    /// "Главный приз: ступень 30".
    let caption: String
    /// "Премиум даёт ещё:" (or "this is all yours" once bought).
    let headline: String
    /// Sum of every paid-track reward.
    let total: RewardBundle

    var body: some View {
        let prize = Self.highlight(grandPrize)
        HStack(spacing: 12) {
            ZStack {
                ShopGlow().frame(width: 120, height: 100)
                // Review round 12: an outfit grand prize shows the painted bug in that outfit, not a plain medal.
                if let sid = grandPrize.skins.first, let skin = SkinCatalog.skin(sid) {
                    SkinBugView(skin: skin, species: Species(rawValue: skin.species) ?? .ant, spriteFallback: true)
                        .frame(width: 72, height: 72)
                } else if let prize {
                    RewardIcon(item: prize, size: 54)
                } else if UIKitArt.has("ui_chest_gold") {
                    KitImage(name: "ui_chest_gold").frame(width: 60, height: 60)
                }
            }
            .frame(width: 76, height: 76)
            .overlay(alignment: .bottom) {
                // "x1" under a single prize said nothing and sat on the frame; only real amounts are shown.
                if let prize, prize.amount != "x1", grandPrize.skins.isEmpty {
                    Text(prize.amount)
                        .font(Theme.display(15))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.6), radius: 0, y: 1)
                        .lineLimit(1)
                        .fixedSize()
                        .offset(y: 2)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(caption)
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(Theme.inkSoft)
                    .labelLines(caption, 1, minScale: 1)
                Text(headline)
                    .font(Theme.heading(17))
                    .foregroundColor(Theme.ink)
                    .labelLines(headline, 2, minScale: 0.8)
                    .fixedSize(horizontal: false, vertical: true)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 66), spacing: 6, alignment: .leading)],
                          alignment: .leading, spacing: 4) {
                    ForEach(Self.totalItems(total)) { item in
                        HStack(spacing: 3) {
                            RewardIcon(item: item, size: 20)
                            Text(item.amount)
                                .font(Theme.display(14))
                                .foregroundColor(Theme.ink)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        // Round 14: a tap or a hold says what the item is.
                        .rewardTip(item)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .glossyTile(.gold, cornerRadius: 18, highlight: true)
    }

    /// The most precious item of the grand prize (skin > frame > gold pack > joker > rare pack > gems > first).
    static func highlight(_ reward: RewardBundle) -> RewardItem? {
        let items = reward.displayItems
        for id in ["skin", "frame", "pack_gold", "joker", "pack_rare", "gems"] {
            if let hit = items.first(where: { $0.id == id }) { return hit }
        }
        return items.first
    }

    /// Items of the total, with every booster folded into one "random booster" count so the list stays short.
    static func totalItems(_ total: RewardBundle) -> [RewardItem] {
        var folded = total
        let boosterCount = total.boosters.values.reduce(0, +)
        folded.boosters = boosterCount > 0 ? ["random": boosterCount] : [:]
        return Array(folded.displayItems.prefix(6))
    }
}
