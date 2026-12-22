//
//  MergeEventView.swift
//  UI
//
//  event_merge "Restorer's Workshop" (LiveEventsMerge.swift, art 300-309): three orders on the spring card
//  background, a 7x9 workbench (starts with 9 items; empty cells are dusty recesses / storage crates) and four
//  generators. Tap a generator -> a tier-1 item (1 gear); drag an item
//  onto the same item -> next tier (pop + bounce, sparkle on tier 6); tap an item, then a cell, does the same
//  without dragging. Every image falls back to a drawn shape.
//

import SwiftUI

struct MergeEventView: View {
    let event: LiveEventDef
    let onClose: () -> Void
    @ObservedObject private var events = LiveEvents.shared
    /// Cell picked by a tap (tap-to-move), or nil.
    @State private var selected: Int? = nil
    /// Cell being dragged and its offset.
    @State private var dragging: Int? = nil
    @State private var dragOffset: CGSize = .zero
    /// Pop on the cell that just merged / got a new item.
    @State private var popCell: Int? = nil
    @State private var pop = 0
    @State private var sparkle = 0
    @State private var orderBurst = 0

    @State private var popup: MinigamePopup? = nil
    /// Generator that just made an item (bounce).
    @State private var genPop: [Int: Int] = [:]
    /// Ring flash per order slot on delivery.
    @State private var deliverFlash: [Int: Int] = [:]
    /// Small sparks on the cell that just merged.
    @State private var mergeBurst = 0

    private var canBuy: Bool { event.isActive(at: events.now) && events.tokenPacksLeft(event) > 0 }

    var body: some View {
        let state = events.mergeState(event)
        let goal = MergeRules.goal
        let value = events.progressValue(for: event)
        VStack(spacing: 8) {
            // Review 9: one-line title (shrinks to fit) instead of the shared header's 2-line wrap.
            MergeEventHeader(event: event, onClose: onClose)
            // One screen: HUD, orders, the workbench as big as it fits with the generators beside it, chests.
            VStack(spacing: 8) {
                MinigameHUD(event: event, canBuy: canBuy, tokenA11y: LF("merge.gears_a11y", events.eventTokenCount(event)), popup: $popup) {
                    MinigamePill(text: LF("merge.points", value, goal), art: "merge_gen_paint")
                }
                .accessibilityElement(children: .contain)
                orders(state: state)
                HStack(alignment: .center, spacing: 8) {
                    board(state: state)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    generators
                        .frame(width: 74)
                }
                MinigameRewardTrack(event: event, popup: $popup)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
        .eventBackground(event)
        .minigamePopups(event: event, popup: $popup, howKey: "merge.how",
                        buyTitle: LF("merge.buy", events.tokenPackSize(event)), canBuy: canBuy, shopSource: "merge_gems",
                        tierTitle: { LF("merge.points", $0.threshold, goal) },
                        grand: { MinigameGrandSkin(skin: MergeRules.grandSkin, hint: L("merge.grand_hint")) })
        .onAppear {
            SoundEngine.shared.playEventMusic(theme: "merge")
            events.startTokenEvent(event)
        }
        .onDisappear { SoundEngine.shared.playEventMusic(theme: nil) }
    }

    // MARK: Orders

    private func orders(state: MergeProgress) -> some View {
        let list = events.mergeOrders(event)
        return HStack(spacing: 6) {
            ForEach(Array(list.enumerated()), id: \.offset) { slot, order in
                orderCard(order, slot: slot)
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 14)
        .padding(.bottom, 6)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: "#3B2A1E").opacity(0.88), Color(hex: "#1E140D").opacity(0.88)],
                                         startPoint: .top, endPoint: .bottom))
                WinterRewardPanelBackground(event: event, cornerRadius: 16)
            }
        )
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 2))
        .overlay(alignment: .top) {
            Text(L("merge.orders"))
                .font(Theme.heading(14))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.6), radius: 1, y: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.86)   // 12 pt floor
                .padding(.horizontal, 14)
                .padding(.vertical, 2)
                .background(Capsule().fill(LinearGradient(colors: [Color(hex: "#B3261E"), Color(hex: "#7A1712")],
                                                          startPoint: .top, endPoint: .bottom)))
                .overlay(Capsule().strokeBorder(Theme.goldLight, lineWidth: 1.5))
                .offset(y: -9)
        }
        .overlay(SparkBurst(trigger: orderBurst, count: 22, color: Theme.goldLight, speed: 170, confetti: true)
            .allowsHitTesting(false))
    }

    private func orderCard(_ order: MergeOrder, slot: Int) -> some View {
        let ready = events.mergeCanDeliver(event, slot: slot)
        return VStack(spacing: 3) {
            HStack(spacing: 2) {
                ForEach(Array(order.items.enumerated()), id: \.offset) { _, item in
                    MergeItemArt(item: item)
                        .frame(width: 34, height: 34)
                }
            }
            .frame(height: 36)
            Button {
                // Not ready: `deliver` answers with a warning haptic (no `.disabled`, which greys the pill out).
                deliver(slot)
            } label: {
                HStack(spacing: 3) {
                    Text(ready ? L("merge.deliver") : LF("merge.order_points", order.points))
                        .font(Theme.display(13))
                        .foregroundColor(ready ? .white : Theme.ink)
                        .shadow(color: ready ? .black.opacity(0.35) : .clear, radius: 0.5, y: 1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.9)
                }
                .padding(.horizontal, 5)
                .frame(maxWidth: .infinity)
                .frame(height: 24)
                // Round 11: the order's reward is a gold pill (it is a prize, not a disabled button); green once
                // the order can be delivered.
                .background(Capsule().fill(ready ? AnyShapeStyle(LinearGradient(colors: [Color(hex: "#8EE05A"), Theme.green],
                                                                                  startPoint: .top, endPoint: .bottom))
                                                 : AnyShapeStyle(Theme.goldGradient)))
                .overlay(Capsule().strokeBorder(ready ? Color.white.opacity(0.7) : Theme.goldDark, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L("merge.deliver") + ", " + LF("merge.order_points", order.points)))
        }
        .padding(5)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.cream.opacity(0.96)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(ready ? Theme.green : Theme.gold, lineWidth: ready ? 3 : 1.5))
        .overlay(RingFlash(trigger: deliverFlash[slot] ?? 0, color: Theme.goldLight))
        .shadow(color: ready ? Theme.green.opacity(0.6) : .clear, radius: 6)
        .juicePulse(ready, amount: 0.04)
        .accessibilityElement(children: .combine)
    }

    // MARK: Board

    private func board(state: MergeProgress) -> some View {
        let w = MergeRules.width, h = MergeRules.height
        return GeometryReader { geo in
            let cell = min(geo.size.width / CGFloat(w), geo.size.height / CGFloat(h))
            let crateRow = MergeEmptyCell.crateRow(state)
            ZStack(alignment: .topLeading) {
                // Sockets: dusty recesses, storage crates in the unused bottom rows (EventMinigamesFix.swift).
                ForEach(0..<(w * h), id: \.self) { c in
                    MergeEmptyCell(cell: cell, crate: state.item(at: c) == nil && c / w >= crateRow, selected: selected == c)
                        .contentShape(Rectangle())
                        .position(center(c, cell))
                        .onTapGesture { tapCell(c) }
                        .accessibilityHidden(state.item(at: c) == nil)
                }
                ForEach(0..<(w * h), id: \.self) { c in
                    if let item = state.item(at: c) {
                        MergeItemArt(item: item)
                            .padding(cell * 0.08)
                            .frame(width: cell, height: cell)
                            .scaleEffect(dragging == c ? 1.15 : 1)
                            .modifier(PopBounce(trigger: popCell == c ? pop : 0))
                            .offset(dragging == c ? dragOffset : .zero)
                            .zIndex(dragging == c ? 10 : 0)
                            .position(center(c, cell))
                            .onTapGesture { tapCell(c) }
                            .gesture(
                                DragGesture(minimumDistance: 6, coordinateSpace: .named("mergeBoard"))
                                    .onChanged { v in
                                        if dragging == nil { Haptics.shared.selection() }
                                        dragging = c
                                        selected = nil
                                        dragOffset = v.translation
                                    }
                                    .onEnded { v in
                                        let target = cellAt(v.location, cell: cell)
                                        dragging = nil
                                        dragOffset = .zero
                                        if let target { move(from: c, to: target) }
                                    }
                            )
                            .accessibilityLabel(Text(LF("merge.item_a11y", L(item.chain.titleKey), item.tier)))
                            .accessibilityAddTraits(.isButton)
                    }
                }
                SparkBurst(trigger: mergeBurst, count: 12, color: Theme.goldLight, speed: 110)
                    .frame(width: cell, height: cell)
                    .position(center(popCell ?? 0, cell))
                    .allowsHitTesting(false)
                SparkBurst(trigger: sparkle, count: 30, color: Theme.goldLight, speed: 200, confetti: true)
                    .allowsHitTesting(false)
            }
            .frame(width: cell * CGFloat(w), height: cell * CGFloat(h))
            .coordinateSpace(name: "mergeBoard")
            .frame(maxWidth: .infinity)
        }
        .aspectRatio(CGFloat(w) / CGFloat(h), contentMode: .fit)
        .padding(5)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: "#5A3B22").opacity(0.9), Color(hex: "#3B2A1E").opacity(0.9)],
                                     startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 2.5))
        .shadow(color: .black.opacity(0.35), radius: 6, y: 4)
    }

    private func center(_ c: Int, _ cell: CGFloat) -> CGPoint {
        CGPoint(x: (CGFloat(c % MergeRules.width) + 0.5) * cell, y: (CGFloat(c / MergeRules.width) + 0.5) * cell)
    }

    private func cellAt(_ p: CGPoint, cell: CGFloat) -> Int? {
        guard cell > 0, p.x >= 0, p.y >= 0 else { return nil }
        let x = Int(p.x / cell), y = Int(p.y / cell)
        guard x < MergeRules.width, y < MergeRules.height else { return nil }
        return y * MergeRules.width + x
    }

    // MARK: Generators

    /// Round 14: the captions are 12 pt and never shrink. The column is 74 pt wide (uk "Годинники" fits) and,
    /// on a short screen (iPhone SE), the art steps down 42 -> 36 -> 30 -> 26 pt instead of squeezing the text.
    private var generators: some View {
        ViewThatFits(in: .vertical) {
            generatorColumn(art: 42)
            generatorColumn(art: 36)
            generatorColumn(art: 30)
            generatorColumn(art: 26)
        }
        .frame(maxHeight: 360)
    }

    private func generatorColumn(art: CGFloat) -> some View {
        VStack(spacing: 6) {
            ForEach(MergeChain.allCases, id: \.rawValue) { chain in
                Button {
                    spawn(chain)
                } label: {
                    VStack(spacing: 1) {
                        // Round 11: the price badge sits under the art (it used to cover the generator's corner).
                        DigArt(name: chain.generatorArt, fallback: "shippingbox.fill", tint: Theme.accentDark)
                            .frame(width: art, height: art)
                            .shadow(color: .black.opacity(0.3), radius: 1.5, y: 1.5)
                            .modifier(PopBounce(trigger: genPop[chain.rawValue] ?? 0))
                        HStack(spacing: 1) {
                            Text("1").font(Theme.display(12)).foregroundColor(.white)
                            EventTokenIcon(size: 13, event: event)
                        }
                        .padding(.horizontal, 4)
                        .background(Capsule().fill(Theme.accentDark))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
                        Text(L(chain.titleKey))
                            .font(Theme.font(12, .heavy))
                            .foregroundColor(Theme.ink)
                            .lineLimit(1)
                            .allowsTightening(true)
                            .fixedSize()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(LinearGradient(colors: [Theme.cream, Theme.creamDark], startPoint: .top, endPoint: .bottom))
                    )
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.gold, lineWidth: 1.5))
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 2)
                }
                .buttonStyle(TodayPressStyle())
                .accessibilityLabel(Text(LF("merge.generator_a11y", L(chain.titleKey))))
            }
        }
    }

    // MARK: Actions

    private func spawn(_ chain: MergeChain) {
        if events.eventTokenCount(event) < 1 {
            Haptics.shared.warning()
            AppRouter.shared.showToast(L("merge.no_gears"))
            return
        }
        guard let cell = events.mergeSpawn(event, chain: chain) else {
            Haptics.shared.warning()
            AppRouter.shared.showToast(L("merge.board_full"))
            return
        }
        SoundEngine.shared.play(.click)
        Haptics.shared.light()
        genPop[chain.rawValue, default: 0] += 1
        popCell = cell
        pop += 1
    }

    private func tapCell(_ c: Int) {
        let hasItem = events.mergeState(event).item(at: c) != nil
        if let from = selected {
            selected = nil
            if from != c { move(from: from, to: c) }
        } else if hasItem {
            selected = c
            Haptics.shared.selection()
        }
    }

    private func move(from: Int, to: Int) {
        switch events.mergeMove(event, from: from, to: to) {
        case .merged(let item):
            popCell = to
            pop += 1
            mergeBurst += 1
            if item.tier >= MergeRules.maxTier {
                sparkle += 1
                SoundEngine.shared.play(.fanfare)
                Haptics.shared.play(.win)
            } else {
                SoundEngine.shared.play(event: .mergePop)
                Haptics.shared.medium()
            }
        case .moved, .swapped:
            SoundEngine.shared.play(.tick)
            Haptics.shared.light()
        case .none:
            break
        }
    }

    private func deliver(_ slot: Int) {
        guard let d = events.mergeDeliver(event, slot: slot) else {
            Haptics.shared.warning()
            return
        }
        deliverFlash[slot, default: 0] += 1
        orderBurst += 1
        SoundEngine.shared.play(.coin)
        Haptics.shared.success()
        AppRouter.shared.showToast(LF("merge.delivered", d.coins, d.points))
        if !d.milestoneRewards.isEmpty {
            SoundEngine.shared.play(.fanfare)
            if d.milestoneRewards.packs.values.reduce(0, +) > 0 { AppRouter.shared.push(.packOpen) }
        }
    }
}

/// Merge item art (merge_<chain>_<tier>), a tier badge on a tinted tile as the fallback.
struct MergeItemArt: View {
    let item: MergeItem

    var body: some View {
        if UIKitArt.has(item.art) {
            KitImage(name: item.art)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 8).fill(tint.opacity(0.35 + 0.1 * Double(item.tier)))
                Text("\(item.tier)")
                    .font(Theme.font(16, .heavy))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.5), radius: 1, y: 1)
            }
            .padding(2)
        }
    }

    private var tint: Color {
        switch item.chain {
        case .paint: return Theme.red
        case .frame: return Theme.accentDark
        case .glass: return Theme.blue
        case .clock: return Theme.gold
        }
    }
}

/// Scale pop (1 -> 1.3 -> 1) each time `trigger` changes.
struct PopBounce: ViewModifier {
    let trigger: Int
    @State private var scale: CGFloat = 1

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale)
            // A new item (generator spawn) appears with the trigger already set; a merge changes it.
            .onAppear { bounce(trigger) }
            .onChange(of: trigger) { t in bounce(t) }
    }

    private func bounce(_ t: Int) {
        guard t > 0, !SnapshotMode.isActive else { return }
        withAnimation(.spring(response: 0.16, dampingFraction: 0.45)) { scale = 1.3 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { scale = 1 }
        }
    }
}

/// Merge event header: back, the title (one line; two when a themed title is long), timer. Same look as `EventHeader`.
private struct MergeEventHeader: View {
    let event: LiveEventDef
    let onClose: () -> Void

    var body: some View {
        let kind = event.kind ?? .race
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                IconButton("chevron.backward", size: 40, action: onClose)
                Text(event.theme == nil ? kind.title : event.displayTitle)
                    .font(Theme.heading(24))
                    .foregroundColor(Theme.textOnDark)
                    // Round 14: never under 0.75; a long themed title takes two lines instead.
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .fixedSize(horizontal: false, vertical: true)
                    .shadow(color: .black.opacity(0.75), radius: 2, y: 1)
                    .accessibilityAddTraits(.isHeader)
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
