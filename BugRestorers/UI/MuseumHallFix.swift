//
//  MuseumHallFix.swift
//  UI
//
//  Museum hall screens rebuilt after owner feedback ("very weak", Dec 11):
//  1. RoomOpenedScene: the hall's own painted art behind parting curtains, title on the ribbon, gold glints,
//     the bug squad cheering in front, the reward as icons on a plate, a big "Hooray!" (<= 3 s intro, tap skips).
//  2. GoldenLegendPicker: game popup with the legendary skins as cards (replaces the system action sheet).
//  3. GoldenTaskRow: painted previews of the decoration variants with equal price buttons under each.
//

import SwiftUI

// MARK: - 1. "Hall opened" celebration

/// "<Room>: hall open!": curtains part on the restored hall, ribbon, glints, cheering squad, reward plate.
struct RoomOpenedScene: View {
    let roomId: String
    let onClose: () -> Void

    @State private var curtainsOpen = false
    @State private var ribbonIn = false
    @State private var squadIn = false
    @State private var rewardIn = 0
    @State private var buttonIn = false
    @State private var hop = false
    @State private var twinkle = false
    @State private var burst = 0
    @State private var introDone = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.decorPaused) private var decorPaused

    private var def: MuseumRoomDef? { Museum.shared.roomDefs.first(where: { $0.id == roomId }) }
    private var title: String { LF("museum.room_open", def.map { Museum.shared.roomTitle($0.id) } ?? "") }

    private var hallArt: String? {
        let own = "hall_\(roomId)_restored"
        if UIKitArt.has(own) { return own }
        return UIKitArt.has("hall_masterpieces_restored") ? "hall_masterpieces_restored" : nil
    }

    /// Round 14: the hall's own reward (every third hall adds a gold pack), HallOpenReward in HallReveal.swift.
    private var rewardItems: [RewardItem] { HallOpenReward.items(roomId: roomId) }

    /// Fixed glint spots over the hall (fractions of the screen).
    private static let glints: [(x: CGFloat, y: CGFloat, s: CGFloat)] = [
        (0.18, 0.30, 1.0), (0.80, 0.26, 0.8), (0.32, 0.46, 0.6), (0.70, 0.44, 1.1),
        (0.50, 0.33, 0.7), (0.12, 0.55, 0.7), (0.88, 0.52, 0.9)
    ]

    var body: some View {
        ZStack {
            backdrop
            glintLayer
            SkinRevealCurtains(open: curtainsOpen)
            content
            SparkBurst(trigger: burst, count: 40, color: Theme.goldLight, speed: 300, confetti: true)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .onTapGesture { skipIntro() }
        .onAppear { runIntro() }
        // heat audit (Dec 11): the squad hop / twinkle loops stop when covered or hot, and on close
        .onChange(of: decorPaused) { paused in
            if paused { stopLoops() } else if introDone { startLoops() }
        }
        .onDisappear { stopLoops() }
    }

    // MARK: Layers

    private var backdrop: some View {
        ZStack {
            Theme.backgroundDeep
            if let hallArt {
                Color.clear
                    .overlay(KitImage(name: hallArt).scaledToFill())
                    .clipped()
                    .scaleEffect(curtainsOpen || reduceMotion ? 1 : 1.08)
            }
            RadialGradient(colors: [Theme.goldLight.opacity(curtainsOpen ? 0.28 : 0), .clear],
                           center: UnitPoint(x: 0.5, y: 0.38), startRadius: 0, endRadius: 360)
            LinearGradient(colors: [Color.black.opacity(0.5), .clear, .clear, Color.black.opacity(0.65)],
                           startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var glintLayer: some View {
        GeometryReader { geo in
            let base = min(geo.size.width, geo.size.height) * 0.09
            ForEach(0..<Self.glints.count, id: \.self) { k in
                let g = Self.glints[k]
                let on = (k % 2 == 0) == twinkle
                glint
                    .frame(width: base * g.s, height: base * g.s)
                    .scaleEffect(curtainsOpen ? (on ? 1.15 : 0.55) : 0.1)
                    .opacity(curtainsOpen ? (on ? 1 : 0.45) : 0)
                    .rotationEffect(.degrees(on ? 20 : -10))
                    .position(x: geo.size.width * g.x, y: geo.size.height * g.y)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var glint: some View {
        if UIKitArt.has("hall_glint_gold") {
            KitImage(name: "hall_glint_gold")
        } else if UIKitArt.has("it_sparkle") {
            KitImage(name: "it_sparkle")
        } else {
            Image(systemName: "sparkle").resizable().scaledToFit().foregroundColor(Theme.goldLight)
        }
    }

    private var content: some View {
        GeometryReader { geo in
            let W = min(geo.size.width, 620)
            let H = geo.size.height
            let compact = H < 700
            let side = max(16, geo.size.width * 0.07)
            let bug = max(36, min(72, (W - 2 * side) / 6.8, H * 0.09))
            VStack(spacing: compact ? 8 : 14) {
                HStack {
                    Spacer()
                    skipButton
                }
                ribbon(width: min(W - 2 * side, 480), compact: compact)
                    .scaleEffect(ribbonIn || reduceMotion ? 1 : 0.3)
                    .opacity(ribbonIn ? 1 : 0)
                Spacer(minLength: 8)
                squad(bug)
                rewardPlate(icon: compact ? 34 : 44, compact: compact)
                    .frame(maxWidth: 440)
                PrimaryButton(L("museum.room_hooray"), systemImage: "party.popper.fill", kind: .green, fullWidth: true,
                              fontSize: compact ? 24 : 28) {
                    finish()
                }
                .frame(maxWidth: 440)
                .scaleEffect(buttonIn || reduceMotion ? 1 : 0.6)
                .opacity(buttonIn ? 1 : 0)
                .allowsHitTesting(buttonIn)
            }
            .padding(.horizontal, side)
            .padding(.top, 6)
            .padding(.bottom, compact ? 14 : 24)
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private var skipButton: some View {
        Button {
            finish()
        } label: {
            Text(L("common.skip"))
                .font(Theme.font(15, .heavy))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Capsule().fill(Color.black.opacity(0.45)))
                .overlay(Capsule().strokeBorder(Theme.goldLight.opacity(0.7), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

    /// Title on the painted popup ribbon: one big line, a smaller line, or two lines (never "...").
    private func ribbon(width: CGFloat, compact: Bool) -> some View {
        let big: CGFloat = compact ? 26 : 30
        return ViewThatFits(in: .horizontal) {
            ribbonText(lines: 1, size: big)
            ribbonText(lines: 1, size: big * 0.8)
            ribbonText(lines: 2, size: big * 0.75)
        }
        .frame(maxWidth: width)
    }

    private func ribbonText(lines: Int, size: CGFloat) -> some View {
        Text(title)
            .font(Theme.heading(size))
            .foregroundColor(.white)
            .shadow(color: Color(hex: "#5A1420"), radius: 0, x: 0, y: 2)
            .multilineTextAlignment(.center)
            .lineLimit(lines)
            .minimumScaleFactor(lines == 1 ? 1 : 0.6)
            .allowsTightening(true)
            .fixedSize(horizontal: lines == 1, vertical: true)
            .padding(.horizontal, 62)
            .padding(.vertical, lines == 1 ? 14 : 16)
            .frame(minWidth: 240)
            .background(
                Group {
                    if UIKitArt.has("ui_ribbon_title") {
                        SlicedArt(name: "ui_ribbon_title", caps: EdgeInsets(top: 2, leading: 170, bottom: 2, trailing: 170), scale: 1.9)
                    } else {
                        Capsule().fill(LinearGradient(colors: [Theme.red, Theme.redDark], startPoint: .top, endPoint: .bottom))
                    }
                }
            )
            .shadow(color: .black.opacity(0.45), radius: 6, y: 3)
    }

    private func squad(_ bug: CGFloat) -> some View {
        HStack(alignment: .bottom, spacing: bug * 0.06) {
            ForEach(Array(Species.allCases.enumerated()), id: \.offset) { k, s in
                SpriteBugView(species: s, art: s.currentArt, pose: "happy", animated: false)
                    .frame(width: bug, height: bug)
                    .background(
                        Ellipse().fill(Color.black.opacity(0.35))
                            .frame(width: bug * 0.7, height: bug * 0.14)
                            .offset(y: bug * 0.46)
                    )
                    .offset(y: hop ? -bug * 0.16 : 0)
                    .animation(hop ? Animation.easeInOut(duration: 0.32).repeatForever(autoreverses: true).delay(Double(k) * 0.09) : Animation.default,
                               value: hop)
                    .scaleEffect(squadIn || reduceMotion ? 1 : 0.2, anchor: .bottom)
                    .opacity(squadIn ? 1 : 0)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func rewardPlate(icon: CGFloat, compact: Bool) -> some View {
        let items = rewardItems
        return VStack(spacing: compact ? 4 : 6) {
            Text(L("museum.room_reward_title"))
                .font(Theme.heading(compact ? 16 : 19))
                .foregroundColor(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            HStack(spacing: compact ? 14 : 20) {
                ForEach(Array(items.enumerated()), id: \.offset) { k, it in
                    VStack(spacing: 2) {
                        RewardIcon(item: it, size: icon)
                        Text(it.amount)
                            .font(Theme.display(compact ? 17 : 21))
                            .foregroundColor(Theme.ink)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .scaleEffect(rewardIn > k || reduceMotion ? 1 : 0.2)
                    .opacity(rewardIn > k ? 1 : 0)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .kitPanel(.small, padding: compact ? 8 : 12)
        .opacity(squadIn ? 1 : 0)
        .accessibilityElement(children: .combine)
    }

    // MARK: Intro (<= 3 s, any tap jumps to the end)

    private func after(_ t: Double, _ f: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + t) {
            if !introDone { f() }
        }
    }

    private func runIntro() {
        let n = max(1, rewardItems.count)
        if reduceMotion {
            introDone = true
            curtainsOpen = true; ribbonIn = true; squadIn = true; rewardIn = n; buttonIn = true
            return
        }
        SoundEngine.shared.play(.drumroll)
        after(0.3) {
            withAnimation(.easeInOut(duration: 0.9)) { curtainsOpen = true }
            SoundEngine.shared.play(.whoosh)
        }
        after(0.9) {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { ribbonIn = true }
            burst += 1
            SoundEngine.shared.play(.fanfare)
            Haptics.shared.play(.win)
        }
        after(1.3) {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.55)) { squadIn = true }
            startLoops()
        }
        for k in 0..<n {
            after(1.7 + 0.18 * Double(k)) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.5)) { rewardIn = k + 1 }
                SoundEngine.shared.play(.coin, volume: 0.7)
                Haptics.shared.light()
            }
        }
        after(min(2.8, 1.9 + 0.18 * Double(n))) {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { buttonIn = true }
            introDone = true
        }
    }

    private func skipIntro() {
        guard !introDone else { return }
        introDone = true
        withAnimation(.easeOut(duration: 0.25)) {
            curtainsOpen = true
            ribbonIn = true
            squadIn = true
            rewardIn = max(1, rewardItems.count)
            buttonIn = true
        }
        startLoops()
    }

    private func stopLoops() {
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) {
            hop = false
            twinkle = false
        }
    }

    private func startLoops() {
        guard !reduceMotion, !decorPaused, !hop else { return }
        hop = true
        withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { twinkle = true }
    }

    private func finish() {
        OnboardingDirector.shared.markShown(.lobbyOpen)
        onClose()
        // The reward is granted now, over the open home screen: coins and gems fly to their counters.
        HallOpenReward.sceneClosed(roomId: roomId)
        let isLobby = Museum.shared.roomDefs.first?.id == roomId
        if isLobby && GoldenHall.shared.isTeaserVisible {
            AppRouter.shared.enqueue(.goldenDoors)
        }
    }
}

// MARK: - 2. Legend picker for the Golden Hall pedestal

/// Game popup: owned legendary / mythic skins as cards (tap = on the pedestal), the rest greyed by where to get them.
struct GoldenLegendPicker: View {
    let onClose: () -> Void
    @ObservedObject private var hall = GoldenHall.shared
    @ObservedObject private var economy = Economy.shared
    /// A locked legend the player tapped: where it comes from is shown inside the popup (no floating toast).
    @State private var tappedLocked: String? = nil

    private struct LegendGroup: Identifiable {
        let id: String
        let skins: [SkinDef]
    }

    private var owned: [SkinDef] { economy.ownedSkinDefs.filter { $0.rarity >= .legendary } }

    private var lockedGroups: [LegendGroup] {
        // art-pending legends are not on sale, so they are not shown as "get it in the showcase" either
        let locked = SkinCatalog.all.filter { $0.rarity >= .legendary && !economy.ownsSkin($0.id) && !SkinCatalog.saleBlocked($0) }
        var order: [String] = []
        var map: [String: [SkinDef]] = [:]
        for s in locked {
            let k = Self.sourceKey(s)
            if map[k] == nil { order.append(k) }
            map[k, default: []].append(s)
        }
        return order.map { LegendGroup(id: $0, skins: map[$0] ?? []) }
    }

    /// "<name>: <where>" for the tapped locked legend.
    private var tappedText: String? {
        guard let id = tappedLocked, let s = SkinCatalog.skin(id) else { return nil }
        return "\(s.name): \(L(Self.sourceKey(s)))"
    }

    /// Where a locked legend comes from (skins.json `sources`, first known one).
    static func sourceKey(_ s: SkinDef) -> String {
        for src in s.sources {
            if src == "showcase" { return "golden.src.showcase" }
            if src.hasPrefix("event") { return "golden.src.event" }
            if src.contains("album") { return "golden.src.album" }
            if src.hasPrefix("greenhouse") { return "golden.src.greenhouse" }
        }
        return "golden.src.other"
    }

    var body: some View {
        Popup(title: L("golden.legend_stand"), onClose: onClose) {
            GeometryReader { geo in
                let compact = geo.size.height < 560
                VStack(spacing: compact ? 8 : 12) {
                    let hint = owned.isEmpty ? L("golden.pedestal_empty") : L("golden.pick_legend_hint")
                    Text(hint)
                        .font(Theme.font(15, .heavy))
                        .foregroundColor(Theme.inkSoft)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                    if !owned.isEmpty {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: min(3, owned.count)),
                                  spacing: 8) {
                            ForEach(owned) { s in ownedCard(s, compact: compact) }
                        }
                    }
                    let groups = lockedGroups
                    if !groups.isEmpty {
                        VStack(alignment: .leading, spacing: compact ? 4 : 6) {
                            Text(L("golden.locked_legends"))
                                .font(Theme.heading(15))
                                .foregroundColor(Theme.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            // Where legends come from, right here (not in a toast over the hall).
                            Text(tappedText ?? L("golden.legend_where"))
                                .font(Theme.font(13, .bold))
                                .foregroundColor(tappedText == nil ? Theme.inkSoft : Theme.ink)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(tappedText == nil ? Color.clear : Theme.goldLight.opacity(0.45)))
                                .animation(.easeOut(duration: 0.2), value: tappedLocked)
                            ForEach(groups) { g in lockedGroup(g, compact: compact) }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black.opacity(0.07)))
                    }
                }
                .frame(width: geo.size.width)
                .frame(maxHeight: .infinity, alignment: .top)
            }
            .frame(height: Self.contentHeight)
            .padding(.bottom, 4)
        }
    }

    /// Popup body height: the screen minus the ribbon, margins and the dimmed border.
    private static var contentHeight: CGFloat {
        let h = UIScreen.main.bounds.height
        return min(560, max(380, h - 240))
    }

    private func portrait(_ s: SkinDef) -> some View {
        SpriteBugView(species: Species(rawValue: s.species) ?? .ant, art: s.art, skin: s, animated: false)
    }

    private func ownedCard(_ s: SkinDef, compact: Bool) -> some View {
        let onShow = hall.pedestalSkinId == s.id
        let tint = SkinText.rarityColor(s.rarity)
        return Button {
            hall.pedestalSkinId = s.id
            SoundEngine.shared.play(.stamp)
            Haptics.shared.success()
            onClose()
        } label: {
            VStack(spacing: 4) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(RadialGradient(colors: [Color.white.opacity(0.9), tint.opacity(0.35)],
                                             center: .center, startRadius: 2, endRadius: 50))
                    portrait(s).padding(6)
                }
                .frame(height: compact ? 58 : 72)
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(onShow ? Theme.green : tint.opacity(0.8), lineWidth: onShow ? 3 : 1.5))
                .overlay(alignment: .topTrailing) {
                    if onShow {
                        PaintedGlyph(systemName: "checkmark.circle.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(Theme.green)
                            .background(Circle().fill(Color.white))
                            .offset(x: 5, y: -5)
                    }
                }
                Text(s.name)
                    .font(Theme.font(13, .heavy))
                    .foregroundColor(Theme.ink)
                    .multilineTextAlignment(.center)
                    .labelLines(s.name, 2, minScale: 0.8)
                    .frame(height: 34)
            }
            .padding(6)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.cream))
            .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(s.name))
    }

    private func lockedGroup(_ g: LegendGroup, compact: Bool) -> some View {
        let side: CGFloat = compact ? 30 : 36
        return VStack(alignment: .leading, spacing: 2) {
            Text(L(g.id))
                .font(Theme.font(13, .heavy))
                .foregroundColor(Theme.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.9)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: side, maximum: side + 6), spacing: 4)], alignment: .leading, spacing: 4) {
                ForEach(g.skins) { s in
                    Button {
                        Haptics.shared.selection()
                        tappedLocked = s.id
                    } label: {
                        portrait(s)
                            .saturation(0)
                            .opacity(tappedLocked == s.id ? 0.9 : 0.55)
                            .frame(width: side, height: side)
                            .background(Circle().fill(tappedLocked == s.id ? Theme.goldLight.opacity(0.6) : Color.black.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("\(s.name): \(L(g.id))"))
                }
            }
        }
    }
}

// MARK: - 3. Decoration task popup: painted variant previews

/// One decoration task (in its popup): the full task name, a painted preview per variant (gold leaf / rose gold)
/// and equal price buttons under each preview; done tasks switch the variant for free.
struct GoldenTaskRow: View {
    /// Variants per task in museum.json `golden_hall` (gold leaf / rose gold).
    static let variants = 2
    private static let stampArt = ["stamp_frame", "stamp_brush", "stamp_column", "stamp_star", "stamp_key", "stamp_crown"]

    let task: GoldenTask
    var onBought: () -> Void = {}
    @ObservedObject private var hall = GoldenHall.shared
    @ObservedObject private var showcase = Showcase.shared
    @ObservedObject private var economy = Economy.shared
    @State private var variant = 0

    private var def: MuseumFile.GoldenTaskDef? {
        MuseumContent.shared.file?.goldenHall.first(where: { $0.index == task.index })
    }

    private var variantCount: Int { min(Self.variants, max(1, def?.variants.count ?? Self.variants)) }

    private func variantDef(_ v: Int) -> MuseumFile.Variant? {
        guard let d = def, v >= 0, v < d.variants.count else { return nil }
        return d.variants[v]
    }

    private func isRose(_ v: Int) -> Bool {
        (variantDef(v)?.params["material"] ?? (v == 0 ? "gold_leaf" : "rose_gold")) == "rose_gold"
    }

    private func name(_ v: Int) -> String {
        switch variantDef(v)?.params["material"] ?? (v == 0 ? "gold_leaf" : "rose_gold") {
        case "gold_leaf": return L("golden.material.gold_leaf")
        case "rose_gold": return L("golden.material.rose_gold")
        default: return LF("golden.variant", v + 1)
        }
    }

    /// Painted decor item of the task (floor, walls, chandelier...), else the task's medallion stamp.
    private var itemArt: String? {
        let tmpl = variantDef(0)?.template ?? ""
        if DecorPainter.kind(tmpl) != .plaque, let a = DecorPainter.artName(template: tmpl) { return a }
        let stamp = Self.stampArt[wrapping: task.index]
        return UIKitArt.has(stamp) ? stamp : nil
    }

    var body: some View {
        let title = hall.taskTitle(task)
        VStack(spacing: 12) {
            Text(title)
                .font(Theme.heading(20))
                .foregroundColor(Theme.ink)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
            // What the task adds to the hall picture (it shows on the stage right after the purchase).
            if let effect = task.effectText {
                HStack(spacing: 6) {
                    if UIKitArt.has("it_sparkle") {
                        KitImage(name: "it_sparkle").frame(width: 20, height: 20)
                    }
                    Text(effect)
                        .font(Theme.font(15, .bold))
                        .foregroundColor(Theme.inkSoft)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(Theme.goldLight.opacity(0.35)))
            }
            HStack(alignment: .top, spacing: 12) {
                ForEach(0..<variantCount, id: \.self) { v in
                    column(v)
                }
            }
        }
    }

    private func column(_ v: Int) -> some View {
        let chosen = (task.done ? (task.variant ?? 0) : variant) == v
        let label = name(v)
        return VStack(spacing: 8) {
            Button {
                Haptics.shared.selection()
                SoundEngine.shared.play(.click)
                if task.done { hall.setVariant(taskIndex: task.index, variant: v) } else { variant = v }
            } label: {
                preview(v, chosen: chosen)
            }
            .buttonStyle(.plain)
            Text(label)
                .font(Theme.font(15, .heavy))
                .foregroundColor(chosen ? Theme.ink : Theme.inkSoft)
                .multilineTextAlignment(.center)
                .labelLines(label, 2, minScale: 0.75)
                .frame(height: 40)
            if task.done {
                if chosen {
                    PaintedGlyph(systemName: "checkmark.circle.fill")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundColor(Theme.green)
                        .frame(height: 46)
                } else {
                    Button(L("decor.choose")) {
                        Haptics.shared.selection()
                        hall.setVariant(taskIndex: task.index, variant: v)
                    }
                    .buttonStyle(BulgeButtonStyle(kind: .secondary, fullWidth: true, fontSize: 16))
                }
            } else {
                priceButtons(v)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func preview(_ v: Int, chosen: Bool) -> some View {
        let rose = isRose(v)
        let tint = rose ? Color(hex: "#F2B8B0") : Color.white
        return ZStack {
            LinearGradient(colors: rose ? [Color(hex: "#FBE3DE"), Color(hex: "#DFA197")]
                                        : [Color(hex: "#FFF3CC"), Color(hex: "#E0B252")],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color.white.opacity(0.75), .clear], center: UnitPoint(x: 0.5, y: 0.42),
                           startRadius: 2, endRadius: 70)
            if let itemArt {
                KitImage(name: itemArt)
                    .colorMultiply(tint)
                    .padding(22)
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 2)
            } else {
                PaintedGlyph(systemName: DecorPainter.symbol(DecorPainter.kind(variantDef(v)?.template ?? "")),
                             art: DecorPainter.iconArt(DecorPainter.kind(variantDef(v)?.template ?? "")))
                    .font(.system(size: 40, weight: .bold))
                    .foregroundColor(rose ? Color(hex: "#B76E79") : Theme.goldDark)
            }
            if UIKitArt.has("it_frame_gold") {
                KitImage(name: "it_frame_gold")
                    .colorMultiply(tint)
                    .padding(2)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 160)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(chosen ? Theme.green : Theme.goldDark.opacity(0.5), lineWidth: chosen ? 4 : 1.5))
        .overlay(alignment: .topTrailing) {
            if chosen {
                PaintedGlyph(systemName: "checkmark.circle.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(Theme.green)
                    .background(Circle().fill(Color.white))
                    .offset(x: 6, y: -6)
            }
        }
        .scaleEffect(chosen ? 1 : 0.94)
        .shadow(color: chosen ? Theme.goldLight.opacity(0.9) : Color.black.opacity(0.25), radius: chosen ? 8 : 3)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: chosen)
        .accessibilityLabel(Text(name(v)))
    }

    private func priceButtons(_ v: Int) -> some View {
        let canB = economy.blestki >= task.blestki
        let canG = economy.gems >= task.gems
        return VStack(spacing: 6) {
            if showcase.showBlestkiPrice {
                Button {
                    pay(.blestki, variant: v)
                } label: {
                    HStack(spacing: 4) {
                        BlestkiIcon(size: 16, tint: .white)
                        Text("\(task.blestki)").monospacedDigit()
                    }
                }
                .buttonStyle(BulgeButtonStyle(kind: canB ? .green : .secondary, fullWidth: true, fontSize: 17))
                .saturation(canB ? 1 : 0)
                .opacity(canB ? 1 : 0.6)
            }
            if showcase.showGemsPrice {
                Button {
                    pay(.gems, variant: v)
                } label: {
                    HStack(spacing: 4) {
                        GemIcon(size: 18)
                        Text("\(task.gems)").monospacedDigit()
                    }
                }
                .buttonStyle(BulgeButtonStyle(kind: canG ? .blue : .secondary, fullWidth: true, fontSize: 17))
                .saturation(canG ? 1 : 0)
                .opacity(canG ? 1 : 0.6)
            }
        }
    }

    private func pay(_ c: PayCurrency, variant v: Int) {
        variant = v
        if hall.buy(taskIndex: task.index, variant: v, currency: c) {
            SoundEngine.shared.play(.stamp)
            Haptics.shared.success()
            onBought()
        } else if c == .gems {
            GemsFeedback.notEnoughGems(openShop: true)
        } else {
            Haptics.shared.warning()
            AppRouter.shared.showToast(L("showcase.not_enough_blestki"))
        }
    }
}
