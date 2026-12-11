//
//  BugSprites.swift
//  UI
//
//  Hand-painted bug sprites (Gemini art -> tools/build_game_sprites.py -> Resources/Sprites).
//  All frames of one id share one 256 px square, anchor = image centre, the bug faces RIGHT (side view).
//  `sprites.json` lists which ids/poses exist; anything missing falls back to the vector `BugPainter`.
//  Ids: species raw value ("ant", "longhorn", ...) or a skin id ("leg_starry_ant").
//

import SwiftUI
import UIKit

enum BugSprites {

    // MARK: Manifest + image cache

    private static let manifest: [String: Set<String>] = {
        let url = Bundle.main.url(forResource: "sprites", withExtension: "json", subdirectory: "Sprites")
            ?? Bundle.main.url(forResource: "sprites", withExtension: "json")
        guard let url, let data = try? Data(contentsOf: url),
              let raw = try? JSONDecoder().decode([String: [String]].self, from: data) else { return [:] }
        return raw.mapValues(Set.init)
    }()

    private static let lock = NSLock()
    private static var cache: [String: Image] = [:]
    private static var missing: Set<String> = []

    /// Sprite art exists for this id (at least the master frame).
    static func has(_ id: String) -> Bool { manifest[id]?.contains("master") == true }

    static func has(_ id: String, pose: String) -> Bool { manifest[id]?.contains(pose) == true }

    /// Sprite id for a bug: its skin when that skin has painted art, else the species.
    static func id(species: Species, skin: SkinDef?) -> String? {
        if let skin {
            if has(skin.id) { return skin.id }
            // dated ids ("myth_leonardo_2027") share art with the base id
            let base = skin.id.split(separator: "_").dropLast().joined(separator: "_")
            if !base.isEmpty, has(base) { return base }
            return nil   // a skin without painted art keeps the vector look + its overlay
        }
        return has(species.rawValue) ? species.rawValue : nil
    }

    /// Frame image; a missing pose falls back to the master frame.
    static func image(_ id: String, pose: String) -> Image? {
        let p = has(id, pose: pose) ? pose : "master"
        let name = "\(id)_\(p)"
        lock.lock()
        if let img = cache[name] { lock.unlock(); return img }
        if missing.contains(name) { lock.unlock(); return nil }
        lock.unlock()
        // Loaded and decoded outside the lock (a background prewarm never blocks a main-thread lookup);
        // decoded once here, so Core Animation does not decode the PNG on the main thread at first draw.
        let raw = UIImage(named: name) ?? UIImage(named: "Sprites/\(name)")
            ?? Bundle.main.path(forResource: name, ofType: "png", inDirectory: "Sprites").flatMap(UIImage.init(contentsOfFile:))
        lock.lock(); defer { lock.unlock() }
        guard let raw else { missing.insert(name); return nil }
        if let img = cache[name] { return img }
        let img = Image(uiImage: raw.preparingForDisplay() ?? raw)
        cache[name] = img
        return img
    }

    /// Poses a level draws (walk cycle + bite frames).
    static let gamePoses = ["master", "run_0", "run_1", "bite_0", "bite_1", "bite_2"]

    /// Loads + decodes the frames of these sprite ids (call off the main thread before a level shows).
    static func prewarm(ids: [String]) {
        for id in ids where has(id) {
            for pose in gamePoses { _ = image(id, pose: pose) }
        }
    }

    // MARK: Pose helpers

    /// Walk cycle run_0, master, run_1, master. `lift` raises the in-between master frame (body bob).
    /// The bob is a smooth sine (not a step per frame), so the body glides while the legs switch:
    /// a stepped 2.5% jump on every other frame read as lag on device (Igor, Dec 9).
    static func walkPose(_ t: Double, fps: Double = 9) -> (pose: String, lift: CGFloat) {
        let lift = CGFloat(0.012 * abs(sin(Double.pi * t * fps / 2)))
        switch Int((t * fps).rounded(.down)) & 3 {
        case 0: return ("run_0", lift)
        case 1: return ("master", lift)
        case 2: return ("run_1", lift)
        default: return ("master", lift)
        }
    }

    /// Jaw 0 (shut) ... 1 (wide) -> bite frame.
    static func bitePose(jaw: CGFloat) -> String {
        jaw > 0.66 ? "bite_0" : (jaw > 0.33 ? "bite_1" : "bite_2")
    }

    /// Idle: master with a blink (idle_1) for 0.12 s every ~3.7 s.
    static func idlePose(_ t: Double, seed: Double = 0) -> String {
        (t + seed).truncatingRemainder(dividingBy: 3.7) < 0.12 ? "idle_1" : "master"
    }

    // MARK: Colour variants (album card looks)

    /// Album cards recolour a species (CardArt.shell). The painted sprite keeps its shading,
    /// only the hue is turned from the default shell colour to the card's.
    static func hueShift(species: Species, art: CardArt) -> Angle {
        let base = species.defaultArt.shell
        guard art.shell.lowercased() != base.lowercased(),
              let h0 = hue(base), let h1 = hue(art.shell) else { return .zero }
        var d = h1 - h0
        if d > 0.5 { d -= 1 }
        if d < -0.5 { d += 1 }
        return .degrees(d * 360)
    }

    private static func hue(_ hex: String) -> Double? {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        let c = UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                        blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        var h: CGFloat = 0, sat: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getHue(&h, saturation: &sat, brightness: &b, alpha: &a)
        return sat < 0.12 ? nil : Double(h)
    }

    // MARK: Drawing

    /// Draws a frame centred in `rect` (square fit). Returns false when there is no art (caller draws the vector bug).
    /// - flip: face left instead of right.
    /// - tilt: small nose-up / nose-down lean (positive = nose down when facing right).
    /// - stretch: squash & stretch, x = along the heading.
    @discardableResult
    static func draw(_ context: GraphicsContext, id: String, pose: String, in rect: CGRect,
                     flip: Bool = false, tilt: Angle = .zero, stretch: CGSize = CGSize(width: 1, height: 1),
                     lift: CGFloat = 0, hue: Angle = .zero, golden: Bool = false, glow: Bool = false,
                     opacity: Double = 1) -> Bool {
        guard let img = image(id, pose: pose) else { return false }
        var ctx = context
        if opacity < 1 { ctx.opacity = opacity }
        let s = min(rect.width, rect.height)
        let c = CGPoint(x: rect.midX, y: rect.midY)

        // soft contact shadow (stays on the ground while the body bobs)
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - s * 0.3, y: c.y + s * 0.34, width: s * 0.6, height: s * 0.08)),
                 with: .color(Color.black.opacity(0.16)))
        if glow || golden {
            let gc = golden ? Theme.goldLight : Theme.cream
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - s * 0.52, y: c.y - s * 0.52, width: s * 1.04, height: s * 1.04)),
                     with: .radialGradient(Gradient(colors: [gc.opacity(0.6), gc.opacity(0)]),
                                           center: c, startRadius: 0, endRadius: s * 0.52))
        }

        ctx.translateBy(x: c.x, y: c.y - s * lift)
        if tilt != .zero { ctx.rotate(by: .radians(flip ? -tilt.radians : tilt.radians)) }
        ctx.scaleBy(x: (flip ? -1 : 1) * stretch.width, y: stretch.height)
        if hue != .zero { ctx.addFilter(.hueRotation(hue)) }
        if golden {
            ctx.addFilter(.saturation(0.35))
            ctx.addFilter(.colorMultiply(Theme.goldLight))
        }
        ctx.draw(img, in: CGRect(x: -s / 2, y: -s / 2, width: s, height: s))
        return true
    }
}

/// A sprite bug as a SwiftUI view with idle blink; falls back to the vector `BugShape`.
struct SpriteBugView: View {
    @Environment(\.decorPaused) private var decorPaused
    @Environment(\.decorFPSScale) private var decorFPSScale
    let species: Species
    var art: CardArt? = nil
    var skin: SkinDef? = nil
    var golden: Bool = false
    var pose: String? = nil
    var animated = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let id = BugSprites.id(species: species, skin: skin) {
            let look = art ?? species.defaultArt
            TimelineView(.animation(minimumInterval: 1.0 / (12 * decorFPSScale), paused: reduceMotion || !animated || pose != nil || decorPaused)) { tl in
                Canvas { ctx, size in
                    let t = tl.date.timeIntervalSinceReferenceDate
                    let p = pose ?? (animated && !reduceMotion ? BugSprites.idlePose(t, seed: Double(species.rawValue.count)) : "master")
                    BugSprites.draw(ctx, id: id, pose: p, in: CGRect(origin: .zero, size: size),
                                    hue: skin == nil ? BugSprites.hueShift(species: species, art: look) : .zero,
                                    golden: golden, glow: look.glow)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .accessibilityLabel(Text(species.displayName))
        } else {
            BugShape(species: species, art: art, golden: golden)
        }
    }
}
