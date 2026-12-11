//
//  UIKitArt.swift
//  UI kit v2 (Gemini prompts 202-225, tools/build_ui_kit.py -> Resources/UIArt): 9-slice panels, pill buttons,
//  round buttons, ribbons, stars, toggles, badges, wallpaper. Every view falls back to the old code-drawn look
//  when its PNG is missing, so a build without the art still works.
//

import SwiftUI
import UIKit

enum UIKitArt {
    /// Cached UIImage at a given scale (px per point) so 9-slice caps have a fixed size in points. Thread-safe.
    /// Bounded (NSCache, cost = decoded bytes): the decoded UI kit + backgrounds + hall paintings are > 600 MB
    /// in total, so an unbounded dictionary grew until iOS killed the app on long sessions.
    private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.totalCostLimit = 160 * 1_024 * 1_024
        return c
    }()
    /// Decoded source bitmaps by name (shared by the per-scale UIImages).
    private static let decoded: NSCache<NSString, CGImageBox> = {
        let c = NSCache<NSString, CGImageBox>()
        c.totalCostLimit = 160 * 1_024 * 1_024
        return c
    }()
    private final class CGImageBox { let image: CGImage; init(_ i: CGImage) { image = i } }
    private static var missing: Set<String> = []
    private static var present: Set<String> = []
    private static let lock = NSLock()

    private static func cost(_ cg: CGImage) -> Int { cg.bytesPerRow * cg.height }

    static func image(_ name: String, scale: CGFloat = 1) -> UIImage? {
        let key = "\(name)@\(scale)" as NSString
        if let c = cache.object(forKey: key) { return c }
        lock.lock()
        let isMissing = missing.contains(name)
        lock.unlock()
        if isMissing { return nil }
        // Load + decode off any lock (a background prewarm never blocks the main thread); the decoded bitmap is
        // shared by every scale, so the PNG is not decoded again at first draw while it stays cached.
        let cg = decoded.object(forKey: name as NSString)?.image
            ?? load(name).flatMap { ($0.preparingForDisplay() ?? $0).cgImage }
        guard let cg else {
            lock.lock(); missing.insert(name); lock.unlock()
            return nil
        }
        decoded.setObject(CGImageBox(cg), forKey: name as NSString, cost: cost(cg))
        let ui = UIImage(cgImage: cg, scale: scale, orientation: .up)
        cache.setObject(ui, forKey: key, cost: cost(cg) / 8)   // shares the bitmap; small bookkeeping cost
        lock.lock(); present.insert(name); lock.unlock()
        return ui
    }

    /// Whether the art exists, without decoding it (bundle lookup, remembered).
    static func has(_ name: String) -> Bool {
        lock.lock()
        if present.contains(name) { lock.unlock(); return true }
        if missing.contains(name) { lock.unlock(); return false }
        lock.unlock()
        let found = ["png", "jpg"].contains { ext in
            Bundle.main.path(forResource: name, ofType: ext, inDirectory: "UIArt") != nil
                || Bundle.main.path(forResource: name, ofType: ext) != nil
        }
        lock.lock()
        if found { present.insert(name) } else { missing.insert(name) }
        lock.unlock()
        return found
    }

    /// Source size in pixels.
    static func pixelSize(_ name: String) -> CGSize? { image(name).map { $0.size } }

    private static func load(_ name: String) -> UIImage? {
        for ext in ["png", "jpg"] {
            if let p = Bundle.main.path(forResource: name, ofType: ext, inDirectory: "UIArt") ?? Bundle.main.path(forResource: name, ofType: ext),
               let ui = UIImage(contentsOfFile: p) { return ui }
        }
        return nil
    }

}

/// A 9-slice image: `caps` in source pixels, `scale` source pixels per point.
struct SlicedArt: View {
    let name: String
    var caps: EdgeInsets
    var scale: CGFloat = 2

    var body: some View {
        if let ui = UIKitArt.image(name, scale: scale) {
            Image(uiImage: ui)
                .resizable(capInsets: EdgeInsets(top: caps.top / scale, leading: caps.leading / scale,
                                                 bottom: caps.bottom / scale, trailing: caps.trailing / scale),
                           resizingMode: .stretch)
                .interpolation(.high)
        }
    }
}

/// Horizontal pill (button, bar, ribbon): the height decides the scale, the round ends keep their shape.
struct PillArt: View {
    let name: String
    /// End cap as a fraction of the image height (0.5 = a perfect half circle).
    var capOfHeight: CGFloat = 0.5

    var body: some View {
        GeometryReader { geo in
            if let px = UIKitArt.pixelSize(name), geo.size.height > 0 {
                let s = px.height / geo.size.height
                let cap = px.height * capOfHeight
                SlicedArt(name: name, caps: EdgeInsets(top: 1, leading: cap, bottom: 1, trailing: cap), scale: max(0.5, s))
            }
        }
    }
}

// MARK: - Kit pieces

enum KitPanel {
    case popup, small

    var name: String { self == .popup ? "ui_panel_popup" : "ui_panel_small" }
    var caps: EdgeInsets { self == .popup ? EdgeInsets(top: 96, leading: 96, bottom: 96, trailing: 96)
                                          : EdgeInsets(top: 44, leading: 44, bottom: 44, trailing: 44) }
    var scale: CGFloat { self == .popup ? 2.6 : 2.2 }
    /// Content inset so text never sits on the wooden border.
    var contentInset: CGFloat { self == .popup ? 28 : 16 }
}

extension View {
    /// Wooden panel from the UI kit (falls back to the cream panel).
    @ViewBuilder
    func kitPanel(_ kind: KitPanel = .small, padding: CGFloat = Theme.padding) -> some View {
        if UIKitArt.has(kind.name) {
            self
                .padding(padding + kind.contentInset * 0.5)
                .background(SlicedArt(name: kind.name, caps: kind.caps, scale: kind.scale))
                .shadow(color: Color.black.opacity(0.35), radius: 6, x: 0, y: 4)
        } else {
            self.creamPanel(padding: padding)
        }
    }
}

extension View {
    /// Glossy coloured card (UIArt panel_gold / panel_blue / panel_purple / panel_green, corner pieces kept by
    /// the 9-slice caps); falls back to the cream panel when the art is missing.
    @ViewBuilder
    func colorPanel(_ name: String, padding: CGFloat = Theme.padding) -> some View {
        if UIKitArt.has(name) {
            self
                .padding(padding + 6)
                .background(SlicedArt(name: name, caps: EdgeInsets(top: 80, leading: 80, bottom: 80, trailing: 80), scale: 3)
                    .shadow(color: Color.black.opacity(0.3), radius: 5, x: 0, y: 3))
        } else {
            self.creamPanel(padding: padding)
        }
    }
}

/// Button face art per kind (nil = keep the code-drawn gradient).
extension ButtonKind {
    var artName: String? {
        switch self {
        case .primary, .gold: return "ui_btn_orange"
        case .green: return "ui_btn_green"
        case .blue: return "ui_btn_blue"
        case .secondary: return "ui_btn_gray"
        case .red: return nil
        }
    }
}

/// Round art buttons for the common icons; others keep the SF symbol on the gold disc.
enum KitRound {
    static func art(for systemName: String, kind: ButtonKind) -> (name: String, showsSymbol: Bool)? {
        switch systemName {
        case "xmark": return ("ui_round_close", false)
        case "chevron.left", "chevron.backward", "arrow.left", "arrow.backward": return ("ui_round_back", false)
        case "play.fill": return ("ui_round_play", false)
        case "gearshape.fill" where UIKitArt.has("ic_settings"): return ("ic_settings", false)
        case "pause.fill" where UIKitArt.has("ui_round_pause"): return ("ui_round_pause", false)
        default: return kind == .gold ? ("ui_round_gold", true) : nil
        }
    }
}

/// Central SF Symbol -> painted UIArt map: every view that still takes an SF name (PrimaryButton, SymbolArt,
/// InfoPill, TimerLabel, PaintedGlyph) shows this art instead of the system glyph when the PNG exists.
/// Unmapped names keep the SF glyph (listed in reports/sf_symbols_left.md for new art).
enum KitSymbol {
    static func art(_ systemName: String) -> String? {
        switch systemName {
        // Art sheets 424-425 (Dec 11): the last visible SF Symbols.
        case "arrow.counterclockwise", "arrow.clockwise", "arrow.uturn.backward.circle.fill", "arrow.counterclockwise.circle.fill": return "ic_retry"
        case "square.and.arrow.up", "square.and.arrow.up.fill": return "ic_share"
        case "door.left.hand.open", "rectangle.portrait.and.arrow.right": return "ic_exit"
        case "pause.fill", "pause.circle.fill": return "ui_round_pause"
        case "plus", "plus.circle.fill": return "ui_round_plus"
        case "drop.fill", "drop.circle.fill": return "gh_icon_water"
        case "hammer.fill": return "ic_hammer"
        case "hand.point.up.left.fill", "hand.point.up.left": return "ui_hand_pointer"
        case "info.circle.fill", "info.circle": return "ic_info"
        case "bolt.fill": return "ic_combo"
        case "exclamationmark.triangle.fill": return "ic_warning"
        case "tshirt.fill": return "ic_outfit"
        case "theatermasks.fill", "suit.club.fill": return "ic_joker"
        case "party.popper.fill": return "ic_party"
        case "wand.and.stars", "paintbrush.fill": return "ic_magic"
        case "camera.fill", "camera.macro", "camera": return "ic_camera"
        case "hand.tap.fill": return "ic_tap"
        case "hand.raised.fill": return "ic_mercy"
        case "rectangle.stack.badge.minus": return "it_pack_empty"
        case "star.leadinghalf.filled": return "ui_star_half"
        case "star.slash.fill", "star.slash": return "ui_star_gone"
        case "questionmark.circle.fill": return "it_booster_random"
        case "rectangle.portrait.fill": return "it_card"
        case "leaf.fill": return "gh_icon_seed"
        case "eye.fill", "eye": return "ic_eye"
        case "lock.fill", "lock": return "ic_lock"
        case "checkmark", "checkmark.circle.fill", "checkmark.seal.fill": return "ic_check"
        case "gift.fill", "gift": return "it_icon_gift"
        case "crown.fill", "crown": return "it_icon_crown"
        case "star.fill", "star.circle.fill": return "ui_star_gold"
        case "heart.fill", "bolt.heart.fill": return "it_heart"
        case "infinity": return "it_heart_infinite"
        case "play.fill", "chevron.right.circle.fill": return "ic_play"
        case "hourglass": return "it_boost_undo_hourglass"
        case "play.rectangle.fill": return "it_icon_ad_clapper"
        case "clock.fill": return "ui_badge_clock"
        case "calendar", "calendar.badge.clock": return "ic_calendar"
        case "cart.fill": return "ic_shop"
        case "gearshape.fill": return "ic_settings"
        case "sparkle", "sparkles": return "it_sparkle"
        case "trophy.fill", "gamecontroller.fill": return "it_icon_trophy"
        case "medal.fill": return "fame_medal_gold"
        case "rosette": return "medal_trophy"
        case "shippingbox.fill": return "ui_chest_wood"
        case "shippingbox", "shippingbox.circle.fill", "shippingbox.and.arrow.backward.fill": return "ui_chest_wood_open"
        case "rectangle.stack.fill": return "it_pack_blue"
        case "book.fill": return "medal_album"
        case "book.closed.fill": return "gh_herbarium_book"
        case "photo.on.rectangle.angled", "photo.artframe", "photo.on.rectangle", "photo.fill": return "medal_frame"
        case "magnifyingglass": return "it_boost_magnifier"
        case "key.fill": return "it_icon_key"
        case "bell.fill", "bell.badge.fill": return "medal_bell"
        case "flag.checkered": return "medal_checkered"
        case "building.columns.fill": return "ic_museum"
        case "speaker.wave.2.fill": return "ic_sound"
        case "music.note": return "ic_music"
        case "iphone.radiowaves.left.and.right": return "ic_vibration"
        case "list.number": return "tab_rating"
        case "doc.on.doc.fill": return "ui_icon_copy"
        case "person.crop.circle.badge.plus": return "ic_beetle"
        case "arrow.up": return "league_up"
        case "arrow.down": return "league_down"
        case "paintbrush.pointed.fill": return "medal_brush"
        case "seal.fill": return "stamp_star"
        case "flame.fill": return "ui_streak_1"
        case "puzzlepiece.fill": return "medal_puzzle"
        case "ticket.fill": return "ev_pass"
        case "dice.fill": return "dice_front"
        case "flag.fill": return "medal_flag"
        case "paintbrush.fill": return "medal_brush"
        case "ladybug.fill": return "it_boost_jar_ladybug"
        case "arrow.uturn.backward": return "it_boost_undo_hourglass"
        case "circle.grid.cross": return "it_boost_net"
        case "eye.circle": return "it_boost_xray"
        case "wind": return "it_boost_vacuum"
        case "rainbow": return "it_boost_rainbow_beetle"
        case "heart.circle.fill": return "it_heart"
        case "infinity.circle.fill": return "it_heart_infinite"
        case "diamond.fill": return "it_gem"
        case "suit.diamond.fill": return "it_gems_pile"
        case "dollarsign.circle.fill", "circle.circle.fill": return "it_coin"
        case "die.face.5.fill": return "dice_front"
        case "lamp.table.fill": return "decor_lamp"
        // Decor kinds (DecorPainter.symbol): the museum decor choice popup.
        case "lightbulb.fill": return "decor_lamp"
        case "sofa.fill": return "decor_seating"
        case "signpost.right.fill": return "decor_sign"
        case "table.furniture.fill": return "decor_desk"
        case "person.bust.fill": return "decor_statue"
        case "window.casement": return "decor_window"
        case "scissors": return "decor_ribbon"
        case "rectangle.and.pencil.and.ellipsis": return "decor_plaque"
        case "line.3.horizontal": return "decor_rope"
        // Art 426.
        case "nosign": return "it_no_ads"
        case "rectangle.on.rectangle.angled": return "ev_double"
        case "banknote.fill": return "med_piggy"
        case "globe": return "ic_language"
        default: return nil
        }
    }
}

/// Drop-in for `Image(systemName:)`: the hidden glyph keeps the size the surrounding `.font` gives it and the
/// painted art is drawn over it; unmapped names fall back to the glyph.
struct PaintedGlyph: View {
    let systemName: String
    var scale: CGFloat = 1.3
    /// Explicit painted art that wins over the global `KitSymbol` map (for generic names like leaf/drop).
    var art: String? = nil

    init(systemName: String, scale: CGFloat = 1.3, art: String? = nil) {
        self.systemName = systemName
        self.scale = scale
        self.art = art
    }

    var body: some View {
        if let art = art ?? KitSymbol.art(systemName), UIKitArt.has(art) {
            Image(systemName: systemName)
                .hidden()
                .overlay(KitImage(name: art).scaleEffect(scale))
        } else {
            Image(systemName: systemName)
        }
    }
}

/// A kit PNG scaled to fit (no MainActor cache needed).
/// Small painted gold chevron (art 426 `ui_arrow_small`, drawn pointing right) for row arrows and
/// drop-downs; SF chevron fallback. `.forward` mirrors in RTL like `chevron.forward`, `.right` never does.
struct KitArrow: View {
    enum Direction { case forward, right, down }
    var direction: Direction = .forward
    var size: CGFloat = 16

    var body: some View {
        if UIKitArt.has("ui_arrow_small") {
            switch direction {
            case .forward:
                KitImage(name: "ui_arrow_small")
                    .frame(width: size, height: size)
                    .flipsForRightToLeftLayoutDirection(true)
            case .right:
                KitImage(name: "ui_arrow_small")
                    .frame(width: size, height: size)
            case .down:
                KitImage(name: "ui_arrow_small")
                    .frame(width: size, height: size)
                    .rotationEffect(.degrees(90))
            }
        } else {
            Image(systemName: direction == .down ? "chevron.down" : (direction == .right ? "chevron.right" : "chevron.forward"))
                .font(.system(size: size * 0.8, weight: .heavy))
        }
    }
}

struct KitImage: View {
    let name: String
    var body: some View {
        if let ui = UIKitArt.image(name) {
            Image(uiImage: ui).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
        }
    }
}

/// Kit star (gold / empty socket / silver), SF star fallback.
struct KitStar: View {
    enum Kind { case gold, empty, silver }
    let kind: Kind
    var size: CGFloat

    var body: some View {
        let name = kind == .gold ? "ui_star_gold" : kind == .empty ? "ui_star_empty" : "ui_star_silver"
        if UIKitArt.has(name) {
            KitImage(name: name).frame(width: size, height: size)
        } else {
            Image(systemName: "star.fill")
                .font(.system(size: size * 0.85, weight: .heavy))
                .foregroundColor(kind == .gold ? Theme.gold : kind == .silver ? Color(hex: "#D7DDE3") : Color.black.opacity(0.3))
                .frame(width: size, height: size)
        }
    }
}

/// Settings switch: green track with a checked white knob on the right when ON, grey track with the knob
/// on the left when OFF (the kit's coin-knob art read the same either way, so it is drawn instead).
struct KitToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        let on = configuration.isOn
        HStack {
            configuration.label
            Spacer(minLength: 8)
            Button {
                SoundEngine.shared.play(.click)
                Haptics.shared.tap()
                withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) { configuration.isOn.toggle() }
            } label: {
                ZStack(alignment: on ? .trailing : .leading) {
                    Capsule()
                        .fill(on ? Theme.green : Color(white: 0.62))
                        .overlay(Capsule().strokeBorder(Color.black.opacity(0.18), lineWidth: 1.5))
                    Circle()
                        .fill(Color.white)
                        .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1)
                        .overlay {
                            if on && UIKitArt.has("ic_check") {
                                KitImage(name: "ic_check").padding(4)
                            } else {
                                Image(systemName: on ? "checkmark" : "xmark")
                                    .font(.system(size: on ? 14 : 11, weight: .heavy))
                                    .foregroundColor(on ? Theme.green : Color(white: 0.55))
                            }
                        }
                        .padding(3)
                }
                .frame(width: 58, height: 34)
                .frame(width: 62, height: 50)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(Text(on ? "on" : "off"))
        }
    }
}

/// Burgundy ribbon behind a title (popup headers).
struct KitRibbon: View {
    let title: String
    var fontSize: CGFloat = 22

    var body: some View {
        Text(title)
            .font(Theme.heading(fontSize))
            .foregroundColor(.white)
            .shadow(color: Color(hex: "#5A1420"), radius: 0, x: 0, y: 2)
            .lineLimit(1)
            // Long popup titles (ru golden-hall task "Парадная лестница и струнный квартет", 36 chars) ended
            // in "…" at 0.55; they shrink a little further and tighten instead.
            .minimumScaleFactor(0.5)
            .allowsTightening(true)
            .frame(maxWidth: 206)
            // Clear of the folded tails: ru "Ежедневная награда" at 54 nearly touched the banner ends.
            .padding(.horizontal, 62)
            .padding(.vertical, 12)
            .frame(minWidth: 220)
            .background(
                Group {
                    if UIKitArt.has("ui_ribbon_title") {
                        // ends (folded tails) ~22% of the width each, stretch only the middle
                        SlicedArt(name: "ui_ribbon_title", caps: EdgeInsets(top: 2, leading: 170, bottom: 2, trailing: 170), scale: 1.9)
                    } else {
                        Capsule().fill(Theme.goldGradient)
                    }
                }
            )
    }
}

/// Tiled damask wallpaper (ui_wallpaper.jpg), dimmed so content reads on top.
struct KitWallpaper: View {
    var body: some View {
        if let ui = UIKitArt.image("ui_wallpaper", scale: 2) {
            Image(uiImage: ui).resizable(resizingMode: .tile)
                .overlay(Color.black.opacity(0.25))
        }
    }
}

/// Big Play button on the museum: the framed green plaque (ui_play_plaque); boss levels keep the red bulge.
struct PlayPlaqueStyle: ButtonStyle {
    var boss: Bool

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        if !boss, UIKitArt.has("ui_play_plaque") {
            configuration.label
                .font(Theme.display(24))
                .foregroundColor(.white)
                .shadow(color: Color(hex: "#0F4A1E"), radius: 0, x: 0, y: 2)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 34)
                .padding(.vertical, 18)
                .frame(minHeight: 76)
                .background(SlicedArt(name: "ui_play_plaque", caps: EdgeInsets(top: 60, leading: 110, bottom: 60, trailing: 110), scale: 2.6))
                .scaleEffect(pressed ? 0.96 : 1)
                .animation(.easeOut(duration: 0.08), value: pressed)
        } else {
            BulgeButtonStyle(kind: boss ? .red : .green, fontSize: 24).makeBody(configuration: configuration)
        }
    }
}

/// Grey torn ribbon with a dust puff (art 217) for fail screens; text sits on the front band.
struct KitFailBanner: View {
    let title: String
    var width: CGFloat = 300

    var body: some View {
        let h = width * 246 / 768
        ZStack {
            KitImage(name: "ui_fail_banner")
            Text(title)
                .font(Theme.heading(22))
                .foregroundColor(.white)
                .shadow(color: Color(hex: "#2E3A48"), radius: 0, x: 0, y: 2)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: width * 0.56, height: h * 0.34)
                .offset(x: width * 0.03, y: -h * 0.1)
        }
        .frame(width: width, height: h)
    }
}

// MARK: - Item art (Gemini prompts 106-107, tools: art/ui -> Resources/UIArt/it_*.png)

extension BoosterID {
    /// Painted icon in Resources/UIArt.
    var artName: String {
        switch self {
        case .ladybug: return "it_boost_jar_ladybug"
        case .magnifier: return "it_boost_magnifier"
        case .undo: return "it_boost_undo_hourglass"
        case .net: return "it_boost_net"
        case .anthill: return "it_boost_anthill"
        case .xray: return "it_boost_xray"
        case .vacuum: return "it_boost_vacuum"
        case .rainbow: return "it_boost_rainbow_beetle"
        }
    }
}

extension PackType {
    var artName: String {
        switch self {
        case .gold: return "it_pack_gold"
        case .rare: return "it_pack_purple"
        default: return "it_pack_blue"
        }
    }
}

extension ProductID {
    var artName: String? {
        switch self {
        case .starterPack: return "it_icon_gift"
        case .coinsS: return "it_coin"
        case .coinsM, .coinsL, .coinsXL: return "it_coins_stack"
        case .packRare: return "it_pack_purple"
        case .livesUnlimited1h: return "it_heart_infinite"
        case .gemsXS, .gemsS: return "it_gem"
        case .gemsM, .gemsL, .gemsXL, .gemsXXL: return "it_gems_pile"
        case .eventPass, .eventPassUpgrade, .eventPassPlatinum, .collectorMonthly: return "it_icon_crown"
        case .monthlyPass: return "it_icon_calendar"
        case .vipWeekly, .vipMonthly, .vipYearly: return "it_icon_crown"
        case .nearMiss: return "it_heart"
        case .noAds: return "it_no_ads"
        default: return nil
        }
    }
}

/// Painted item icon when the PNG exists, SF Symbol otherwise. Art is drawn ~30% larger than the glyph
/// (a glyph's font size is smaller than its visual box).
struct SymbolArt: View {
    let systemName: String
    var art: String?
    var size: CGFloat
    var color: Color = Theme.ink
    var weight: Font.Weight = .bold

    init(_ systemName: String, art: String?, size: CGFloat, color: Color = Theme.ink, weight: Font.Weight = .bold) {
        self.systemName = systemName
        self.art = art
        self.size = size
        self.color = color
        self.weight = weight
    }

    var body: some View {
        if let art = art ?? KitSymbol.art(systemName), UIKitArt.has(art) {
            KitImage(name: art)
                .frame(width: size * 1.35, height: size * 1.35)
                .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1.5)
        } else {
            Image(systemName: systemName)
                .font(.system(size: size, weight: weight))
                .foregroundColor(color)
        }
    }
}

// MARK: - Progress bar (art 333-341: bar_track + bar_fill_green / gold / purple, same 600x117 canvas)

enum KitBarFill {
    case green, gold, purple

    var artName: String {
        switch self {
        case .green: return "bar_fill_green"
        case .gold: return "bar_fill_gold"
        case .purple: return "bar_fill_purple"
        }
    }

    var tint: Color {
        switch self {
        case .green: return Theme.green
        case .gold: return Theme.gold
        case .purple: return Theme.purple
        }
    }
}

/// Walnut groove with a gold rim and a glossy fill clipped to `value` (0...1). The round ends keep their shape
/// (height-driven 9-slice); falls back to the code-drawn ProgressBar when the art is missing.
struct KitProgressBar: View {
    let value: Double
    var fill: KitBarFill = .gold
    var height: CGFloat = 18
    var label: String? = nil

    var body: some View {
        if UIKitArt.has("bar_track") && UIKitArt.has(fill.artName) {
            let v = CGFloat(min(1, max(0, value)))
            GeometryReader { geo in
                // The groove inside the rim is ~16% of the height in from every edge.
                let inset = height * 0.16
                let innerW = max(0, geo.size.width - inset * 2)
                let innerH = max(1, height - inset * 2)
                ZStack(alignment: .leading) {
                    PillArt(name: "bar_track")
                    PillArt(name: fill.artName)
                        .frame(width: max(innerH, innerW * v), height: innerH)
                        .padding(.leading, inset)
                        .opacity(v > 0 ? 1 : 0)
                    if let label {
                        Text(label)
                            .font(Theme.display(height * 0.6))
                            .foregroundColor(.white)
                            .shadow(color: .black.opacity(0.6), radius: 0, x: 0, y: 1)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .frame(height: height)
            .animation(.easeOut(duration: 0.4), value: value)
        } else {
            ProgressBar(value: value, height: height, tint: fill.tint, label: label)
        }
    }
}

// MARK: - Blestki currency icon (art 333: icon_blestki, a sparkle flask)

/// The «блёстки» currency icon: the painted flask when present, the SF "sparkles" glyph otherwise.
/// `size` is the glyph font size; the art is drawn in the same box the glyph would take.
struct BlestkiIcon: View {
    var size: CGFloat = 16
    var tint: Color = Theme.purple

    static let artName = "icon_blestki"

    var body: some View {
        if UIKitArt.has(Self.artName) {
            KitImage(name: Self.artName)
                .frame(width: size * 1.3, height: size * 1.3)
                .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
        } else {
            Image(systemName: "sparkles")
                .font(.system(size: size, weight: .bold))
                .foregroundColor(tint)
        }
    }
}
