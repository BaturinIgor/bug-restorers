//
//  LeagueView.swift
//  UI
//
//  The weekly league on the Rating tab (GameCore/LeagueModel.swift): never empty, with or without Game Center.
//  No scroll, no pager: a header (league emblem, the 5-step league ladder, the countdown, a chest button for the
//  rewards), the top 3 as big podium cards, then the rows around the player (as many as fit the screen, at most
//  7) with green "promotion" / red "relegation" lines at the zone borders and zone-tinted rows; "Full list"
//  (a popup with all places, scrolled to the player) and Play below.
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

/// One line of the standings: a player row or a green / red zone border.
enum LeagueListItem: Identifiable {
    case row(LeagueEntry)
    case line(up: Bool)

    var id: String {
        switch self {
        case .row(let e): return e.id
        case .line(let up): return up ? "line_up" : "line_down"
        }
    }

    /// `entries` (any slice of the standings, sorted by place) with a green line right after the last promoted
    /// place and a red line right before the first relegated one. `total` is the size of the whole league.
    static func build(_ entries: [LeagueEntry], total: Int, promote: Int, demote: Int) -> [LeagueListItem] {
        var out: [LeagueListItem] = []
        for e in entries {
            if promote >= 1 && promote < total && e.place == promote + 1 { out.append(.line(up: true)) }
            if demote > 0 && e.place == total - demote + 1 { out.append(.line(up: false)) }
            out.append(.row(e))
        }
        return out
    }
}

struct LeagueView: View {
    @ObservedObject private var league = League.shared
    @State private var showRewards = false
    @State private var showFullList = false

    private let gap: CGFloat = 6
    private let lineHeight: CGFloat = 22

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
        .overlay {
            if showFullList {
                LeagueFullListPopup(entries: league.standings(), promote: league.tierConfig.promote,
                                    demote: league.tierConfig.demote, onClose: { showFullList = false })
                    .transition(.opacity)
            }
        }
        .onAppear {
            league.ensureWeek()
            Analytics.screen("rating_league")
        }
    }

    /// Header, podium, the rows around the player (as many as fit, no scroll) and the buttons.
    private func panel(_ list: [LeagueEntry], now: Date) -> some View {
        GeometryReader { geo in
            let h = geo.size.height
            let wide = geo.size.width > 600
            let avatar = min(wide ? 92 : 72, max(44, h * 0.1))
            let rowH: CGFloat = wide ? 50 : (h < 430 ? 36 : 42)
            let top = list.filter { $0.place <= 3 }
            let rest = list.filter { $0.place > 3 }
            VStack(spacing: h < 430 ? 6 : 10) {
                header(now: now, compact: h < 430)
                podium(top, avatar: avatar)
                    .fixedSize(horizontal: false, vertical: true)
                GeometryReader { g in
                    let items = window(rest, total: list.count, room: g.size.height, rowH: rowH)
                    VStack(spacing: gap) {
                        ForEach(items) { item in
                            switch item {
                            case .row(let e): LeagueRow(entry: e, height: rowH, ring: LeagueArt.color(league.tier))
                            case .line(let up): LeagueZoneLine(up: up, height: lineHeight)
                            }
                        }
                    }
                    .frame(width: g.size.width, height: g.size.height, alignment: .center)
                }
                HStack(spacing: 10) {
                    // Round 11: the cream button read as disabled next to the green one; blue with the painted
                    // rating icon is clearly active (and no SF glyph on a painted button).
                    PrimaryButton(L("league.full_list"), art: "tab_rating", kind: .blue,
                                  fullWidth: true, fontSize: 18) {
                        withAnimation(.easeOut(duration: 0.2)) { showFullList = true }
                    }
                    PrimaryButton(L("common.play"), systemImage: "play.fill", art: "ic_play", kind: .green,
                                  fullWidth: true, fontSize: 20, action: play)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    // MARK: Header

    private func header(now: Date, compact: Bool) -> some View {
        HStack(spacing: 10) {
            LeagueEmblem(tier: league.tier, size: compact ? 44 : 52)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    ForEach(0..<League.tierIds.count, id: \.self) { t in
                        LeagueEmblem(tier: t, size: t == league.tier ? 24 : 18, dimmed: t > league.tier)
                    }
                }
                HStack(spacing: 4) {
                    Text(L("events.ends_in"))
                        .font(Theme.font(13, .bold))
                        .foregroundColor(Theme.inkSoft)
                        .labelLines(L("events.ends_in"), 1, minScale: 0.93)
                    Text(TimeFormat.short(max(0, Int(league.currentWeekEnd.timeIntervalSince(now)))))
                        .font(Theme.display(15))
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

    // MARK: Podium

    private func podium(_ top: [LeagueEntry], avatar: CGFloat) -> some View {
        let sprites = ProceduralAvatar.distinctSprites(top.map { $0.avatar })
        let ring = LeagueArt.color(league.tier)
        return HStack(alignment: .bottom, spacing: 8) {
            ForEach([2, 1, 3], id: \.self) { place in
                if let i = top.firstIndex(where: { $0.place == place }) {
                    LeaguePodiumCard(entry: top[i], avatar: place == 1 ? avatar : avatar * 0.82,
                                     sprite: sprites[i], ring: ring)
                } else {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                }
            }
        }
        .padding(.horizontal, 6)
        .modifier(LBPodiumBackdrop())
    }

    // MARK: Rows around the player

    /// The largest run of ranks 4...N (at most 7 rows) centred on the player that fits `room`, with its zone lines.
    /// When the player is on the podium the run starts at rank 4.
    private func window(_ rest: [LeagueEntry], total: Int, room: CGFloat, rowH: CGFloat) -> [LeagueListItem] {
        guard !rest.isEmpty else { return [] }
        let t = league.tierConfig
        let playerIdx = rest.firstIndex { $0.isPlayer }
        var k = min(7, rest.count)
        while k >= 1 {
            var start = 0
            if let p = playerIdx {
                start = max(0, min(rest.count - k, p - (k - 1) / 2))
            }
            let slice = Array(rest[start..<(start + k)])
            let items = LeagueListItem.build(slice, total: total, promote: t.promote, demote: t.demote)
            var used: CGFloat = 0
            for (i, item) in items.enumerated() {
                if i > 0 { used += gap }
                if case .line = item { used += lineHeight } else { used += rowH }
            }
            if used <= room || k == 1 { return used <= room ? items : [] }
            k -= 1
        }
        return []
    }

    /// "Play": the next campaign level (same as the race / Game Center Play buttons).
    private func play() {
        AppRouter.shared.homeTab = .map
        AppRouter.shared.requestLevel(.campaign(min(Economy.shared.maxLevel, max(1, LevelStore.shared.count))))
    }
}

// MARK: - Podium card

/// A podium place: avatar with its medal, the name (wraps, never "…"), the stars and a pedestal.
struct LeaguePodiumCard: View {
    let entry: LeagueEntry
    var avatar: CGFloat = 60
    /// Painted portrait picked for the podium (distinct from the other two places); nil = from the params.
    var sprite: String? = nil
    /// Avatar frame in the league tier colour.
    var ring: Color = Theme.gold

    private var place: Int { entry.place }
    private var pedestalHeight: CGFloat { avatar * (place == 1 ? 0.62 : (place == 2 ? 0.46 : 0.34)) }
    private var tint: [Color] {
        switch place {
        case 1: return [Color(hex: "#FFE58A"), Color(hex: "#E0A82E"), Color(hex: "#A8731A")]
        case 2: return [Color(hex: "#F4F6F8"), Color(hex: "#C3CBD3"), Color(hex: "#7E8893")]
        default: return [Color(hex: "#F2BE8C"), Color(hex: "#C47F43"), Color(hex: "#7E4A24")]
        }
    }

    var body: some View {
        let name = entry.isPlayer ? L("lb.you") : entry.name
        VStack(spacing: 4) {
            ProceduralAvatar(params: entry.avatar, size: avatar, sprite: sprite, ring: ring)
                .frame(width: avatar, height: avatar)
                .background(
                    Circle()
                        .fill(entry.isPlayer ? Theme.goldLight : tint[1])
                        .opacity(entry.isPlayer ? 0.9 : 0.45)
                        .blur(radius: 6)
                        .scaleEffect(1.3)
                )
                .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                .overlay(alignment: .bottomTrailing) {
                    EvPlaceMedal(place: place, size: avatar * 0.48).offset(x: 8, y: 6)
                }
                .padding(.bottom, 4)
            Text(name)
                .font(Theme.font(15, .heavy))
                .foregroundColor(entry.isPlayer ? Theme.goldLight : .white)
                .shadow(color: .black.opacity(0.7), radius: 0, x: 0, y: 1)
                .multilineTextAlignment(.center)
                .labelLines(name, 2, minScale: 0.8)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 3) {
                SymbolArt("star.fill", art: "ui_star_gold", size: 15, color: Theme.gold)
                Text(CoinLabel.format(entry.score))
                    .font(Theme.display(16))
                    .monospacedDigit()
                    .foregroundColor(Theme.goldLight)
                    .shadow(color: .black.opacity(0.7), radius: 0, x: 0, y: 1)
                    .lineLimit(1)
                    .fixedSize()
            }
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(LinearGradient(colors: [tint[0], tint[1], tint[2]], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.55), lineWidth: 1.5).padding(2))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(entry.isPlayer ? Theme.green : tint[2], lineWidth: entry.isPlayer ? 3 : 1.5))
                Text("\(place)")
                    .font(Theme.display(place == 1 ? 28 : 22))
                    .foregroundColor(.white)
                    .shadow(color: tint[2], radius: 0, x: 0, y: 2)
            }
            .frame(height: max(24, pedestalHeight))
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Rows

struct LeagueZoneLine: View {
    let up: Bool
    var height: CGFloat = 22

    var body: some View {
        let c = up ? Theme.greenDark : Theme.redDark
        let text = L(up ? "league.zone_up" : "league.zone_down")
        HStack(spacing: 6) {
            Capsule().fill(c.opacity(0.55)).frame(height: 2)
            LeagueZoneArrow(up: up, size: 12)
            Text(text)
                .font(Theme.font(13, .heavy))
                .foregroundColor(c)
                .labelLines(text, 1, minScale: 0.93)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
            LeagueZoneArrow(up: up, size: 12)
            Capsule().fill(c.opacity(0.55)).frame(height: 2)
        }
        .frame(height: height)
        .infoTip(L(up ? "tip.league.up" : "tip.league.down"), title: text, id: up ? "league_up" : "league_down")
        .accessibilityElement(children: .combine)
    }
}

/// One standings row: place, avatar, name (wraps to 2 lines, never "…"), zone arrow, stars. The player glows gold.
struct LeagueRow: View {
    let entry: LeagueEntry
    var height: CGFloat = 42
    /// Avatar frame in the league tier colour.
    var ring: Color = Theme.gold

    var body: some View {
        let e = entry
        let name = e.isPlayer ? L("lb.you") : e.name
        let zoneColor: Color? = e.zone == .promote ? Theme.green : (e.zone == .demote ? Theme.red : nil)
        let avatar = min(36, height - 8)
        HStack(spacing: 8) {
            ZStack {
                if let zoneColor {
                    Circle().fill(zoneColor.opacity(0.22))
                }
                Text("\(e.place)")
                    .font(Theme.font(14, .heavy))
                    .foregroundColor(e.isPlayer ? Theme.ink : Theme.inkSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.86)
            }
            .frame(width: 30, height: 30)
            ProceduralAvatar(params: e.avatar, size: avatar, ring: ring)
            Text(name)
                .font(Theme.font(15, e.isPlayer ? .heavy : .bold))
                .foregroundColor(Theme.ink)
                .labelLines(name, 2, minScale: 0.8)
            Spacer(minLength: 4)
            // Round 11: no small zone arrow mid-row (it read as a meaningless green dot); the zone is told by the
            // tinted place circle, the side stripe and the labelled promotion / relegation lines (with tips).
            Text(CoinLabel.format(e.score))
                .font(Theme.display(16))
                .foregroundColor(Theme.accentDark)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 52, alignment: .trailing)
            SymbolArt("star.fill", art: "ui_star_gold", size: 14, color: Theme.gold)
        }
        .padding(.horizontal, 8)
        .frame(height: height)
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
}

// MARK: - Full list popup

/// All places 1...N with the zone lines, scrolled to the player when it opens.
struct LeagueFullListPopup: View {
    let entries: [LeagueEntry]
    let promote: Int
    let demote: Int
    let onClose: () -> Void

    var body: some View {
        let items = LeagueListItem.build(entries, total: entries.count, promote: promote, demote: demote)
        Popup(title: L("league.full_list"), onClose: onClose) {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(spacing: 6) {
                        ForEach(items) { item in
                            Group {
                                switch item {
                                case .row(let e): LeagueRow(entry: e, height: 44)
                                case .line(let up): LeagueZoneLine(up: up, height: 22)
                                }
                            }
                            .id(item.id)
                        }
                    }
                    .padding(.horizontal, 2)
                    .padding(.vertical, 6)
                }
                .frame(maxHeight: 600)
                .onAppear {
                    DispatchQueue.main.async { proxy.scrollTo("player", anchor: .center) }
                }
            }
            .padding(.bottom, 4)
        }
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
                // Round 14 (honesty): the rivals are bots, said plainly in the rules.
                Text(L("rivals.note"))
                    .font(Theme.font(13, .bold))
                    .foregroundColor(Theme.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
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
            Analytics.log(name: "league_result_view", params: ["place": result.place, "moved": moved])
        }
    }
}
