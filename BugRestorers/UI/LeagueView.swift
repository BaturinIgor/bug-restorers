//
//  LeagueView.swift
//  UI
//
//  The weekly league on the Rating tab (GameCore/LeagueModel.swift): never empty, with or without Game Center.
//  No scroll: a header (league emblem, the 5-step league ladder, the countdown, a chest button for the rewards),
//  the top 3 on the podium, then ranks 4-30 as a paged list that opens on the player's page, with green
//  "promotion" / red "relegation" lines at the zone borders and zone-tinted rows; a big Play button below.
//  `LeagueResultPopup` shows a settled week once (place, up / stay / down, chest reward, Claim).
//

import SwiftUI

// MARK: - Art

enum LeagueArt {
    /// Painted league emblem: `league_<id>` when the art exists, else the Fame medal of the same metal
    /// (ruby = the platinum medal tinted red).
    static func emblemName(_ tier: Int) -> String {
        let id = League.tierId(tier)
        if UIKitArt.has("league_\(id)") { return "league_\(id)" }
        switch id {
        case "bronze": return "fame_medal_bronze"
        case "silver": return "fame_medal_silver"
        case "gold": return "fame_medal_gold"
        case "ruby": return "fame_medal_platinum"
        default: return "fame_medal_diamond"
        }
    }

    /// The ruby fallback is tinted; everything else is drawn as painted.
    static func tint(_ tier: Int) -> Color? {
        League.tierId(tier) == "ruby" && !UIKitArt.has("league_ruby") ? Color(hex: "#FF6F86") : nil
    }

    static func color(_ tier: Int) -> Color {
        switch League.tierId(tier) {
        case "bronze": return Color(hex: "#C47F43")
        case "silver": return Color(hex: "#9AA6B2")
        case "gold": return Color(hex: "#E0A82E")
        case "ruby": return Color(hex: "#C8283F")
        default: return Color(hex: "#4FB6E8")
        }
    }

    static func name(_ tier: Int) -> String { L("league.tier.\(League.tierId(tier))") }
}

struct LeagueEmblem: View {
    let tier: Int
    var size: CGFloat = 56
    var dimmed = false

    var body: some View {
        let art = LeagueArt.emblemName(tier)
        Group {
            if UIKitArt.has(art) {
                if let t = LeagueArt.tint(tier) {
                    KitImage(name: art).colorMultiply(t)
                } else {
                    KitImage(name: art)
                }
            } else {
                Circle().fill(LeagueArt.color(tier))
                    .overlay(Circle().strokeBorder(Theme.goldLight, lineWidth: size * 0.06))
            }
        }
        .frame(width: size, height: size)
        .saturation(dimmed ? 0 : 1)
        .opacity(dimmed ? 0.45 : 1)
        .shadow(color: .black.opacity(dimmed ? 0 : 0.35), radius: 2, y: 1.5)
        .accessibilityLabel(LeagueArt.name(tier))
    }
}

/// Up / down zone marker: painted `league_up` / `league_down` when present, else a small drawn triangle.
struct LeagueZoneArrow: View {
    let up: Bool
    var size: CGFloat = 14

    var body: some View {
        let art = up ? "league_up" : "league_down"
        if UIKitArt.has(art) {
            KitImage(name: art).frame(width: size, height: size)
        } else {
            LeagueTriangle()
                .fill(up ? Theme.green : Theme.red)
                .overlay(LeagueTriangle().stroke(up ? Theme.greenDark : Theme.redDark, lineWidth: 1.2))
                .rotationEffect(.degrees(up ? 0 : 180))
                .frame(width: size, height: size * 0.8)
        }
    }
}

struct LeagueTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

// MARK: - League screen

struct LeagueView: View {
    @ObservedObject private var league = League.shared
    @State private var page = 0
    @State private var listHeight: CGFloat = 0
    @State private var showRewards = false
    @State private var openedOnPlayer = false

    private let rowHeight: CGFloat = 40
    private let dividerHeight: CGFloat = 20
    private let gap: CGFloat = 5

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            let list = league.standings(at: ctx.date)
            panel(list, now: ctx.date)
        }
        .padding(.top, 34)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .kitPanel(.popup)
        .overlay(alignment: .top) { KitRibbon(title: LeagueArt.name(league.tier)).offset(y: -24) }
        .overlay {
            if showRewards {
                LeagueRewardsPopup(onClose: { showRewards = false })
                    .transition(.opacity)
            }
        }
        .onAppear {
            league.ensureWeek()
            Analytics.screen("rating_league")
        }
    }

    private func panel(_ list: [LeagueEntry], now: Date) -> some View {
        let top = list.filter { $0.place <= 3 }
        let rest = list.filter { $0.place > 3 }
        let pages = paginate(rest)
        let p = min(page, max(0, pages.count - 1))
        return VStack(spacing: 8) {
            header(now: now)
            EvPodium(count: min(3, top.count)) { place in
                if let e = top.first(where: { $0.place == place }) {
                    EvPodiumSlot(place: place, name: e.isPlayer ? L("lb.you") : e.name, score: CoinLabel.format(e.score),
                                 highlighted: e.isPlayer, scoreArt: "ui_star_gold") {
                        ProceduralAvatar(params: e.avatar, size: place == 1 ? 54 : 44)
                    }
                }
            }
            .modifier(LBPodiumBackdrop())
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(GeometryReader { g in
                    Color.clear
                        .onAppear { listHeight = g.size.height }
                        .onChange(of: g.size.height) { listHeight = $0 }
                })
                .overlay(alignment: .top) {
                    VStack(spacing: gap) {
                        if pages.indices.contains(p) {
                            ForEach(pages[p]) { item in itemView(item) }
                        }
                    }
                    .id(p)
                    .transition(.opacity)
                }
                .clipped()
                .contentShape(Rectangle())
                .evPagerSwipe(page: $page, count: pages.count)
            EvPagerBar(page: $page, count: pages.count, onLight: true)
            PrimaryButton(L("common.play"), systemImage: "play.fill", art: "ic_play", kind: .green, fullWidth: true,
                          fontSize: 20, action: play)
        }
        .onChange(of: listHeight) { _ in openOnPlayer(pages: paginate(rest), force: true) }
        .onAppear { openOnPlayer(pages: pages, force: false) }
    }

    // MARK: Header

    private func header(now: Date) -> some View {
        HStack(spacing: 10) {
            LeagueEmblem(tier: league.tier, size: 52)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    ForEach(0..<League.tierIds.count, id: \.self) { t in
                        LeagueEmblem(tier: t, size: t == league.tier ? 24 : 18, dimmed: t > league.tier)
                    }
                }
                HStack(spacing: 4) {
                    Text(L("events.ends_in"))
                        .font(Theme.font(12, .bold))
                        .foregroundColor(Theme.inkSoft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(TimeFormat.short(max(0, Int(league.currentWeekEnd.timeIntervalSince(now)))))
                        .font(Theme.display(14))
                        .foregroundColor(Theme.accentDark)
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            Spacer(minLength: 4)
            Button {
                SoundEngine.shared.play(.click)
                Haptics.shared.selection()
                withAnimation(.easeOut(duration: 0.2)) { showRewards = true }
            } label: {
                ZStack {
                    if UIKitArt.has("ui_chest_gold") {
                        KitImage(name: "ui_chest_gold").frame(width: 48, height: 42)
                    } else {
                        SymbolArt("gift.fill", art: "it_icon_gift", size: 30, color: Theme.accent)
                    }
                }
                .frame(width: 52, height: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .juicePulse(true, amount: 0.04, period: 1.5)
            .accessibilityLabel(L("league.rewards"))
        }
        .padding(.horizontal, 4)
    }

    // MARK: Paged list (ranks 4...30 with zone lines)

    private enum Item: Identifiable {
        case row(LeagueEntry)
        case line(up: Bool)

        var id: String {
            switch self {
            case .row(let e): return e.id
            case .line(let up): return up ? "line_up" : "line_down"
            }
        }
    }

    /// Ranks 4...N with a green line after the last promoted place and a red line before the first relegated one.
    private func items(_ rest: [LeagueEntry]) -> [Item] {
        let t = league.tierConfig
        let n = rest.count + 3
        var out: [Item] = []
        for e in rest {
            if t.demote > 0 && e.place == n - t.demote + 1 { out.append(.line(up: false)) }
            out.append(.row(e))
            if t.promote >= 4 && e.place == t.promote && e.place < n { out.append(.line(up: true)) }
        }
        return out
    }

    /// Greedy pages that fill the measured list height (rows 40 pt, lines 20 pt, 5 pt apart).
    private func paginate(_ rest: [LeagueEntry]) -> [[Item]] {
        let all = items(rest)
        let room = max(rowHeight * 2 + gap, listHeight)
        var pages: [[Item]] = []
        var cur: [Item] = []
        var used: CGFloat = 0
        for item in all {
            let h: CGFloat
            if case .line = item { h = dividerHeight } else { h = rowHeight }
            let need = (cur.isEmpty ? 0 : gap) + h
            if !cur.isEmpty && used + need > room {
                pages.append(cur)
                cur = []
                used = 0
            }
            used += cur.isEmpty ? h : need
            cur.append(item)
        }
        if !cur.isEmpty { pages.append(cur) }
        // A page never starts with a zone line when the next row is there: keeps the line with its zone.
        return pages.isEmpty ? [[]] : pages
    }

    private func openOnPlayer(pages: [[Item]], force: Bool) {
        guard force || !openedOnPlayer else { return }
        openedOnPlayer = true
        let idx = pages.firstIndex { pg in
            pg.contains { if case .row(let e) = $0 { return e.isPlayer } else { return false } }
        }
        page = idx ?? 0
    }

    @ViewBuilder
    private func itemView(_ item: Item) -> some View {
        switch item {
        case .row(let e): row(e)
        case .line(let up): zoneLine(up: up)
        }
    }

    private func zoneLine(up: Bool) -> some View {
        let c = up ? Theme.greenDark : Theme.redDark
        return HStack(spacing: 6) {
            Capsule().fill(c.opacity(0.55)).frame(height: 2)
            LeagueZoneArrow(up: up, size: 12)
            Text(L(up ? "league.zone_up" : "league.zone_down"))
                .font(Theme.font(12, .heavy))
                .foregroundColor(c)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
            LeagueZoneArrow(up: up, size: 12)
            Capsule().fill(c.opacity(0.55)).frame(height: 2)
        }
        .frame(height: dividerHeight)
        .accessibilityElement(children: .combine)
    }

    private func row(_ e: LeagueEntry) -> some View {
        let zoneColor: Color? = e.zone == .promote ? Theme.green : (e.zone == .demote ? Theme.red : nil)
        return HStack(spacing: 8) {
            ZStack {
                if let zoneColor {
                    Circle().fill(zoneColor.opacity(0.22))
                }
                Text("\(e.place)")
                    .font(Theme.font(14, .heavy))
                    .foregroundColor(e.isPlayer ? Theme.ink : Theme.inkSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: 30, height: 30)
            ProceduralAvatar(params: e.avatar, size: 30)
            Text(e.isPlayer ? L("lb.you") : e.name)
                .font(Theme.font(15, e.isPlayer ? .heavy : .bold))
                .foregroundColor(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 4)
            if e.zone != .stay {
                LeagueZoneArrow(up: e.zone == .promote, size: 12)
            }
            Text(CoinLabel.format(e.score))
                .font(Theme.display(16))
                .foregroundColor(Theme.accentDark)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
            SymbolArt("star.fill", art: "ui_star_gold", size: 14, color: Theme.gold)
        }
        .padding(.horizontal, 8)
        .frame(height: rowHeight)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(e.isPlayer ? AnyShapeStyle(LinearGradient(colors: [Theme.goldLight, Theme.gold], startPoint: .leading, endPoint: .trailing))
                      : AnyShapeStyle(Theme.cream))
        )
        .overlay(alignment: .leading) {
            if let zoneColor, !e.isPlayer {
                Capsule().fill(zoneColor).frame(width: 4).padding(.vertical, 6).padding(.leading, 2)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(e.isPlayer ? Theme.accent : Theme.goldDark.opacity(0.25), lineWidth: e.isPlayer ? 2 : 1))
        .shadow(color: e.isPlayer ? Theme.goldLight.opacity(0.7) : .clear, radius: 6)
        .accessibilityElement(children: .combine)
    }

    /// "Play": the next campaign level (same as the race / Game Center Play buttons).
    private func play() {
        AppRouter.shared.homeTab = .map
        AppRouter.shared.requestLevel(.campaign(min(Economy.shared.maxLevel, max(1, LevelStore.shared.count))))
    }
}

// MARK: - Rewards popup

/// The league's chests (places 1-3 and the promotion zone), its rules and the ladder of leagues.
struct LeagueRewardsPopup: View {
    let onClose: () -> Void
    @ObservedObject private var league = League.shared

    var body: some View {
        let t = league.tierConfig
        Popup(title: L("league.rewards"), onClose: onClose) {
            VStack(spacing: 10) {
                HStack(spacing: 6) {
                    ForEach(0..<League.tierIds.count, id: \.self) { i in
                        LeagueEmblem(tier: i, size: i == league.tier ? 44 : 32, dimmed: i > league.tier)
                    }
                }
                Text(LeagueArt.name(league.tier))
                    .font(Theme.heading(19))
                    .foregroundColor(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                VStack(spacing: 6) {
                    ForEach(1...min(3, max(1, t.top.count)), id: \.self) { place in
                        if t.top.indices.contains(place - 1) {
                            rewardLine(medal: AnyView(EvPlaceMedal(place: place, size: 34)), chest: PlaceChest.art(place),
                                       label: "\(place)", reward: t.top[place - 1])
                        }
                    }
                    if t.promote > 3 && !t.promo.isEmpty {
                        rewardLine(medal: AnyView(LeagueZoneArrow(up: true, size: 22).frame(width: 34, height: 34)),
                                   chest: "medal_chest", label: "4–\(t.promote)", reward: t.promo)
                    }
                }
                VStack(spacing: 4) {
                    if t.promote > 0 {
                        rule(up: true, text: LF("league.rule_up", t.promote))
                    }
                    if t.demote > 0 {
                        rule(up: false, text: LF("league.rule_down", t.demote))
                    }
                }
                PrimaryButton(L("common.play"), systemImage: "play.fill", art: "ic_play", kind: .green, fullWidth: true, fontSize: 20) {
                    onClose()
                    AppRouter.shared.homeTab = .map
                    AppRouter.shared.requestLevel(.campaign(min(Economy.shared.maxLevel, max(1, LevelStore.shared.count))))
                }
            }
            .padding(.bottom, 4)
        }
    }

    private func rewardLine(medal: AnyView, chest: String, label: String, reward: RewardBundle) -> some View {
        HStack(spacing: 8) {
            medal
            Text(label)
                .font(Theme.display(14))
                .foregroundColor(Theme.inkSoft)
                .lineLimit(1)
                .fixedSize()
            if UIKitArt.has(chest) {
                KitImage(name: chest).frame(width: 36, height: 32)
            }
            Spacer(minLength: 4)
            RewardRow(reward: reward, iconSize: 20)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.cream.opacity(0.85)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.goldDark.opacity(0.25), lineWidth: 1))
    }

    private func rule(up: Bool, text: String) -> some View {
        HStack(spacing: 6) {
            LeagueZoneArrow(up: up, size: 14)
            Text(text)
                .font(Theme.font(13, .heavy))
                .foregroundColor(up ? Theme.greenDark : Theme.redDark)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - End-of-week result

/// A settled week: the league emblem (old -> new), place, up / stay / down, the chest and Claim.
struct LeagueResultPopup: View {
    let result: LeagueResult
    let onDone: () -> Void
    @State private var burst = 0
    @State private var shown = false

    private var moved: Int { result.newTier - result.tier }

    private var outcome: String {
        let name = LeagueArt.name(result.newTier)
        if moved > 0 { return LF("league.promoted", name) }
        if moved < 0 { return LF("league.demoted", name) }
        return LF("league.stayed", name)
    }

    var body: some View {
        Popup(title: L("league.result_title")) {
            VStack(spacing: 12) {
                HStack(spacing: 14) {
                    if moved != 0 {
                        LeagueEmblem(tier: result.tier, size: 48, dimmed: true)
                        LeagueZoneArrow(up: moved > 0, size: 22)
                            .rotationEffect(.degrees(moved > 0 ? 90 : -90))
                            .flipsForRightToLeftLayoutDirection(true)
                    }
                    LeagueEmblem(tier: result.newTier, size: 88)
                        .scaleEffect(shown ? 1 : 0.6)
                        .juicePulse(moved > 0, amount: 0.04, period: 1.5)
                }
                HStack(spacing: 8) {
                    if result.place <= 3 { EvPlaceMedal(place: result.place, size: 34) }
                    Text(LF("race.place", result.place))
                        .font(Theme.display(22))
                        .foregroundColor(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    HStack(spacing: 3) {
                        Text(CoinLabel.format(result.stars))
                            .font(Theme.display(18))
                            .foregroundColor(Theme.accentDark)
                            .monospacedDigit()
                        SymbolArt("star.fill", art: "ui_star_gold", size: 18, color: Theme.gold)
                    }
                    .fixedSize()
                }
                Text(outcome)
                    .font(Theme.heading(19))
                    .foregroundColor(moved > 0 ? Theme.greenDark : (moved < 0 ? Theme.redDark : Theme.ink))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .fixedSize(horizontal: false, vertical: true)
                if !result.reward.isEmpty {
                    VStack(spacing: 6) {
                        let chest = result.place <= 3 ? PlaceChest.art(result.place) : "medal_chest"
                        if UIKitArt.has(chest) {
                            KitImage(name: chest).frame(width: 84, height: 72)
                                .shadow(color: Theme.goldLight.opacity(0.8), radius: 10)
                        }
                        RewardRow(reward: result.reward, iconSize: 24)
                    }
                    PrimaryButton(L("common.claim"), art: "ui_chest_gold", kind: .green, fullWidth: true, fontSize: 20) {
                        let r = League.shared.claim(result)
                        SoundEngine.shared.play(.win)
                        Haptics.shared.success()
                        AppRouter.shared.showToast(L("common.reward_received"))
                        onDone()
                        if r.packs.values.reduce(0, +) > 0 { AppRouter.shared.push(.packOpen) }
                    }
                    .juicePulse(true, amount: 0.03, period: 1.4)
                } else {
                    PrimaryButton(L("common.ok"), kind: .green, fullWidth: true, fontSize: 20) {
                        League.shared.claim(result)
                        onDone()
                    }
                }
            }
            .padding(.bottom, 4)
            .overlay(SparkBurst(trigger: burst, count: 50, speed: 280, confetti: true).allowsHitTesting(false))
        }
        .onAppear {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { shown = true }
            if moved > 0 || result.place <= 3 {
                burst += 1
                SoundEngine.shared.play(.fanfare)
                Haptics.shared.success()
            }
            Analytics.send(name: "league_result_view", params: ["place": result.place, "moved": moved])
        }
    }
}
