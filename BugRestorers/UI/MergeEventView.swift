//
//  MergeEventView.swift
//  UI
//
//  event_merge "Restorer's Workshop" (LiveEventsMerge.swift, art 300-309): three orders on the spring card
//  background, a 7x9 workbench and four generators. Tap a generator -> a tier-1 item (1 gear); drag an item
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

    var body: some View {
        let state = events.mergeState(event)
        let goal = MergeRules.goal
        let value = events.progressValue(for: event)
        VStack(spacing: 10) {
            EventHeader(event: event, onClose: onClose)
            ScrollView {
                VStack(spacing: 14) {
                    // The header above already names the event: art only, no duplicated title.
                    EventThemeBanner(event: event)
                    HStack(spacing: 10) {
                        ProgressBar(value: Double(value) / Double(max(1, goal)), height: 18, tint: Theme.green,
                                    label: LF("merge.points", value, goal))
                        tokenChip
                    }
                    orders(state: state)
                    board(state: state)
                    generators
                    Text(L("merge.how"))
                        .font(Theme.font(13, .semibold))
                        .foregroundColor(Theme.textOnDarkSoft)
                        .multilineTextAlignment(.center)
                    if event.isActive(at: events.now) && events.tokenPacksLeft(event) > 0 {
                        GemPriceButton(price: events.tokenPackGems(event), kind: .secondary, fontSize: 15, fullWidth: true,
                                       title: LF("merge.buy", events.tokenPackSize(event)),
                                       leadingArt: EventArt.tokenName(event, amount: EventArt.packTokenAmount(events.tokenPackSize(event)))) {
                            events.buyTokenPack(event)
                        } onShort: {
                            AppRouter.shared.openShop(source: "merge_gems")
                        }
                    }
                    grandPrize
                    EventTiersList(event: event)
                }
                .padding(16)
            }
        }
        .eventBackground(event)
        .onAppear {
            SoundEngine.shared.playEventMusic(theme: "merge")
            events.startTokenEvent(event)
        }
        .onDisappear { SoundEngine.shared.playEventMusic(theme: nil) }
    }

    private var tokenChip: some View {
        HStack(spacing: 4) {
            EventTokenIcon(size: 28, event: event)
            Text("\(events.eventTokenCount(event))")
                .font(Theme.display(18))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundColor(Theme.ink)
                .monospacedDigit()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Capsule().fill(Theme.cream))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(LF("merge.gears_a11y", events.eventTokenCount(event))))
    }

    // MARK: Orders

    private func orders(state: MergeProgress) -> some View {
        let list = events.mergeOrders(event)
        let onScene = EventArt.rewardPanel(event) != nil
        return VStack(alignment: .leading, spacing: 6) {
            Text(L("merge.orders"))
                .font(Theme.font(14, .heavy))
                .foregroundColor(onScene ? .white : Theme.textOnDark)
                .shadow(color: .black.opacity(onScene ? 0.6 : 0), radius: 1, y: 1)
            HStack(spacing: 8) {
                ForEach(Array(list.enumerated()), id: \.offset) { slot, order in
                    orderCard(order, slot: slot)
                }
            }
        }
        .padding(8)
        .background(WinterRewardPanelBackground(event: event, cornerRadius: 16))
        .overlay(SparkBurst(trigger: orderBurst, count: 22, color: Theme.goldLight, speed: 170, confetti: true)
            .allowsHitTesting(false))
    }

    private func orderCard(_ order: MergeOrder, slot: Int) -> some View {
        let ready = events.mergeCanDeliver(event, slot: slot)
        return VStack(spacing: 4) {
            HStack(spacing: 2) {
                ForEach(Array(order.items.enumerated()), id: \.offset) { _, item in
                    MergeItemArt(item: item)
                        .frame(width: 38, height: 38)
                }
            }
            .frame(height: 40)
            Text(LF("merge.order_points", order.points))
                .font(Theme.font(11, .heavy))
                .foregroundColor(Theme.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Button {
                deliver(slot)
            } label: {
                Text(L("merge.deliver"))
                    .font(Theme.font(12, .heavy))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity)
                    // Locked: solid dark grey so the white label stays readable (was faded grey on cream).
                    .background(Capsule().fill(ready ? Theme.green : Theme.inkSoft))
            }
            .buttonStyle(.plain)
            .disabled(!ready)
        }
        .padding(6)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.cream.opacity(0.95)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(ready ? Theme.green : Theme.gold, lineWidth: ready ? 3 : 1.5))
        .juicePulse(ready, amount: 0.04)
        .accessibilityElement(children: .combine)
    }

    // MARK: Board

    private func board(state: MergeProgress) -> some View {
        let w = MergeRules.width, h = MergeRules.height
        return GeometryReader { geo in
            let cell = min(geo.size.width / CGFloat(w), geo.size.height / CGFloat(h))
            ZStack(alignment: .topLeading) {
                ForEach(0..<(w * h), id: \.self) { c in
                    RoundedRectangle(cornerRadius: cell * 0.16)
                        .fill(Theme.cream.opacity(selected == c ? 0.95 : 0.55))
                        .overlay(RoundedRectangle(cornerRadius: cell * 0.16)
                            .strokeBorder(selected == c ? Theme.goldLight : Theme.gold.opacity(0.5), lineWidth: selected == c ? 3 : 1))
                        .padding(cell * 0.04)
                        .frame(width: cell, height: cell)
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
                SparkBurst(trigger: sparkle, count: 30, color: Theme.goldLight, speed: 200, confetti: true)
                    .allowsHitTesting(false)
            }
            .frame(width: cell * CGFloat(w), height: cell * CGFloat(h))
            .coordinateSpace(name: "mergeBoard")
            .frame(maxWidth: .infinity)
        }
        .aspectRatio(CGFloat(w) / CGFloat(h), contentMode: .fit)
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.3)))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.gold, lineWidth: 2))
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

    private var generators: some View {
        HStack(spacing: 8) {
            ForEach(MergeChain.allCases, id: \.rawValue) { chain in
                Button {
                    spawn(chain)
                } label: {
                    VStack(spacing: 2) {
                        DigArt(name: chain.generatorArt, fallback: "shippingbox.fill", tint: Theme.accentDark)
                            .frame(width: 52, height: 52)
                            .overlay(alignment: .bottomTrailing) {
                                HStack(spacing: 1) {
                                    Text("1").font(Theme.font(11, .heavy)).foregroundColor(.white)
                                    EventTokenIcon(size: 13, event: event)
                                }
                                .padding(.horizontal, 4)
                                .background(Capsule().fill(Theme.accentDark))
                                .offset(x: 4, y: 2)
                            }
                        Text(L(chain.titleKey))
                            .font(Theme.font(11, .heavy))
                            .foregroundColor(Theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.cream))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(LF("merge.generator_a11y", L(chain.titleKey))))
            }
        }
    }

    /// The grand prize (spring caterpillar) on the spring card background.
    private var grandPrize: some View {
        HStack(spacing: 10) {
            if BugSprites.has(MergeRules.grandSkin), let img = BugSprites.image(MergeRules.grandSkin, pose: "master") {
                img.resizable().aspectRatio(contentMode: .fit).frame(width: 64, height: 64)
            } else {
                Image(systemName: "crown.fill").font(.system(size: 30, weight: .bold)).foregroundColor(Theme.gold)
                    .frame(width: 64, height: 64)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(L("board.grand_prize"))
                    .font(Theme.font(14, .heavy))
                    .foregroundColor(EventArt.rewardPanel(event) == nil ? Theme.ink : .white)
                Text(L("merge.grand_hint"))
                    .font(Theme.font(12, .bold))
                    .foregroundColor(EventArt.rewardPanel(event) == nil ? Theme.inkSoft : .white)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(Theme.cream.opacity(EventArt.rewardPanel(event) == nil ? 0.9 : 0))
                WinterRewardPanelBackground(event: event, cornerRadius: 14)
            }
        )
        .accessibilityElement(children: .combine)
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
