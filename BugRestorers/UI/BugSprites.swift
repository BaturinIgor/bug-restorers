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

    /// Sprite id for a bug: its skin when that skin has painted art of this species, else the species.
    static func id(species: Species, skin: SkinDef?) -> String? {
        if let skin {
            // A skin's own art is drawn only on its own species (a skin worn by another species, e.g. a
            // multi-species dated skin, is the species sprite tinted to the skin's shell: SkinPainter).
            guard skin.species == species.rawValue else { return nil }
            for candidate in datedIds(skin.id) where has(candidate) { return candidate }
            return nil   // a skin without painted art keeps the vector look + its overlay
        }
        return has(species.rawValue) ? species.rawValue : nil
    }

    /// `id` and its bases with the trailing numeric segments stripped one by one: dated ids share art with
    /// the base id ("myth_leonardo_2027_12" -> ["myth_leonardo_2027_12", "myth_leonardo_2027", "myth_leonardo"]).
    static func datedIds(_ id: String) -> [String] {
        var out = [id]
        var parts = id.split(separator: "_")
        while parts.count > 1, let last = parts.last, last.allSatisfy(\.isNumber) {
            parts.removeLast()
            out.append(parts.joined(separator: "_"))
        }
        return out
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
        let loaded = loadRaw(name)
        // Review round 13: walk / bite frames are fitted to the master frame (same body height, same bottom centre),
        // so the bug no longer pulses 10-19 % in size when the frames switch. Code-only, cached with the frame.
        let raw = p == "master" ? loaded : loaded.map { normalized($0, id: id) }
        lock.lock(); defer { lock.unlock() }
        guard let raw else { missing.insert(name); return nil }
        if let img = cache[name] { return img }
        let img = Image(uiImage: raw.preparingForDisplay() ?? raw)
        cache[name] = img
        return img
    }

    private static func loadRaw(_ name: String) -> UIImage? {
        UIImage(named: name) ?? UIImage(named: "Sprites/\(name)")
            ?? Bundle.main.path(forResource: name, ofType: "png", inDirectory: "Sprites").flatMap(UIImage.init(contentsOfFile:))
    }

    /// Opaque bounding box of each id's master frame, in points of the frame (nil entry = no usable master).
    private static var masterBounds: [String: CGRect?] = [:]

    private static func masterBox(_ id: String) -> CGRect? {
        lock.lock()
        if let b = masterBounds[id] { lock.unlock(); return b }
        lock.unlock()
        let box = loadRaw("\(id)_master").flatMap { opaqueBounds($0) }
        lock.lock()
        masterBounds[id] = .some(box)
        lock.unlock()
        return box
    }

    /// Bounding box (points, top-left origin) of the pixels with alpha above ~6 %.
    static func opaqueBounds(_ image: UIImage) -> CGRect? {
        guard let cg = image.cgImage else { return nil }
        let w = cg.width, h = cg.height
        guard w > 0, h > 0 else { return nil }
        var alpha = [UInt8](repeating: 0, count: w * h)
        let drawn: Bool = alpha.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }
        var minX = w, minY = h, maxX = -1, maxY = -1
        for y in 0..<h {
            let row = y * w
            for x in 0..<w where alpha[row + x] > 16 {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        // memory row 0 is the top row of the image
        let k = 1 / max(1, image.scale)
        return CGRect(x: CGFloat(minX) * k, y: CGFloat(minY) * k,
                      width: CGFloat(maxX - minX + 1) * k, height: CGFloat(maxY - minY + 1) * k)
    }

    /// Scale and offset that put a pose's opaque box on the master's: same height, same bottom centre.
    static func fit(pose: CGRect, master: CGRect) -> (scale: CGFloat, offset: CGPoint) {
        guard pose.height > 0, master.height > 0 else { return (1, .zero) }
        let k = min(1.25, max(0.8, master.height / pose.height))
        return (k, CGPoint(x: master.midX - pose.midX * k, y: master.maxY - pose.maxY * k))
    }

    /// The pose frame redrawn so its body matches the master frame (no change when it already does).
    private static func normalized(_ raw: UIImage, id: String) -> UIImage {
        guard let master = masterBox(id), let box = opaqueBounds(raw) else { return raw }
        let f = fit(pose: box, master: master)
        if abs(f.scale - 1) < 0.02 && abs(f.offset.x) < 0.5 && abs(f.offset.y) < 0.5 { return raw }
        let format = UIGraphicsImageRendererFormat()
        format.scale = raw.scale
        format.opaque = false
        let size = raw.size
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            raw.draw(in: CGRect(x: f.offset.x, y: f.offset.y, width: size.width * f.scale, height: size.height * f.scale))
        }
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

    /// Idle pose: always the master frame. Dec 19 (Igor): swapping to the `idle_1` blink frame for 0.12 s read
    /// as a jerk; idle life is motion of the whole sprite (breathing / sway transforms) instead.
    static func idlePose(_ t: Double, seed: Double = 0) -> String { "master" }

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

/// A sprite bug as a SwiftUI view (master frame, or a fixed `pose`); falls back to the vector `BugShape`.
/// Static: no blink frame swap (it jerked), so no TimelineView either. `animated` is kept for callers.
struct SpriteBugView: View {
    let species: Species
    var art: CardArt? = nil
    var skin: SkinDef? = nil
    var golden: Bool = false
    var pose: String? = nil
    var animated = true

    var body: some View {
        if let id = BugSprites.id(species: species, skin: skin) {
            let look = art ?? species.defaultArt
            Canvas { ctx, size in
                BugSprites.draw(ctx, id: id, pose: pose ?? "master", in: CGRect(origin: .zero, size: size),
                                hue: skin == nil ? BugSprites.hueShift(species: species, art: look) : .zero,
                                golden: golden, glow: look.glow)
            }
            .aspectRatio(1, contentMode: .fit)
            .accessibilityLabel(Text(species.displayName))
        } else {
            BugShape(species: species, art: art, golden: golden)
        }
    }
}
