//
//  MinigameParts.swift
//  UI
//
//  Shared one-screen pieces of the live-event mini-games (dice board, dig, merge workshop, mosaic):
//  a HUD row (dark progress pill, "?" help medallion, token counter with a "+" to buy a pack), a compact
//  reward track of painted chests (5 per page, tap a chest for its reward, "Claim" when rewards are held)
//  and the popups those open (help, token pack, chest reward). Every image falls back to a drawn shape.
//

import SwiftUI

/// Popup opened over a mini-game screen.
enum MinigamePopup: Equatable {
    case help
    case buy
    case tier(EventTier)
}

/// Title of an event screen (same as EventHeader).
@MainActor
func minigameTitle(_ event: LiveEventDef) -> String {
    let kind = event.kind ?? .race
    return event.theme == nil ? kind.title : event.displayTitle
}

// MARK: - HUD

/// Dark capsule with a gold rim: lap / floor / points counter that reads on any backdrop.
struct MinigamePill: View {
    let text: String
    var art: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let art, UIKitArt.has(art) {
                KitImage(name: art).frame(width: 26, height: 26)
            }
            Text(text)
                .font(Theme.display(18))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.6), radius: 1, y: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .allowsTightening(true)
                .monospacedDigit()
        }
        .padding(.horizontal, 12)
        // Fills its HUD slot: the capsule keeps one width while "Lap 9/10" -> "Lap 10/10" or "All done!" changes.
        .frame(maxWidth: .infinity)
        .frame(height: 36)
        .background(Capsule().fill(LinearGradient(colors: [Color.black.opacity(0.72), Color.black.opacity(0.55)],
                                                  startPoint: .top, endPoint: .bottom)))
        .overlay(Capsule().strokeBorder(Theme.goldFrameGradient, lineWidth: 2))
    }
}

/// Round gold medallion with a glyph drawn in the display font ("?", arrows): painted ui_round_gold, drawn fallback.
struct MinigameRoundButton: View {
    let glyph: String
    var size: CGFloat = 36
    var flipped = false
    let action: () -> Void

    var body: some View {
        Button {
            SoundEngine.shared.play(.click)
            Haptics.shared.tap()
            action()
        } label: {
            ZStack {
                if UIKitArt.has("ui_round_gold") {
                    KitImage(name: "ui_round_gold")
                } else {
                    Circle().fill(Theme.goldGradient)
                        .overlay(Circle().strokeBorder(Theme.goldDark, lineWidth: 2))
                }
                Text(glyph)
                    .font(Theme.display(size * 0.55))
                    .foregroundColor(Theme.ink)
                    .scaleEffect(x: flipped ? -1 : 1, y: 1)
                    .offset(y: -size * 0.03)
            }
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.35), radius: 2, y: 2)
        }
        .buttonStyle(.plain)
    }
}

/// Event token counter: big token art over a dark plate, the count, and a green "+" when a pack can be bought.
/// Bounces and sparkles when the count goes up.
struct MinigameTokenChip: View {
    let event: LiveEventDef
    var canBuy: Bool
    var a11y: String? = nil
    var onBuy: () -> Void
    @ObservedObject private var events = LiveEvents.shared
    @State private var bounce = 0
    @State private var burst = 0

    var body: some View {
        let count = events.eventTokenCount(event)
        Button {
            if canBuy { onBuy() } else { Haptics.shared.selection() }
        } label: {
            HStack(spacing: 6) {
                Text("\(count)")
                    .font(Theme.display(20))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.6), radius: 1, y: 1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .monospacedDigit()
                    // Fixed slot: 9 -> 10 -> 100 shrinks the digits instead of widening the chip.
                    .frame(width: 40)
                // The "+" is always in place (greyed when there is nothing to buy), so the chip keeps one width.
                ZStack {
                    Circle().fill(LinearGradient(colors: [Color(hex: "#8EE05A"), Theme.green],
                                                 startPoint: .top, endPoint: .bottom))
                    Circle().strokeBorder(Color.white.opacity(0.7), lineWidth: 1.5)
                    Text("+")
                        .font(Theme.display(19))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.35), radius: 0.5, y: 1)
                        .offset(y: -1)
                }
                .frame(width: 26, height: 26)
                .saturation(canBuy ? 1 : 0)
                .opacity(canBuy ? 1 : 0.45)
            }
            .padding(.leading, 40)
            .padding(.trailing, 5)
            .frame(height: 36)
            .background(Capsule().fill(LinearGradient(colors: [Color.black.opacity(0.72), Color.black.opacity(0.55)],
                                                      startPoint: .top, endPoint: .bottom)))
            .overlay(Capsule().strokeBorder(Theme.goldFrameGradient, lineWidth: 2))
            .overlay(alignment: .leading) {
                EventTokenIcon(size: 44, event: event)
                    .shadow(color: .black.opacity(0.4), radius: 2, y: 2)
                    .modifier(PopBounce(trigger: bounce))
                    .offset(x: -6)
            }
            .overlay(alignment: .leading) {
                SparkBurst(trigger: burst, count: 14, color: Theme.goldLight, speed: 120)
                    .frame(width: 44, height: 44)
                    .offset(x: -6)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(a11y ?? "\(count)"))
        .onChange(of: count) { [count] new in
            guard new > count else { return }
            bounce += 1
            burst += 1
        }
    }
}

/// Top row of a mini-game: the progress pill on the left, help and tokens on the right.
struct MinigameHUD<Leading: View>: View {
    let event: LiveEventDef
    var showTokens = true
    var canBuy: Bool
    var tokenA11y: String? = nil
    @Binding var popup: MinigamePopup?
    @ViewBuilder var leading: () -> Leading

    var body: some View {
        HStack(spacing: 8) {
            leading()
            Spacer(minLength: 4)
            MinigameRoundButton(glyph: "?", size: 36) { popup = .help }
                .accessibilityLabel(Text("?"))
            if showTokens {
                MinigameTokenChip(event: event, canBuy: canBuy, a11y: tokenA11y) { popup = .buy }
            }
        }
        .frame(height: 44)
    }
}

// MARK: - Reward track

/// Painted chest of a reward tier: wood for small rewards, silver for packs / gems, gold for the grand prize.
struct MinigameChest: View {
    enum Look { case locked, ready, open }
    let tier: EventTier
    let isLast: Bool
    let look: Look
    var size: CGFloat = 40

    private var base: String {
        if isLast { return "ui_chest_gold" }
        if tier.reward.packs.values.reduce(0, +) > 0 || tier.reward.gems > 0 { return "ui_chest_silver" }
        return "ui_chest_wood"
    }

    var body: some View {
        let name = look == .open ? base + "_open" : base
        ZStack {
            if look == .ready {
                Circle()
                    .fill(RadialGradient(colors: [Theme.goldLight.opacity(0.85), Theme.goldLight.opacity(0)],
                                         center: .center, startRadius: 2, endRadius: size * 0.7))
                    .frame(width: size * 1.4, height: size * 1.4)
            }
            if UIKitArt.has(name) {
                KitImage(name: name)
            } else if UIKitArt.has("ui_gift") {
                KitImage(name: look == .open && UIKitArt.has("ui_gift_open") ? "ui_gift_open" : "ui_gift")
            } else {
                RoundedRectangle(cornerRadius: size * 0.18)
                    .fill(isLast ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.accentDark))
                    .overlay(RoundedRectangle(cornerRadius: size * 0.18).strokeBorder(Theme.goldDark, lineWidth: 2))
                    .padding(size * 0.12)
            }
        }
        .frame(width: size, height: size)
        .saturation(look == .locked ? 0.7 : 1)
        .brightness(look == .locked ? -0.08 : 0)
        .juicePulse(look == .ready, amount: 0.08)
    }
}

/// Reward track: up to 5 chests per page on a progress bar, arrows to page, "Claim" when rewards are held.
struct MinigameRewardTrack: View {
    let event: LiveEventDef
    @Binding var popup: MinigamePopup?
    /// Bumped by the screen when the progress grows (board lap): the track bounces and its rim flashes gold.
    var pulse: Int = 0
    @ObservedObject private var events = LiveEvents.shared
    @State private var page: Int? = nil
    @State private var claimBurst = 0
    @State private var pulseGlow: Double = 0
    @State private var pulseScale: CGFloat = 1
    static let perPage = 5

    var body: some View {
        let tiers = events.tiers(for: event).filter { $0.track == "main" }
        let value = events.progressValue(for: event)
        let p = events.progress(for: event)
        let claimable = events.claimableTiers(for: event)
        let pages = max(1, (tiers.count + Self.perPage - 1) / Self.perPage)
        let next = tiers.firstIndex { value < $0.threshold } ?? max(0, tiers.count - 1)
        let current = min(pages - 1, max(0, page ?? next / Self.perPage))
        let lo = min(tiers.count, current * Self.perPage)
        let window = Array(tiers[lo..<min(tiers.count, lo + Self.perPage)])
        let prev = lo > 0 ? tiers[lo - 1].threshold : 0
        HStack(spacing: 6) {
            // Round 11: no dimmed arrow on the first / last page (it read as an empty grey placeholder circle);
            // an arrow is shown only when there is a page to go to.
            if pages > 1 && current > 0 {
                MinigameRoundButton(glyph: "‹", size: 28) { page = max(0, current - 1) }
            }
            GeometryReader { geo in
                let n = max(1, window.count)
                let c = min(geo.size.height * 0.74, geo.size.width / CGFloat(n) * 0.92)
                let barW = max(1, geo.size.width - c / 2)
                ZStack(alignment: .topLeading) {
                    ProgressBar(value: fill(window, prev: prev, value: value), height: 12, tint: Theme.green)
                        .frame(width: barW, height: 12)
                        .position(x: barW / 2, y: c * 0.62)
                    ForEach(Array(window.enumerated()), id: \.element.id) { i, tier in
                        let reached = value >= tier.threshold
                        let held = p.pendingTiers.contains(tier.id) && !p.claimedTiers.contains(tier.id)
                        let look: MinigameChest.Look = held ? .ready : (reached ? .open : .locked)
                        let x = max(c / 2, barW * CGFloat(i + 1) / CGFloat(n))
                        Button {
                            SoundEngine.shared.play(.click)
                            Haptics.shared.selection()
                            popup = .tier(tier)
                        } label: {
                            VStack(spacing: 0) {
                                MinigameChest(tier: tier, isLast: tier.id == tiers.last?.id, look: look, size: c)
                                    // Round 11: every chest shows what is inside (its best item) on its corner;
                                    // tap opens the full list.
                                    .overlay(alignment: .bottomTrailing) {
                                        if look != .open, let item = PassPrizeBanner.highlight(tier.reward) {
                                            RewardIcon(item: item, size: max(16, c * 0.42))
                                                .shadow(color: .black.opacity(0.6), radius: 1, y: 1)
                                                .offset(x: c * 0.12, y: c * 0.04)
                                                .allowsHitTesting(false)
                                        }
                                    }
                                Text("\(tier.threshold)")
                                    .font(Theme.display(12))
                                    .foregroundColor(reached ? Theme.goldLight : .white)
                                    .shadow(color: .black.opacity(0.8), radius: 1, y: 1)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                    .fixedSize()
                            }
                        }
                        .buttonStyle(.plain)
                        .position(x: x, y: geo.size.height / 2)
                    }
                }
            }
            if pages > 1 && current < pages - 1 {
                MinigameRoundButton(glyph: "›", size: 28) { page = min(pages - 1, current + 1) }
            }
            if !claimable.isEmpty {
                PrimaryButton(L("common.claim"), art: "ui_gift", kind: .green, fontSize: 15) {
                    let r = events.claimPending(event)
                    if !r.isEmpty {
                        claimBurst += 1
                        SoundEngine.shared.play(.coin)
                        Haptics.shared.success()
                        AppRouter.shared.showToast(L("common.reward_received"))
                        if r.packs.values.reduce(0, +) > 0 { AppRouter.shared.push(.packOpen) }
                    }
                }
                .fixedSize()
                .juicePulse(true, amount: 0.05)
                .overlay(SparkBurst(trigger: claimBurst, count: 24, color: Theme.goldLight, speed: 170, confetti: true))
            }
        }
        .frame(height: 64)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: "#3B2A1E").opacity(0.92), Color(hex: "#1E140D").opacity(0.92)],
                                         startPoint: .top, endPoint: .bottom))
                WinterRewardPanelBackground(event: event, cornerRadius: 18)
            }
            // The winter panel art is aspect-filled and only visually clipped: its overflow must not steal taps
            // from the views around the track (device: the board's Roll button only reacted on its icon).
            .allowsHitTesting(false)
        )
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.goldFrameGradient, lineWidth: 2))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Theme.goldLight, lineWidth: 4)
                .shadow(color: Theme.goldLight, radius: 8)
                .opacity(pulseGlow)
                .allowsHitTesting(false)
        )
        .shadow(color: .black.opacity(0.35), radius: 5, y: 3)
        .scaleEffect(pulseScale)
        .onChange(of: pulse) { _ in
            guard !SnapshotMode.isActive else { return }
            pulseGlow = 1
            withAnimation(.easeOut(duration: 0.9)) { pulseGlow = 0 }
            withAnimation(.spring(response: 0.18, dampingFraction: 0.45)) { pulseScale = 1.05 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { pulseScale = 1 }
            }
        }
    }

    /// Bar fill so that chest i sits exactly at the point its threshold is reached.
    private func fill(_ window: [EventTier], prev: Int, value: Int) -> Double {
        let n = window.count
        guard n > 0 else { return 0 }
        var k = 0
        var lower = prev
        for t in window {
            if value >= t.threshold { k += 1; lower = t.threshold } else { break }
        }
        if k >= n { return 1 }
        let upper = window[k].threshold
        let part = upper > lower ? Double(value - lower) / Double(upper - lower) : 0
        return (Double(k) + max(0, min(1, part))) / Double(n)
    }
}

// MARK: - Popups

/// Help / token pack / chest popups over a mini-game screen.
@MainActor
struct MinigamePopups<Grand: View>: ViewModifier {
    let event: LiveEventDef
    @Binding var popup: MinigamePopup?
    let howKey: String
    var buyTitle: String = ""
    var canBuy: Bool = false
    var shopSource: String = "event_gems"
    let tierTitle: (EventTier) -> String
    /// Extra content under the grand prize (the event skin and its hint).
    @ViewBuilder var grand: () -> Grand
    @ObservedObject private var events = LiveEvents.shared
    @ObservedObject private var storeService = StoreService.shared

    /// Board only: the App Store bag of rolls (IAP board_rolls) under the gem pack.
    private var bagOnSale: Bool { event.kind == .board && storeService.isOnSale(.boardRolls) }

    func body(content: Content) -> some View {
        content
            .overlay {
                if let shown = popup {
                    popupView(shown)
                        .transition(.opacity.combined(with: .scale(scale: 0.92)))
                        .zIndex(20)
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: popup)
    }

    @ViewBuilder private func popupView(_ shown: MinigamePopup) -> some View {
        switch shown {
        case .help:
            Popup(title: minigameTitle(event), onClose: close) {
                VStack(spacing: 14) {
                    if EventArt.tokenName(event) != nil {
                        EventTokenIcon(size: 72, event: event, amount: 3)
                            .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
                    }
                    Text(L(howKey))
                        .font(Theme.font(16, .bold))
                        .foregroundColor(Theme.ink)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    PrimaryButton(L("common.ok"), kind: .green, fullWidth: true, action: close)
                }
                .padding(.horizontal, 6)
                .padding(.bottom, 6)
            }
        case .buy:
            Popup(title: buyTitle, onClose: close) {
                VStack(spacing: 14) {
                    ZStack {
                        if UIKitArt.has("ui_sunburst") {
                            SoftGlow().frame(width: 170, height: 170).opacity(0.8)
                        }
                        EventTokenIcon(size: 110, event: event,
                                       amount: EventArt.packTokenAmount(events.tokenPackSize(event)))
                            .shadow(color: .black.opacity(0.35), radius: 4, y: 3)
                    }
                    .frame(height: 140)
                    if canBuy && events.tokenPacksLeft(event) > 0 {
                        GemPriceButton(price: events.tokenPackGems(event), kind: .green, fontSize: 18, fullWidth: true,
                                       title: buyTitle,
                                       leadingArt: EventArt.tokenName(event, amount: EventArt.packTokenAmount(events.tokenPackSize(event)))) {
                            let ok = events.buyTokenPack(event)
                            if ok { close() }
                            return ok
                        } onShort: {
                            close()
                            AppRouter.shared.openShop(source: shopSource)
                        }
                    }
                    if bagOnSale {
                        bagOffer
                    }
                }
                .padding(.horizontal, 6)
                .padding(.bottom, 6)
            }
        case .tier(let tier):
            let tiers = events.tiers(for: event).filter { $0.track == "main" }
            let isLast = tier.id == tiers.last?.id
            let reached = events.progressValue(for: event) >= tier.threshold
            Popup(title: isLast ? L("board.grand_prize") : tierTitle(tier), onClose: close) {
                VStack(spacing: 12) {
                    MinigameChest(tier: tier, isLast: isLast, look: reached ? .open : .locked, size: 96)
                    RewardRow(reward: tier.reward, iconSize: 30)
                    if isLast { grand() }
                    PrimaryButton(L("common.ok"), kind: .green, fullWidth: true, action: close)
                }
                .padding(.horizontal, 6)
                .padding(.bottom, 6)
            }
        }
    }

    private func close() { popup = nil }

    /// «Мешок бросков»: 100 rolls for money, a better rate than the gem packs (ProductID.boardRollsAmount).
    private var bagOffer: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                RewardRow(reward: ProductID.boardRolls.contents, iconSize: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("product.board_rolls"))
                        .font(Theme.heading(17))
                        .foregroundColor(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(L("board.bag_value"))
                        .font(Theme.font(13, .bold))
                        .foregroundColor(Theme.greenDark)
                        .lineLimit(2)
                        .minimumScaleFactor(0.93)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            BuyButton(product: .boardRolls, placement: "board_event",
                      title: LF("board.buy", ProductID.boardRollsAmount), onSuccess: close)
        }
        .padding(10)
        .glossyTile(.cream)
    }
}

extension View {
    func minigamePopups<Grand: View>(event: LiveEventDef, popup: Binding<MinigamePopup?>, howKey: String,
                                     buyTitle: String = "", canBuy: Bool = false, shopSource: String = "event_gems",
                                     tierTitle: @escaping (EventTier) -> String,
                                     @ViewBuilder grand: @escaping () -> Grand) -> some View {
        modifier(MinigamePopups(event: event, popup: popup, howKey: howKey, buyTitle: buyTitle, canBuy: canBuy,
                                shopSource: shopSource, tierTitle: tierTitle, grand: grand))
    }
}

/// Grand-prize skin (master pose) with its hint under the gold chest.
struct MinigameGrandSkin: View {
    let skin: String
    var hint: String? = nil

    var body: some View {
        VStack(spacing: 6) {
            if BugSprites.has(skin), let img = BugSprites.image(skin, pose: "master") {
                img.resizable().aspectRatio(contentMode: .fit).frame(height: 84)
            }
            if let hint {
                Text(hint)
                    .font(Theme.font(14, .bold))
                    .foregroundColor(Theme.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
