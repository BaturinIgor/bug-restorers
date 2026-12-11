//
//  StampView.swift
//  UI
//
//  event_stamp: a card of stamps; a stamp for any purchase or for every N wins.
//  Igor (build 103): the flat list looked cheap. Now: a painted hall behind, a passport album page with
//  inked stamps and a big "N / 8", the next stamp large with the game bar, a reward grid of tiles with big
//  painted rewards (coin piles, packs) and the last stamp as a grand-prize card with a gold chest.
//

import SwiftUI

struct StampView: View {
    let event: LiveEventDef
    let onClose: () -> Void
    @ObservedObject private var events = LiveEvents.shared

    /// Painted hall behind the screen (dimmed by SceneTabBackground); winter events keep their own scene.
    static var sceneName: String {
        ["hall_dutch_golden_age_restored", "hall_baroque_restored", "bg_collections"].first { UIKitArt.has($0) }
            ?? "bg_collections"
    }

    var body: some View {
        VStack(spacing: 8) {
            EventHeader(event: event, onClose: onClose)
            // One screen when it fits (regular, then compact sizes); a scroll only as the last fallback
            // (huge Dynamic Type or a long stamp card).
            ViewThatFits(in: .vertical) {
                content(compact: false)
                content(compact: true)
                ScrollView(showsIndicators: false) { content(compact: true) }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .background(backdrop)
        .eventBackground(event)
    }

    @ViewBuilder private var backdrop: some View {
        if EventArt.background(event) == nil {
            SceneTabBackground(scene: Self.sceneName)
        }
    }

    private func content(compact: Bool) -> some View {
        let goal = max(1, events.goal(for: event))
        let value = events.progressValue(for: event)
        let tiers = events.tiers(for: event).filter { $0.track == "main" }
        let steps = tiers.filter { $0.threshold < goal }
        let grand = tiers.last { $0.threshold >= goal }
        return VStack(spacing: compact ? 8 : 12) {
            StampAlbumPage(event: event, goal: goal, value: value, compact: compact)
            if value < goal {
                nextStampCard(value: value, compact: compact)
            }
            claimButton
            if !steps.isEmpty {
                StampRewardGrid(event: event, steps: steps, value: value, compact: compact)
            }
            if let grand {
                StampGrandPrizeCard(event: event, tier: grand, goal: goal, value: value, compact: compact)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
    }

    /// Held rewards (clock guard): the same claim as the old tier list.
    @ViewBuilder private var claimButton: some View {
        if !events.claimableTiers(for: event).isEmpty {
            PrimaryButton(L("events.claim"), systemImage: "gift.fill", kind: .green, fullWidth: true) {
                let r = events.claimPending(event)
                if !r.isEmpty {
                    SoundEngine.shared.play(.coin)
                    AppRouter.shared.showToast(L("common.reward_received"))
                    if r.packs.values.reduce(0, +) > 0 { AppRouter.shared.push(.packOpen) }
                }
            }
        }
    }

    /// Next stamp large on a soft glow, the wins bar and a short hint with the shop button.
    private func nextStampCard(value: Int, compact: Bool) -> some View {
        let winsPer = max(1, event.int("wins_per_stamp", 10))
        let wins = events.progress(for: event).winsTowardStamp % winsPer
        let medal: CGFloat = compact ? 50 : 64
        return HStack(spacing: 12) {
            ZStack {
                SoftGlow().frame(width: medal * 1.6, height: medal * 1.6)
                if let art = StampArt.name(for: value + 1) {
                    KitImage(name: art)
                        .frame(width: medal, height: medal)
                        .shadow(color: .black.opacity(0.45), radius: 3, x: 0, y: 2)
                } else {
                    PaintedGlyph(systemName: "seal.fill")
                        .font(.system(size: medal * 0.7, weight: .bold))
                        .foregroundColor(Theme.purple)
                }
            }
            .frame(width: medal + 8, height: medal + 8)
            VStack(alignment: .leading, spacing: compact ? 5 : 7) {
                Text(L("stamp.next"))
                    .font(Theme.display(compact ? 17 : 19))
                    .foregroundColor(Theme.goldLight)
                    .shadow(color: .black.opacity(0.5), radius: 0, y: 1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                KitProgressBar(value: Double(wins) / Double(winsPer), fill: .purple,
                               height: compact ? 20 : 24, label: "\(wins)/\(winsPer)")
                HStack(spacing: 8) {
                    Text(L("stamp.hint"))
                        .font(Theme.font(13, .semibold))
                        .foregroundColor(Theme.textOnDark)
                        .lineLimit(3)
                        .minimumScaleFactor(0.92)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    PrimaryButton(L("stamp.shop"), systemImage: "cart.fill", art: "ic_shop", kind: .gold, fontSize: 15) {
                        AppRouter.shared.openShop(source: "stamp")
                    }
                    .fixedSize()
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, compact ? 8 : 10)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: "#3B2550").opacity(0.92), Color(hex: "#1E1228").opacity(0.92)],
                                     startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 2))
        .shadow(color: .black.opacity(0.4), radius: 5, y: 3)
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
    func passportPage(padding inner: CGFloat = 18) -> some View {
        padding(inner)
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

// MARK: - Album page

/// Passport page: title and a big "N / 8" on top, collected stamps inked in colour, missing ones faint.
struct StampAlbumPage: View {
    let event: LiveEventDef
    let goal: Int
    let value: Int
    let compact: Bool

    var body: some View {
        let cols = goal <= 4 ? goal : (goal <= 8 ? 4 : (goal <= 10 ? 5 : 6))
        let slot: CGFloat = compact ? 44 : 56
        VStack(spacing: compact ? 6 : 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(L("stamp.album"))
                    .font(Theme.heading(compact ? 18 : 20))
                    .foregroundColor(StampArt.burgundy)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(min(value, goal)) / \(goal)")
                    .font(Theme.display(compact ? 26 : 32))
                    .foregroundColor(value >= goal ? Theme.green : StampArt.burgundy)
                    .lineLimit(1)
                    .fixedSize()
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: max(1, cols)),
                      spacing: compact ? 4 : 8) {
                ForEach(1...goal, id: \.self) { k in
                    StampSlot(number: k, stamped: k <= value, big: k == goal, next: k == value + 1,
                              size: slot, tokenArt: EventArt.tokenName(event, amount: k == goal ? 3 : 1))
                }
            }
        }
        .passportPage(padding: compact ? 14 : 18)
    }
}

struct StampSlot: View {
    let number: Int
    let stamped: Bool
    let big: Bool
    /// The stamp the player earns next: a gold dashed ring.
    var next: Bool = false
    var size: CGFloat = 52
    /// Winter stamp card: snowflake tokens (token_snow_*) when the stamp art is missing.
    var tokenArt: String? = nil

    var body: some View {
        let tilt = Angle.degrees(Double((number * 37) % 24) - 12)
        ZStack {
            if stamped, let art = StampArt.name(for: number) {
                // Ink press: a faint smudge ring under the coloured stamp, slight tilt.
                Circle()
                    .fill(StampArt.burgundy.opacity(0.12))
                    .frame(width: size * 0.98, height: size * 0.98)
                    .offset(x: 1.5, y: 2)
                    .blur(radius: 1.5)
                KitImage(name: art)
                    .frame(width: size, height: size)
                    .rotationEffect(tilt)
                    .shadow(color: StampArt.burgundy.opacity(0.45), radius: 0.8, x: 0.8, y: 1.2)
            } else if stamped, let tokenArt {
                KitImage(name: tokenArt)
                    .frame(width: size * 0.8, height: size * 0.8)
                    .rotationEffect(tilt)
            } else if stamped {
                PaintedGlyph(systemName: "seal.fill")
                    .font(.system(size: size * 0.65, weight: .bold))
                    .foregroundColor(big ? Theme.gold : Theme.purple)
                    .rotationEffect(tilt)
                PaintedGlyph(systemName: "checkmark")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundColor(.white)
            } else {
                if let art = StampArt.name(for: number) {
                    KitImage(name: art)
                        .frame(width: size * 0.86, height: size * 0.86)
                        .saturation(0)
                        .opacity(0.13)
                }
                Circle()
                    .strokeBorder(style: StrokeStyle(lineWidth: next ? 2.5 : 1.5, dash: [4, 3]))
                    .foregroundColor(next ? Theme.gold : StampArt.burgundy.opacity(0.3))
                    .frame(width: size * 0.92, height: size * 0.92)
                Text("\(number)")
                    .font(Theme.display(size * 0.32))
                    .foregroundColor(next ? Theme.goldDark : StampArt.burgundy.opacity(0.4))
            }
        }
        .frame(width: size, height: size)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottomTrailing) {
            if big && !stamped {
                if UIKitArt.has("ui_chest_gold") {
                    KitImage(name: "ui_chest_gold").frame(width: 22, height: 22)
                } else {
                    PaintedGlyph(systemName: "gift.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(Theme.accentDark)
                }
            }
        }
    }
}

// MARK: - Rewards

/// State of one stamp reward on the screen (same rules as the old tier list).
enum StampTierState {
    case locked, current, ready, claimed

    @MainActor static func of(_ tier: EventTier, event: LiveEventDef, value: Int) -> StampTierState {
        let p = LiveEvents.shared.progress(for: event)
        if value >= tier.threshold {
            return p.claimedTiers.contains(tier.id) || !p.pendingTiers.contains(tier.id) ? .claimed : .ready
        }
        return tier.threshold == value + 1 ? .current : .locked
    }
}

/// Painted picture and short label of a stamp reward.
enum StampRewardArt {
    static func art(_ r: RewardBundle, grand: Bool, open: Bool) -> String? {
        var c: [String] = []
        if grand { c += open ? ["ui_chest_gold_open", "ui_chest_gold"] : ["ui_chest_gold"] }
        if r.packCount(.rare) > 0 { c.append("ui_pack_purple") }
        if r.packCount(.gold) > 0 || r.packCount(.common) > 0 || r.packCount(.single) > 0 { c.append("ui_pack_gold") }
        if r.coins > 0 {
            let k = r.coins >= 1_000 ? 4 : (r.coins >= 500 ? 3 : 2)
            c += ["coins_\(k)", "coins_1"]
        }
        if r.gems > 0 { c += ["gems_2", "gems_1"] }
        return c.first { UIKitArt.has($0) }
    }

    static func label(_ r: RewardBundle) -> String {
        for p in [PackType.gold, .rare, .common, .single] where r.packCount(p) > 0 {
            let name = L("pack.\(p.rawValue).name")
            return r.packCount(p) > 1 ? "\(name) x\(r.packCount(p))" : name
        }
        if r.coins > 0 { return CoinLabel.grouped(r.coins) }
        return r.displayItems.first?.amount ?? ""
    }
}

/// Reward steps before the grand prize as tiles in centred rows (4 per row, 5 for longer cards).
struct StampRewardGrid: View {
    let event: LiveEventDef
    let steps: [EventTier]
    let value: Int
    let compact: Bool

    var body: some View {
        let cols = steps.count <= 4 ? max(1, steps.count) : (steps.count <= 8 ? 4 : 5)
        let rows = stride(from: 0, to: steps.count, by: cols).map { Array(steps[$0..<min(steps.count, $0 + cols)]) }
        let tileH: CGFloat = compact ? 90 : 110
        let spacing: CGFloat = 8
        GeometryReader { geo in
            let w = max(40, (geo.size.width - spacing * CGFloat(cols - 1)) / CGFloat(cols))
            VStack(spacing: spacing) {
                ForEach(rows.indices, id: \.self) { i in
                    HStack(spacing: spacing) {
                        ForEach(rows[i]) { tier in
                            StampRewardTile(tier: tier, state: StampTierState.of(tier, event: event, value: value),
                                            compact: compact)
                                .frame(width: w, height: tileH)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(height: tileH * CGFloat(rows.count) + spacing * CGFloat(max(0, rows.count - 1)))
    }
}

struct StampRewardTile: View {
    let tier: EventTier
    let state: StampTierState
    let compact: Bool

    var body: some View {
        let icon: CGFloat = compact ? 40 : 52
        VStack(spacing: 2) {
            ZStack {
                if state == .current || state == .ready {
                    SoftGlow().frame(width: icon * 1.5, height: icon * 1.5)
                }
                if let art = StampRewardArt.art(tier.reward, grand: false, open: false) {
                    KitImage(name: art)
                        .frame(width: icon, height: icon)
                        .shadow(color: .black.opacity(0.3), radius: 2, y: 2)
                } else if let item = tier.reward.displayItems.first {
                    RewardIcon(item: item, size: icon * 0.8)
                }
            }
            .frame(height: icon)
            Text(StampRewardArt.label(tier.reward))
                .font(Theme.display(compact ? 14 : 16))
                .foregroundColor(state == .current ? .white : Theme.ink)
                .shadow(color: state == .current ? .black.opacity(0.4) : .clear, radius: 0, y: 1)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 4)
        .padding(.top, compact ? 10 : 14)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glossyTile(state == .current || state == .ready ? .gold : .cream, cornerRadius: 16,
                    highlight: state == .current || state == .ready)
        .saturation(state == .claimed ? 0.35 : 1)
        .opacity(state == .claimed ? 0.7 : 1)
        // The stamp this reward needs, pinned to the top-left corner.
        .overlay(alignment: .topLeading) {
            Group {
                if let art = StampArt.name(for: tier.threshold) {
                    KitImage(name: art)
                } else {
                    Text("\(tier.threshold)")
                        .font(Theme.font(13, .heavy))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Circle().fill(StampArt.burgundy))
                }
            }
            .frame(width: compact ? 24 : 28, height: compact ? 24 : 28)
            .rotationEffect(.degrees(-10))
            .shadow(color: .black.opacity(0.35), radius: 1, y: 1)
            .offset(x: -5, y: -5)
        }
        .overlay(alignment: .topTrailing) { StampTierBadge(state: state).offset(x: 5, y: -5) }
    }
}

/// Tick for a claimed reward, gift for a held one, nothing otherwise.
struct StampTierBadge: View {
    let state: StampTierState

    var body: some View {
        switch state {
        case .claimed:
            PaintedGlyph(systemName: "checkmark")
                .font(.system(size: 12, weight: .heavy))
                .foregroundColor(.white)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Theme.green))
                .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.5))
                .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
        case .ready:
            PaintedGlyph(systemName: "gift.fill")
                .font(.system(size: 12, weight: .heavy))
                .foregroundColor(.white)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Theme.red))
                .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.5))
                .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
        case .locked, .current:
            EmptyView()
        }
    }
}

/// The last stamp: a wide purple card with a gold chest on a glow and the full reward.
struct StampGrandPrizeCard: View {
    let event: LiveEventDef
    let tier: EventTier
    let goal: Int
    let value: Int
    let compact: Bool

    var body: some View {
        let state = StampTierState.of(tier, event: event, value: value)
        let chest: CGFloat = compact ? 62 : 80
        HStack(spacing: 12) {
            ZStack {
                SoftGlow().frame(width: chest * 1.7, height: chest * 1.7)
                if let art = StampRewardArt.art(tier.reward, grand: true, open: state == .claimed) {
                    KitImage(name: art)
                        .frame(width: chest, height: chest)
                        .shadow(color: .black.opacity(0.4), radius: 3, y: 3)
                } else {
                    PaintedGlyph(systemName: "gift.fill")
                        .font(.system(size: chest * 0.6, weight: .bold))
                        .foregroundColor(Theme.goldLight)
                }
            }
            .frame(width: chest + 8, height: chest + 4)
            VStack(alignment: .leading, spacing: compact ? 4 : 6) {
                HStack(spacing: 6) {
                    if let art = StampArt.name(for: tier.threshold) {
                        KitImage(name: art)
                            .frame(width: compact ? 24 : 28, height: compact ? 24 : 28)
                            .rotationEffect(.degrees(-10))
                    }
                    Text(L("board.grand_prize"))
                        .font(Theme.display(compact ? 19 : 22))
                        .foregroundColor(Theme.goldLight)
                        .shadow(color: .black.opacity(0.5), radius: 0, y: 1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                RewardRow(reward: tier.reward, iconSize: compact ? 22 : 26, textColor: .white)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, compact ? 8 : 12)
        .glossyTile(.purple, cornerRadius: 20, highlight: state != .claimed)
        .saturation(state == .claimed ? 0.4 : 1)
        .opacity(state == .claimed ? 0.75 : 1)
        .overlay(alignment: .topTrailing) { StampTierBadge(state: state).offset(x: 5, y: -5) }
    }
}
