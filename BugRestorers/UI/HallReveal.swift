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
                if patches.indices.contains(fxIndex), let b = patches[fxIndex].first {
                    effects(b)
                }
                if let popArt, patches.indices.contains(popIndex), let b = patches[popIndex].first {
                    objectPop(popArt, at: b, size: size)
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
        .onAppear { start(reveal) }
        .onChange(of: reveal) { start($0) }
        .accessibilityHidden(true)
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
        guard !reduceMotion else { return }
        fxIndex = r.index
        playing = r.index
        grow = 0
        startPop(r)
        // Next run loop: the patch is laid out at 0 first, so the growth animates from there.
        DispatchQueue.main.async {
            burst += 1
            withAnimation(.easeOut(duration: 1.2)) { grow = 1 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.35) {
            if playing == r.index { playing = nil }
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
