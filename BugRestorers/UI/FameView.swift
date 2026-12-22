//
//  FameView.swift
//  UI
//
//  Museum Fame (MuseumFame.swift): the small level badge on the museum home (top-left of the hall title row)
//  and the compact sheet it opens: level plaque (art 310, the number on its cream centre), medal band (art 311:
//  bronze 1-9 ... diamond 40-49, "Museum of the Year" trophy at 50), progress bar, the next 3 rewards, claim button.
//

import SwiftUI

/// Fame level badge for the museum home. Opens `FameView` as a sheet (like the hall list).
struct FameBadge: View {
    @ObservedObject private var fame = MuseumFame.shared
    @ObservedObject private var museum = Museum.shared
    @State private var open = false

    private var ringProgress: CGFloat {
        let p = fame.levelProgress
        return CGFloat(min(1, max(0, Double(p.current) / Double(max(1, p.needed)))))
    }

    var body: some View {
        if museum.isUnlocked {
            Button {
                SoundEngine.shared.play(.click)
                Haptics.shared.tap()
                open = true
                Analytics.log(name: "fame_open", params: ["fame_level": fame.level])
                Analytics.screen("fame")
            } label: {
                ZStack {
                    // Progress to the next fame level as a ring around the plaque.
                    Circle()
                        .stroke(Color.black.opacity(0.45), lineWidth: 4)
                    Circle()
                        .trim(from: 0, to: ringProgress)
                        .stroke(Theme.goldLight, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    FamePlaque(size: 34, label: "\(fame.level)")
                }
                .frame(width: 40, height: 40)
                .overlay(alignment: .bottomTrailing) {
                    FameMedal(tier: fame.tier, size: 18).offset(x: 5, y: 5)
                }
                .overlay(alignment: .topTrailing) {
                    if fame.hasClaimable && HomeBadgeBudget.allows(.fame) { Badge(text: "!").offset(x: 6, y: -6) }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(LF("fame.badge_a11y", fame.level)))
            .sheet(isPresented: $open) { FameView().coversRewardFlight() }
        }
    }
}

/// Plaque art ("fame_plaque", art 310) with the level number on its empty cream centre; gold star fallback
/// (white number).
struct FamePlaque: View {
    var size: CGFloat
    var label: String? = nil

    var body: some View {
        let art = UIKitArt.has("fame_plaque")
        ZStack {
            if art {
                KitImage(name: "fame_plaque").frame(width: size, height: size)
            } else {
                KitStar(kind: .gold, size: size)
            }
            if let label {
                Text(label)
                    // Round 14: never under 12 pt on the small home badge (was 8.8 pt for "50+1").
                    .font(Theme.font(max(12, size * (label.count > 2 ? 0.26 : 0.36)), .heavy))
                    .monospacedDigit()
                    .foregroundColor(art ? Color(hex: "#5A2A12") : .white)
                    .shadow(color: art ? .white.opacity(0.6) : .black.opacity(0.6), radius: 0, x: 0, y: art ? 1 : 2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .allowsTightening(true)
                    .frame(width: size * 0.5)
                    // the cream circle sits a little above the ribbon
                    .offset(y: art ? -size * 0.03 : 0)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Medal of a fame band (fame_medal_<tier> / fame_trophy), SF-symbol fallback.
struct FameMedal: View {
    let tier: FameTier
    var size: CGFloat
    var dimmed = false
    /// Painted lock on a dimmed (not yet reached) medal.
    var showsLock = true

    var body: some View {
        Group {
            if UIKitArt.has(tier.art) {
                KitImage(name: tier.art)
            } else {
                Image(systemName: tier == .trophy ? "trophy.fill" : "medal.fill")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .foregroundColor(color)
            }
        }
        .frame(width: size, height: size)
        // Review round 12: locked medals were grey ghosts; now still in colour, softened, with a painted lock.
        .saturation(dimmed ? 0.55 : 1)
        .opacity(dimmed ? 0.6 : 1)
        .overlay(alignment: .bottomTrailing) {
            if dimmed, showsLock, let lock = ["ui_badge_lock", "ic_lock"].first(where: { UIKitArt.has($0) }) {
                KitImage(name: lock)
                    .frame(width: max(12, size * 0.42), height: max(12, size * 0.42))
                    .shadow(color: .black.opacity(0.35), radius: 1, y: 1)
                    .offset(x: size * 0.12, y: size * 0.08)
            }
        }
        .accessibilityLabel(Text(L(tier.titleKey)))
    }

    private var color: Color {
        switch tier {
        case .bronze: return Color(hex: "#B87333")
        case .silver: return Color(hex: "#B8C2CC")
        case .gold, .trophy: return Theme.gold
        case .platinum: return Color(hex: "#9FD3E0")
        case .diamond: return Color(hex: "#7FD8FF")
        }
    }
}

struct FameView: View {
    /// Closes the screen; nil (the badge's sheet) dismisses the sheet.
    var onClose: (() -> Void)? = nil
    @ObservedObject private var fame = MuseumFame.shared
    @Environment(\.dismiss) private var dismiss
    @State private var burst = 0
    @State private var claimed: RewardBundle?

    private func close() {
        SoundEngine.shared.play(.click)
        if let onClose { onClose() } else { dismiss() }
    }

    var body: some View {
        let progress = fame.levelProgress
        // Same layout as the other meta screens (Achievements, Settings): header with back button over
        // the museum background, content on cream panels. Fits without scrolling: the medal bands are a
        // horizontal track and the next rewards stand side by side.
        VStack(spacing: 10) {
            ScreenHeader(title: L("fame.title"), onBack: close)
            EvFitOrScroll {
                VStack(spacing: 12) {
                    VStack(spacing: 10) {
                        HStack(spacing: 12) {
                            FamePlaque(size: 96, label: fame.levelLabel)
                                .overlay(SparkBurst(trigger: burst, count: 18, color: Theme.goldLight, speed: 170))
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(Text(LF("fame.level", fame.level)))
                            VStack(alignment: .leading, spacing: 6) {
                                Text(LF("fame.level", fame.level))
                                    .font(Theme.heading(22))
                                    .foregroundColor(Theme.ink)
                                    .lineLimit(2)
                                    .minimumScaleFactor(0.8)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .accessibilityAddTraits(.isHeader)
                                HStack(spacing: 6) {
                                    FameMedal(tier: fame.tier, size: 30)
                                    Text(L(fame.tier.titleKey))
                                        .font(Theme.font(15, .heavy))
                                        .foregroundColor(Theme.inkSoft)
                                        .lineLimit(2)
                                        .minimumScaleFactor(0.8)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            Spacer(minLength: 0)
                        }

                        if fame.isMaxed {
                            Text(L("fame.max"))
                                .font(Theme.font(14, .bold))
                                .foregroundColor(Theme.inkSoft)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            KitProgressBar(value: Double(progress.current) / Double(max(1, progress.needed)), fill: .gold, height: 24,
                                           label: "\(progress.current) / \(progress.needed)")
                        }

                        tierRow

                        Text(L("fame.how"))
                            .font(Theme.font(12, .bold))
                            .foregroundColor(Theme.inkSoft)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity)
                    .creamPanel()

                    // Only the coming levels: reached-but-unclaimed ones are collected with Claim (they used to
                    // be listed here with a check mark and read as "already claimed").
                    let reachedLevel = fame.isMaxed ? MuseumFame.maxLevel + fame.prestige : fame.level
                    let next = Array(fame.nextRewards(3 + fame.claimableLevels.count + fame.claimablePrestige)
                        .filter { $0.level > reachedLevel }
                        .prefix(3))
                    if !next.isEmpty || claimed != nil {
                        VStack(spacing: 8) {
                            if !next.isEmpty {
                                Text(L("fame.next_rewards"))
                                    .font(Theme.heading(17))
                                    .foregroundColor(Theme.ink)
                                    .lineLimit(2)
                                    .minimumScaleFactor(0.8)
                                    .multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                                HStack(spacing: 6) {
                                    ForEach(next) { item in rewardTile(item) }
                                }
                                .fixedSize(horizontal: false, vertical: true)
                            }
                            if let claimed {
                                RewardRow(reward: claimed, iconSize: 26)
                                    .frame(maxWidth: .infinity)
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .creamPanel()
                    }

                    // Shown only when something is claimable (no dead grey button), with what it gives above it
                    // (review round 12: a big "Claim" with nothing next to it read as a mistake).
                    if fame.hasClaimable {
                        let ready = Array(fame.claimableLevels.suffix(3))
                        if !ready.isEmpty {
                            VStack(spacing: 8) {
                                Text(L("fame.ready_rewards"))
                                    .font(Theme.heading(17))
                                    .foregroundColor(Theme.ink)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                                HStack(spacing: 6) {
                                    ForEach(ready, id: \.self) { l in
                                        CompactRewardTile(caption: LF("fame.level", l), reward: fame.levelReward(l),
                                                          highlighted: true)
                                    }
                                }
                                .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity)
                            .creamPanel()
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            // Round 14: the Claim button is pinned under the scroll, so on iPhone SE (where the panels do
            // not fit one screen) it is visible without scrolling.
            if fame.hasClaimable {
                PrimaryButton(claimTitle, art: "ui_chest_gold", kind: .green, fullWidth: true) {
                    guard fame.hasClaimable else { Haptics.shared.warning(); return }
                    let r = fame.claimAll()
                    Haptics.shared.success()
                    SoundEngine.shared.play(.sparkle)
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { claimed = r }
                    burst += 1
                }
                .juicePulse(true, amount: 0.03)
                .padding(.horizontal, 28)
                .padding(.bottom, 10)
            }
        }
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .museumBackground("bg_today")
        .presentationDetents([.large])
        .onAppear { Analytics.screen("fame") }
    }

    /// "Claim: level 8" for one waiting level, plain "Claim" for several or a prestige pack.
    private var claimTitle: String {
        let levels = fame.claimableLevels
        if levels.count == 1, fame.claimablePrestige == 0, let l = levels.first { return LF("fame.claim_level", l) }
        return L("fame.claim")
    }

    /// One coming fame level: a compact painted tile, the level on top, big reward art under it
    /// (all amounts in one size, HUD number format, never cut to "5…").
    private func rewardTile(_ item: FameRewardStep) -> some View {
        CompactRewardTile(caption: LF("fame.level", item.level), reward: item.reward,
                          highlighted: item.level == fame.level + 1)
    }

    /// Medal track: the six bands left to right on a gold rail, reached ones in colour, the current one bigger
    /// and glowing; the band's first level under each medal; the next medal named under the track.
    private var tierRow: some View {
        let tier = fame.tier
        let all = FameTier.allCases
        let currentIndex = all.firstIndex(of: tier) ?? 0
        return VStack(spacing: 4) {
            ZStack {
                GeometryReader { geo in
                    let step = geo.size.width / CGFloat(all.count)
                    let reachedW = step * (CGFloat(currentIndex) + 0.5)
                    Capsule().fill(Color(hex: "#E3D3B2"))
                        .overlay(Capsule().strokeBorder(Color.black.opacity(0.08), lineWidth: 1))
                        .frame(width: geo.size.width - step, height: 8)
                        .position(x: geo.size.width / 2, y: geo.size.height / 2)
                    Capsule().fill(Theme.goldFrameGradient)
                        .frame(width: max(0, reachedW - step / 2), height: 8)
                        .position(x: step / 2 + max(0, reachedW - step / 2) / 2, y: geo.size.height / 2)
                }
                HStack(spacing: 0) {
                    ForEach(FameTier.allCases, id: \.self) { t in
                        let current = t == tier
                        let reached = fame.level >= t.firstLevel
                        FameMedal(tier: t, size: current ? 46 : 32, dimmed: !reached)
                            // Opaque socket under every medal: the rail runs BETWEEN medals, never through them
                            // (Igor: the grey line crossed the dimmed medals).
                            .background(
                                Circle()
                                    .fill(Color(hex: "#F7EEDC"))
                                    .overlay(Circle().strokeBorder(reached ? Theme.gold : Color.black.opacity(0.15), lineWidth: 2))
                                    .frame(width: (current ? 46 : 32) + 12, height: (current ? 46 : 32) + 12)
                            )
                            .background(
                                Circle().fill(Theme.goldLight).opacity(current ? 0.7 : 0).blur(radius: 8).scaleEffect(1.5)
                            )
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .frame(height: 62)
            HStack(spacing: 0) {
                ForEach(FameTier.allCases, id: \.self) { t in
                    Text("\(t.firstLevel)")
                        .font(Theme.display(12))
                        .foregroundColor(t == tier ? Theme.accentDark : Theme.inkSoft)
                        .monospacedDigit()
                        .frame(maxWidth: .infinity)
                }
            }
            if let next = tier.next {
                Text(LF("fame.next_tier", L(next.titleKey), next.firstLevel))
                    .font(Theme.font(12, .bold))
                    .foregroundColor(Theme.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
