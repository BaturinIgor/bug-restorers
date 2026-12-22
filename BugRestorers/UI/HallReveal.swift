//
//  HallReveal.swift
//  UI
//
//  Owner (device): "I still don't understand what changes when I buy something for stars". A painted hall
//  (hall_<id>_dusty / _restored) used to cross-fade by tasksDone / total, so one task was +1/8 opacity and
//  invisible. Now every task restores its own soft-edged patch of the hall: patch k of N is a radial blob in a
//  fixed, deterministic place (near the centre first, then around, opposite sides in turn), and all N patches
//  together cover the whole picture. After a task the home pages to the hall and the new patch grows from its
//  centre with a golden brush glow and sparks; the task screen shows which patch the task will restore.
//

import SwiftUI
import UIKit

/// One soft blob of a patch: opaque up to `solid`, fading out to `outer` (points, in stage space).
struct HallPatch: Equatable {
    let center: CGPoint
    let solid: CGFloat
    let outer: CGFloat
}

enum HallPatches {
    /// Patches of a hall with `count` tasks in a stage of `size`: element k = blobs of patch k (one, the last patch
    /// also takes the grid cells left over). Deterministic by count and size; the union of all blobs' solid cores
    /// covers the whole stage.
    static func layout(count: Int, in size: CGSize) -> [[HallPatch]] {
        let n = max(1, count)
        let w = max(1, size.width)
        let h = max(1, size.height)
        // Grid of near-square cells: cols x rows >= n with fewer than `cols` cells left over.
        let cols = max(1, min(n, Int((Double(n) * Double(w / h)).squareRoot().rounded())))
        let rows = max(1, Int(ceil(Double(n) / Double(cols))))
        let cw = w / CGFloat(cols)
        let ch = h / CGFloat(rows)
        let halfDiagonal = (cw * cw + ch * ch).squareRoot() / 2
        struct Cell { let p: CGPoint; let d: CGFloat; let a: Double }
        var cells: [Cell] = []
        for r in 0..<rows {
            for c in 0..<cols {
                let gx = (CGFloat(c) + 0.5) * cw
                let gy = (CGFloat(r) + 0.5) * ch
                // Small fixed jitter (at most 8 % of a cell) so the patches do not read as a grid.
                let seed = r * 31 + c * 17 + n * 7
                let jx = (CGFloat(seed % 7) / 6 - 0.5) * cw * 0.16
                let jy = (CGFloat((seed / 7) % 5) / 4 - 0.5) * ch * 0.16
                let dx = (gx - w / 2) / w
                let dy = (gy - h / 2) / h
                var a = atan2(Double(dx), Double(-dy))
                if a < 0 { a += 2 * Double.pi }
                cells.append(Cell(p: CGPoint(x: gx + jx, y: gy + jy), d: (dx * dx + dy * dy).squareRoot(), a: a))
            }
        }
        // Nearest to the centre first; inside one ring, opposite sides take turns.
        let sorted = cells.sorted { abs($0.d - $1.d) > 0.001 ? $0.d < $1.d : $0.a < $1.a }
        var ordered: [Cell] = []
        var i = 0
        while i < sorted.count {
            var j = i
            while j < sorted.count && abs(sorted[j].d - sorted[i].d) <= 0.001 { j += 1 }
            let ring = Array(sorted[i..<j])
            let half = (ring.count + 1) / 2
            for m in 0..<ring.count {
                ordered.append(ring[m % 2 == 0 ? m / 2 : half + m / 2])
            }
            i = j
        }
        // Solid core past the cell's corners even with the jitter (8 % per axis < 18 % of the half-diagonal).
        let solid = halfDiagonal * 1.18
        let outer = halfDiagonal * 1.7
        var out: [[HallPatch]] = Array(repeating: [], count: n)
        for (k, cell) in ordered.enumerated() {
            out[min(k, n - 1)].append(HallPatch(center: cell.p, solid: solid, outer: outer))
        }
        return out
    }

    /// Soft blob for a mask: black core, fading to clear at the rim.
    static func blob(_ b: HallPatch, scale: CGFloat = 1) -> some View {
        RadialGradient(stops: [.init(color: .black, location: 0),
                               .init(color: .black, location: b.solid / max(1, b.outer)),
                               .init(color: .clear, location: 1)],
                       center: .center, startRadius: 0, endRadius: b.outer)
            .frame(width: b.outer * 2, height: b.outer * 2)
            .scaleEffect(scale)
            .position(b.center)
    }

    /// Size of the screen (stage aspect for the task screen's preview); a phone's when there is no window.
    static var screenSize: CGSize {
        let size = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.screen.bounds.size
        guard let size, size.width > 0, size.height > 0 else { return CGSize(width: 390, height: 844) }
        return size
    }
}

/// The painted hall: dusty picture, the restored one through the union of the revealed patches (no mask once
/// the hall is completed). `reveal` grows its patch from 0 over 1.2 s with a gold brush glow, a ring and sparks.
struct HallRevealStage: View {
    let dusty: UIImage
    let clean: UIImage
    let total: Int
    let done: Int
    let completed: Bool
    /// Patch already paid for whose reveal has not played yet (kept dusty until it does).
    var hiddenIndex: Int? = nil
    var reveal: MuseumReveal? = nil
    /// Painted object (decor_*) of the task whose patch is being revealed: it pops into the patch centre, then
    /// fades into the restored picture (review round 9: "the player must see the benches appear").
    var objectArt: String? = nil
    /// Paid finishes (luxury / premium) by patch index: a gold light pool and a twinkling glint stay on those
    /// patches for good (owner, build 76: "why should a player pay?" - the paid finish must look richer).
    var paid: [Int: DecorVariant] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grow: CGFloat = 1
    @State private var popArt: String?
    @State private var popIndex = 0
    @State private var popScale: CGFloat = 0.2
    @State private var popOpacity: Double = 0
    @State private var popBurst = 0
    @State private var playing: Int?
    @State private var fxIndex = 0
    @State private var burst = 0
    /// Camera push-in on the patch being revealed (1 = no zoom) and the dust puff before it.
    @State private var zoom: CGFloat = 1
    @State private var dust: CGFloat = 0
    @State private var dustOpacity: Double = 0

    var body: some View {
        GeometryReader { g in
            let size = g.size
            let patches = HallPatches.layout(count: total, in: size)
            ZStack {
                picture(dusty, size: size)
                if completed && playing == nil && hiddenIndex == nil {
                    picture(clean, size: size)
                } else if done > 0 {
                    picture(clean, size: size)
                        .mask(mask(patches, size: size))
                }
                ForEach(paidShown(patches), id: \.self) { k in
                    if let b = patches[k].first {
                        HallPaidGlint(premium: paid[k] == .premium, radius: b.solid)
                            .position(b.center)
                    }
                }
                if patches.indices.contains(fxIndex), let b = patches[fxIndex].first {
                    dustPuff(b)
                    effects(b)
                }
                if let popArt, patches.indices.contains(popIndex), let b = patches[popIndex].first {
                    objectPop(popArt, at: b, size: size)
                }
            }
            .frame(width: size.width, height: size.height)
            .scaleEffect(zoom, anchor: zoomAnchor(patches, size: size))
            .clipped()
        }
        .onAppear { start(reveal) }
        .onChange(of: reveal) { start($0) }
        .accessibilityHidden(true)
    }

    /// Done, paid patches whose glint shows (not the one still hidden / growing).
    private func paidShown(_ patches: [[HallPatch]]) -> [Int] {
        paid.keys.sorted().filter { k in
            k >= 0 && k < patches.count && (k < done || completed) && k != hiddenIndex && k != playing
        }
    }

    private func zoomAnchor(_ patches: [[HallPatch]], size: CGSize) -> UnitPoint {
        guard patches.indices.contains(fxIndex), let b = patches[fxIndex].first, size.width > 0, size.height > 0 else {
            return .center
        }
        return UnitPoint(x: min(1, max(0, b.center.x / size.width)), y: min(1, max(0, b.center.y / size.height)))
    }

    /// Grey-brown dust cloud blown off the patch as the reveal starts.
    private func dustPuff(_ b: HallPatch) -> some View {
        let side = max(80, b.solid * 1.6)
        return Group {
            if UIKitArt.has("dig_dust_2") {
                KitImage(name: "dig_dust_2")
            } else {
                RadialGradient(colors: [Color(white: 0.75).opacity(0.8), Color(white: 0.6).opacity(0.35), .clear],
                               center: .center, startRadius: 0, endRadius: side / 2)
            }
        }
        .frame(width: side, height: side)
        .scaleEffect(0.6 + dust)
        .opacity(dustOpacity)
        .position(b.center)
        .allowsHitTesting(false)
    }

    private func picture(_ ui: UIImage, size: CGSize) -> some View {
        Image(uiImage: ui).resizable().interpolation(.medium).scaledToFill()
            .frame(width: size.width, height: size.height)
            .clipped()
    }

    private func mask(_ patches: [[HallPatch]], size: CGSize) -> some View {
        ZStack {
            ForEach(0..<min(done, patches.count), id: \.self) { k in
                if k != hiddenIndex {
                    ForEach(Array(patches[k].enumerated()), id: \.offset) { _, b in
                        HallPatches.blob(b, scale: k == playing ? grow : 1)
                    }
                }
            }
            if completed {
                // The last patch: the whole hall comes alive with it.
                Rectangle().fill(Color.black)
                    .opacity(playing != nil ? Double(grow) : (hiddenIndex == nil ? 1 : 0))
            }
        }
        .frame(width: size.width, height: size.height)
    }

    /// Gold brush glow growing with the patch and fading out, a ring and sparks at its centre.
    private func effects(_ b: HallPatch) -> some View {
        ZStack {
            RadialGradient(colors: [Theme.goldLight.opacity(0.55), Theme.goldLight.opacity(0.18), .clear],
                           center: .center, startRadius: 0, endRadius: b.outer)
                .frame(width: b.outer * 2, height: b.outer * 2)
                .scaleEffect(playing != nil ? max(0.05, grow) : 1)
                .opacity(playing != nil ? Double(1 - grow) : 0)
            RingFlash(trigger: burst, color: Theme.goldLight)
                .frame(width: b.solid * 1.4, height: b.solid * 1.4)
            SparkBurst(trigger: burst, count: 22, color: Theme.goldLight, speed: 170)
                .frame(width: 12, height: 12)
        }
        .position(b.center)
        .allowsHitTesting(false)
    }

    /// The restored object's painted art, scaling in at the patch centre on a warm glow, with sparkles.
    private func objectPop(_ art: String, at b: HallPatch, size: CGSize) -> some View {
        let side = max(64, min(150, min(b.solid * 1.25, size.width * 0.42)))
        // Keep the object inside the stage even when the patch sits at its edge.
        let x = min(max(b.center.x, side * 0.6), max(side * 0.6, size.width - side * 0.6))
        let y = min(max(b.center.y, side * 0.6), max(side * 0.6, size.height - side * 0.6))
        return ZStack {
            RadialGradient(colors: [Theme.goldLight.opacity(0.65), Theme.goldLight.opacity(0.2), .clear],
                           center: .center, startRadius: 0, endRadius: side * 0.75)
                .frame(width: side * 1.5, height: side * 1.5)
            KitImage(name: art)
                .frame(width: side, height: side)
                .shadow(color: .black.opacity(0.45), radius: 6, y: 4)
                .shadow(color: Theme.goldLight.opacity(0.7), radius: 10)
            SparkBurst(trigger: popBurst, count: 18, color: Theme.goldLight, speed: 150)
                .frame(width: 12, height: 12)
        }
        .scaleEffect(popScale)
        .opacity(popOpacity)
        .position(x: x, y: y)
        .allowsHitTesting(false)
    }

    private func startPop(_ r: MuseumReveal) {
        guard let art = objectArt, UIKitArt.has(art) else { return }
        popArt = art
        popIndex = r.index
        popScale = 0.2
        popOpacity = 0
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            guard popArt == art, popIndex == r.index else { return }
            popBurst += 1
            withAnimation(.spring(response: 0.45, dampingFraction: 0.55)) {
                popScale = 1
                popOpacity = 1
            }
        }
        // ~1.5 s on screen, then it melts into the restored picture.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.75) {
            guard popArt == art, popIndex == r.index else { return }
            withAnimation(.easeIn(duration: 0.6)) {
                popScale = 0.85
                popOpacity = 0
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.45) {
            if popArt == art, popIndex == r.index, popOpacity == 0 { popArt = nil }
        }
    }

    private func start(_ r: MuseumReveal?) {
        // Only a reveal that started just now (a page re-created later must not replay it).
        guard let r, r.index >= 0, r.index < max(1, total), Date().timeIntervalSince(r.at) < 0.6 else { return }
        Story.hallOpened(r.roomId)   // the hall's "open" story beat, when this was its last patch
        guard !reduceMotion else { return }
        fxIndex = r.index
        playing = r.index
        grow = 0
        dust = 0
        dustOpacity = 0.95
        startPop(r)
        // The camera leans in on the patch, a dust puff blows off, then the patch wipes clean from its centre.
        withAnimation(.easeInOut(duration: 0.45)) { zoom = 1.16 }
        withAnimation(.easeOut(duration: 0.8)) {
            dust = 1.1
            dustOpacity = 0
        }
        // Next run loop: the patch is laid out at 0 first, so the growth animates from there.
        DispatchQueue.main.async {
            burst += 1
            withAnimation(.easeOut(duration: 1.2)) { grow = 1 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.35) {
            if playing == r.index { playing = nil }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.9) {
            withAnimation(.easeInOut(duration: 0.6)) { zoom = 1 }
        }
    }
}

/// Task screen: a small picture of the hall as it is now, with the patch this task restores shown restored and
/// circled with a dashed gold ring (same layout as the home hall).
struct HallRevealPreview: View {
    let roomId: String
    let index: Int
    let total: Int
    let done: Int
    var height: CGFloat = 124

    var body: some View {
        if let dusty = UIKitArt.image("hall_\(roomId)_dusty"), let clean = UIKitArt.image("hall_\(roomId)_restored") {
            let screen = HallRevealPreview.stageAspect
            let visibleW = height * screen
            // Home lays the hall out 12 % wider than the screen (parallax), clipped to the screen.
            let stage = CGSize(width: visibleW * 1.12, height: height)
            let patches = HallPatches.layout(count: max(1, total), in: stage)
            let shown = (0..<min(max(0, done), patches.count)).filter { $0 != index }
            ZStack {
                Image(uiImage: dusty).resizable().interpolation(.medium).scaledToFill()
                    .frame(width: stage.width, height: stage.height)
                    .clipped()
                Image(uiImage: clean).resizable().interpolation(.medium).scaledToFill()
                    .frame(width: stage.width, height: stage.height)
                    .clipped()
                    .mask(
                        ZStack {
                            ForEach(shown, id: \.self) { k in
                                ForEach(Array(patches[k].enumerated()), id: \.offset) { _, b in HallPatches.blob(b) }
                            }
                            if patches.indices.contains(index) {
                                ForEach(Array(patches[index].enumerated()), id: \.offset) { _, b in HallPatches.blob(b) }
                            }
                        }
                        .frame(width: stage.width, height: stage.height)
                    )
                if patches.indices.contains(index) {
                    ForEach(Array(patches[index].enumerated()), id: \.offset) { _, b in
                        Circle()
                            .strokeBorder(Theme.goldLight, style: StrokeStyle(lineWidth: 2, dash: [5, 3]))
                            .shadow(color: .black.opacity(0.6), radius: 1.5)
                            .frame(width: b.solid * 1.6, height: b.solid * 1.6)
                            .position(b.center)
                    }
                }
            }
            .frame(width: stage.width, height: stage.height)
            .frame(width: visibleW, height: height)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.goldDark, lineWidth: 1.5))
            .accessibilityHidden(true)
        }
    }

    /// Width / height of the home hall stage (the screen).
    static var stageAspect: CGFloat {
        let s = HallPatches.screenSize
        return max(0.3, min(1.2, s.width / s.height))
    }

    static func hasArt(_ roomId: String) -> Bool {
        UIKitArt.has("hall_\(roomId)_dusty") && UIKitArt.has("hall_\(roomId)_restored")
    }
}

/// A paid finish in the hall: a warm gold light pool on its patch and a glint that twinkles slowly (rainbow-tinted
/// for premium). One implicit repeat animation per glint; static with Reduce Motion.
struct HallPaidGlint: View {
    let premium: Bool
    let radius: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var on = false

    var body: some View {
        let r = max(40, min(160, radius))
        let tint = premium ? Theme.purple : Theme.goldLight
        ZStack {
            RadialGradient(colors: [tint.opacity(0.32), tint.opacity(0.10), .clear],
                           center: .center, startRadius: 0, endRadius: r)
                .frame(width: r * 2, height: r * 2)
                .blendMode(.screen)
                .opacity(on ? 1 : 0.55)
            glint(size: 30)
                .offset(x: -r * 0.28, y: -r * 0.22)
                .scaleEffect(on ? 1 : 0.55)
                .opacity(on ? 1 : 0.35)
            glint(size: 20)
                .offset(x: r * 0.3, y: r * 0.12)
                .scaleEffect(on ? 0.6 : 1)
                .opacity(on ? 0.4 : 1)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { if reduceMotion { on = true } }
        .decorLoop(start: {
            // Next run loop, so the repeat never catches the first layout (the glint would drift).
            DispatchQueue.main.async {
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { on = true }
            }
        }, stop: { on = true })
    }

    @ViewBuilder private func glint(size: CGFloat) -> some View {
        if !premium, UIKitArt.has("hall_glint_gold") {
            // Painted gold 4-point glint with its own warm halo (prompt 413); premium keeps the tinted sparkle.
            KitImage(name: "hall_glint_gold").frame(width: size * 1.3, height: size * 1.3)
        } else if UIKitArt.has("it_sparkle") {
            KitImage(name: "it_sparkle").frame(width: size, height: size)
                .shadow(color: (premium ? Theme.purple : Theme.goldLight).opacity(0.9), radius: 6)
        } else {
            PaintedGlyph(systemName: "sparkle").font(.system(size: size * 0.8, weight: .bold))
                .foregroundColor(premium ? Theme.purple : Theme.goldLight)
        }
    }
}

/// Task popup: the part of the hall this task restores, before (dusty) -> after (restored), as two square crops
/// centred on the task's patch (same patch layout as the home hall).
struct HallBeforeAfter: View {
    let roomId: String
    let index: Int
    let total: Int
    var side: CGFloat = 104

    var body: some View {
        if let dusty = UIKitArt.image("hall_\(roomId)_dusty"), let clean = UIKitArt.image("hall_\(roomId)_restored") {
            // The home stage (screen aspect, 12 % wider for the parallax), scaled so a patch fills most of a crop.
            let h = side * 2.1
            let stage = CGSize(width: h * HallRevealPreview.stageAspect * 1.12, height: h)
            let patches = HallPatches.layout(count: max(1, total), in: stage)
            let c = patches.indices.contains(index) ? (patches[index].first?.center ?? CGPoint(x: stage.width / 2, y: stage.height / 2))
                : CGPoint(x: stage.width / 2, y: stage.height / 2)
            // Offset that centres the patch, clamped so the crop never leaves the picture.
            let ox = min(0, max(side - stage.width, side / 2 - c.x))
            let oy = min(0, max(side - stage.height, side / 2 - c.y))
            HStack(spacing: 6) {
                crop(dusty, stage: stage, ox: ox, oy: oy, restored: false)
                Group {
                    if UIKitArt.has("board_arrow") {
                        // The painted arrow points up; turned to read "before -> after" (Igor build 103).
                        KitImage(name: "board_arrow").frame(width: 26, height: 26).rotationEffect(.degrees(90))
                    } else {
                        Image(systemName: "arrow.right").font(.system(size: 20, weight: .black)).foregroundColor(Theme.goldDark)
                    }
                }
                .flipsForRightToLeftLayoutDirection(true)
                crop(clean, stage: stage, ox: ox, oy: oy, restored: true)
            }
            .accessibilityHidden(true)
        }
    }

    private func crop(_ ui: UIImage, stage: CGSize, ox: CGFloat, oy: CGFloat, restored: Bool) -> some View {
        Image(uiImage: ui).resizable().interpolation(.medium).scaledToFill()
            .frame(width: stage.width, height: stage.height)
            .clipped()
            .offset(x: ox, y: oy)
            .frame(width: side, height: side, alignment: .topLeading)
            .clipped()
            .environment(\.layoutDirection, .leftToRight)
            .overlay(alignment: .bottomTrailing) {
                if restored {
                    Group {
                        if UIKitArt.has("hall_glint_gold") { KitImage(name: "hall_glint_gold") }
                        else if UIKitArt.has("it_sparkle") { KitImage(name: "it_sparkle") }
                        else { PaintedGlyph(systemName: "sparkle").foregroundColor(Theme.goldLight) }
                    }
                    .frame(width: 22, height: 22)
                    .padding(4)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(restored ? Theme.goldLight : Theme.goldDark, lineWidth: restored ? 3 : 1.5))
            .shadow(color: restored ? Theme.goldLight.opacity(0.6) : .clear, radius: 6)
            .saturation(restored ? 1 : 0.75)
    }
}

// MARK: - "Hall opened" reward (round 14)

/// The reward of a finished hall (RC `museum_room_done_reward`: 300 coins, 10 gems, a rare pack, 25 blestki;
/// every third hall adds a gold pack). `Museum.perform` only marks the hall as waiting; the reward is granted
/// when the "Hall opened" scene (RoomOpenedScene) closes, so `RewardFlight` flies the coins and gems from the
/// "Hooray!" button to the home counters. A kill in between loses nothing: `Museum.settleRoomRewards` pays at
/// the next launch. Halls finished before round 14 were paid by the old rule and get nothing again.
@MainActor
enum HallOpenReward {
    /// Pause between the scene's close and the grant: the overlay fades for 0.2 s, and a flight starts only
    /// over the uncovered home screen.
    static let grantDelay: TimeInterval = 0.3

    /// Icons of the scene's reward plate.
    static func items(roomId: String) -> [RewardItem] {
        Museum.shared.roomReward(roomId).displayItems
    }

    /// The player closed the scene of `roomId`. Other moments of a finished hall (the story beat) start here.
    static func sceneClosed(roomId: String) {
        let museum = Museum.shared
        guard museum.isRoomRewardPending(roomId) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + grantDelay) {
            guard let reward = museum.claimRoomReward(roomId) else { return }
            // Packs and blestki have no counter on the home screen: one soft chime for them.
            if reward.packs.values.reduce(0, +) > 0 || reward.blestki > 0 {
                SoundEngine.shared.play(.coin, volume: 0.6)
            }
        }
    }
}
