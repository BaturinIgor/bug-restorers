//
//  Theme.swift
//  GameCore
//
//  Warm "museum" style: dark burgundy background with a vignette, gold frames
//  (#D9A441 -> #8C5A1E), cream panels (#F5EAD8), orange-gold accent, SF Rounded
//  Bold. Buttons are "bulging": 18 pt corners, gradient face, 4 pt bottom shadow.
//  All colors and fonts in the app come from here. No emoji anywhere.
//

import SwiftUI
import UIKit
import CoreText

// MARK: - Hex colors

extension Color {
    /// "#RRGGBB", "RRGGBB" or "#RRGGBBAA". Invalid strings give magenta (easy to spot).
    init(hex: String, opacity: Double = 1) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6 || s.count == 8, let value = UInt64(s, radix: 16) else {
            self = Color(.sRGB, red: 1, green: 0, blue: 1, opacity: opacity)
            return
        }
        let r, g, b, a: Double
        if s.count == 8 {
            r = Double((value >> 24) & 0xFF) / 255
            g = Double((value >> 16) & 0xFF) / 255
            b = Double((value >> 8) & 0xFF) / 255
            a = Double(value & 0xFF) / 255
        } else {
            r = Double((value >> 16) & 0xFF) / 255
            g = Double((value >> 8) & 0xFF) / 255
            b = Double(value & 0xFF) / 255
            a = 1
        }
        self = Color(.sRGB, red: r, green: g, blue: b, opacity: a * opacity)
    }
}

// MARK: - Theme

enum Theme {
    // Base palette
    static let background = Color(hex: "#2B1D1A")
    static let backgroundDeep = Color(hex: "#160E0C")
    static let backgroundLift = Color(hex: "#3D2A25")
    static let gold = Color(hex: "#D9A441")
    static let goldDark = Color(hex: "#8C5A1E")
    static let goldLight = Color(hex: "#F6D88A")
    static let cream = Color(hex: "#F5EAD8")
    static let creamDark = Color(hex: "#E4D0AE")
    static let ink = Color(hex: "#3A2A22")
    static let inkSoft = Color(hex: "#7A6253")
    static let textOnDark = Color(hex: "#F5EAD8")
    static let textOnDarkSoft = Color(hex: "#C9B49A")
    static let accent = Color(hex: "#F2A33A")
    static let accentDark = Color(hex: "#B8651A")
    static let green = Color(hex: "#7DB356")
    static let greenDark = Color(hex: "#3E7228")
    static let red = Color(hex: "#D85A43")
    static let redDark = Color(hex: "#8E2A1E")
    static let blue = Color(hex: "#5B9BD5")
    static let blueDark = Color(hex: "#2B5E8C")
    static let purple = Color(hex: "#9A6CC2")
    static let heart = Color(hex: "#E0475B")
    static let coin = Color(hex: "#F4C542")
    static let coinDark = Color(hex: "#B07A12")
    static let dim = Color.black.opacity(0.55)

    /// Difficulty labels: hard (orange) and very hard (red).
    static let hardLabel = Color(hex: "#E8842C")
    static let veryHardLabel = Color(hex: "#C8402E")

    /// Grime palette of the bugs game (index 0...5: moss, dust, soot, mold, rust, lichen); spec 02 section 2.
    /// Every pair differs by CIEDE2000 >= 22 (dust/rust 36; the old #8A6A45/#A0553C pair was 14).
    static let grimeColors: [Color] = ["#4F7F35", "#C0B5A5", "#474D57", "#93599F", "#B73F2A", "#C7B01E"].map { Color(hex: $0) }
    /// Light grime tiles (dust, lichen) get a dark pattern instead of a cream one.
    static let grimeIsLight: [Bool] = [false, true, false, false, false, true]

    /// Card rarity colors (1...5 stars).
    static func rarityColor(_ rarity: Int) -> Color {
        switch rarity {
        case ..<2: return Color(hex: "#A08C78")
        case 2: return Color(hex: "#6FA34A")
        case 3: return Color(hex: "#4E8FC7")
        case 4: return Color(hex: "#9A6CC2")
        default: return Color(hex: "#E8B53A")
        }
    }

    /// Color from a 0...1 hue (procedural avatars).
    static func hueColor(_ hue: Double, saturation: Double = 0.55, brightness: Double = 0.85) -> Color {
        Color(hue: hue, saturation: saturation, brightness: brightness)
    }

    // Gradients
    static let goldGradient = LinearGradient(colors: [goldLight, gold, goldDark], startPoint: .top, endPoint: .bottom)
    static let goldFrameGradient = LinearGradient(colors: [Color(hex: "#F3D27A"), gold, goldDark, gold],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing)
    static let creamGradient = LinearGradient(colors: [Color(hex: "#FBF4E8"), cream, creamDark], startPoint: .top, endPoint: .bottom)
    static let vignette = RadialGradient(colors: [backgroundLift, background, backgroundDeep],
                                         center: .center, startRadius: 40, endRadius: 520)

    // Fonts (SF Rounded)
    static func font(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
    /// Dynamic Type variant for meta screens.
    static func font(_ style: Font.TextStyle, _ weight: Font.Weight = .bold) -> Font {
        Font.system(style, design: .rounded, weight: weight)
    }
    // Display font (Nunito Black, SIL OFL 1.1; Resources/Fonts) for headings, ribbons, big buttons,
    // banners and numbers. Body/caption text stays SF Rounded. Nunito has no Arabic, Thai or CJK
    // glyphs, so those languages (and a missing font) fall back to SF Rounded heavy/black.
    static let displayFontName = "Nunito-Black"
    private static let displayFontAvailable: Bool = {
        if UIFont(name: displayFontName, size: 12) != nil { return true }
        // UIAppFonts missed it (e.g. path changed): register from the bundle directly.
        if let url = Bundle.main.url(forResource: displayFontName, withExtension: "ttf", subdirectory: "Fonts")
            ?? Bundle.main.url(forResource: displayFontName, withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        return UIFont(name: displayFontName, size: 12) != nil
    }()

    /// True when the display font is used for the current UI language.
    static var usesDisplayFont: Bool {
        guard displayFontAvailable else { return false }
        switch CoreLocale.language {
        case .ar, .th, .ja, .ko, .zhHans, .zhHant: return false
        default: return true
        }
    }

    /// Display (heading) font at a fixed size: Nunito Black, else SF Rounded `fallback`.
    static func display(_ size: CGFloat, fallback weight: Font.Weight = .heavy) -> Font {
        usesDisplayFont ? .custom(displayFontName, fixedSize: size) : font(size, weight)
    }
    /// Heading font (Yeseva One, SIL OFL 1.1): museum-style serif for screen titles, ribbons and popup
    /// titles only. Buttons and numbers stay Nunito. Same language fallback as `display`.
    static let headingFontName = "YesevaOne-Regular"
    private static let headingFontAvailable: Bool = {
        if UIFont(name: headingFontName, size: 12) != nil { return true }
        if let url = Bundle.main.url(forResource: headingFontName, withExtension: "ttf", subdirectory: "Fonts")
            ?? Bundle.main.url(forResource: headingFontName, withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        return UIFont(name: headingFontName, size: 12) != nil
    }()
    static func heading(_ size: CGFloat, fallback weight: Font.Weight = .heavy) -> Font {
        (usesDisplayFont && headingFontAvailable) ? .custom(headingFontName, fixedSize: size) : display(size, fallback: weight)
    }
    /// Dynamic Type display font (scales with `style`).
    static func display(_ style: Font.TextStyle, fallback weight: Font.Weight = .heavy) -> Font {
        usesDisplayFont ? .custom(displayFontName, size: baseSize(style), relativeTo: style) : font(style, weight)
    }
    private static func baseSize(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: return 34
        case .title: return 28
        case .title2: return 22
        case .title3: return 20
        case .headline, .body: return 17
        case .callout: return 16
        case .subheadline: return 15
        case .footnote: return 13
        case .caption: return 12
        case .caption2: return 11
        @unknown default: return 17
        }
    }

    static var titleFont: Font { heading(28) }
    static let headlineFont = font(.headline, .bold)
    static let bodyFont = font(.body, .semibold)
    static let captionFont = font(.caption, .bold)
    static var numberFont: Font { display(18) }

    // Metrics
    static let cornerRadius: CGFloat = 18
    static let panelCornerRadius: CGFloat = 22
    static let buttonDepth: CGFloat = 4
    static let frameWidth: CGFloat = 4
    static let padding: CGFloat = 16
}

// MARK: - Button style

/// Color schemes of the bulging buttons.
enum ButtonKind {
    case primary    // orange-gold
    case secondary  // cream
    case green
    case red
    case blue
    case gold

    var top: Color {
        switch self {
        case .primary: return Color(hex: "#FFC25C")
        case .secondary: return Color(hex: "#FFF8EC")
        case .green: return Color(hex: "#9BD26E")
        case .red: return Color(hex: "#F07A62")
        case .blue: return Color(hex: "#7DB8EC")
        case .gold: return Theme.goldLight
        }
    }
    var bottom: Color {
        switch self {
        case .primary: return Theme.accent
        case .secondary: return Theme.creamDark
        case .green: return Theme.green
        case .red: return Theme.red
        case .blue: return Theme.blue
        case .gold: return Theme.gold
        }
    }
    var shadow: Color {
        switch self {
        case .primary: return Theme.accentDark
        case .secondary: return Color(hex: "#B89A72")
        case .green: return Theme.greenDark
        case .red: return Theme.redDark
        case .blue: return Theme.blueDark
        case .gold: return Theme.goldDark
        }
    }
    var text: Color {
        switch self {
        case .secondary, .gold: return Theme.ink
        default: return .white
        }
    }
}

/// Rounded "bulging" button: gradient face, 4 pt darker base, presses down.
struct BulgeButtonStyle: ButtonStyle {
    var kind: ButtonKind = .primary
    var cornerRadius: CGFloat = Theme.cornerRadius
    var fullWidth: Bool = false
    var fontSize: CGFloat = 20

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let depth = Theme.buttonDepth
        return configuration.label
            .font(Theme.display(fontSize))
            .foregroundColor(kind.text)
            .shadow(color: kind.shadow.opacity(kind == .secondary ? 0 : 0.6), radius: 0, x: 0, y: 1.5)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .allowsTightening(true)
            // 20 pt side padding left only ~70 pt for a price on a 3-column shop tile, so
            // "S$ 149.98" ended in "…". 12 pt keeps the pill look and fits every price.
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 50)
            .modifier(BulgeFace(kind: kind, cornerRadius: cornerRadius, pressed: pressed, depth: depth))
    }
}

/// Button face: kit pill art (ui_btn_*) when present, else the code-drawn gradient with a darker base.
private struct BulgeFace: ViewModifier {
    let kind: ButtonKind
    let cornerRadius: CGFloat
    let pressed: Bool
    let depth: CGFloat

    func body(content: Content) -> some View {
        if let art = kind.artName, UIKitArt.has(art) {
            content
                .padding(.horizontal, 6)
                .padding(.bottom, 4)          // the art has a 3D lip at the bottom
                .background(PillArt(name: art))
                .scaleEffect(pressed ? 0.95 : 1)
                .brightness(pressed ? -0.06 : 0)
                .animation(.easeOut(duration: 0.08), value: pressed)
        } else {
            content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(LinearGradient(colors: [kind.top, kind.bottom], startPoint: .top, endPoint: .bottom))
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .inset(by: 2)
                            .stroke(Color.white.opacity(0.35), lineWidth: 1.5)
                            .mask(LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .center))
                    )
            )
            .offset(y: pressed ? depth - 1 : 0)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(kind.shadow)
                    .offset(y: depth)
            )
            .padding(.bottom, depth)
            .animation(.easeOut(duration: 0.08), value: pressed)
        }
    }
}

// MARK: - View helpers

/// Burgundy background with a soft vignette (use as the root of every screen).
struct MuseumBackground: View {
    /// Illustrated full-screen scene (UIArt bg_*.jpg, prompts 319-323); nil = damask wallpaper.
    var scene: String? = nil
    var body: some View {
        if let scene, let ui = UIKitArt.image(scene) {
            // Always laid out at the full screen size and pinned to the screen (not to this view's frame), so
            // screens with different frames (Collections tab vs a full-screen album) show the picture at the
            // same size and place: no jump when switching (owner build 49).
            GeometryReader { geo in
                let screen = Self.screenSize ?? geo.size
                let f = geo.frame(in: .global)
                Image(uiImage: ui).resizable().scaledToFill()
                    .frame(width: screen.width, height: screen.height)
                    .clipped()
                    .position(x: screen.width / 2 - f.minX, y: screen.height / 2 - f.minY)
            }
            .overlay(LinearGradient(colors: [Color.black.opacity(0.10), Color.black.opacity(0.30)], startPoint: .top, endPoint: .bottom))
            // Clip BEFORE ignoring the safe area: `.clipped()` after `.ignoresSafeArea()` clipped to the safe
            // frame and left black bands behind the status bar and the home indicator (build 76 review).
            .clipped()
            .ignoresSafeArea()
        } else {
            wallpaper
        }
    }
    /// Size of the screen the app runs on (nil in previews / tests without a window scene).
    private static var screenSize: CGSize? {
        let size = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.screen.bounds.size
        guard let size, size.width > 0, size.height > 0 else { return nil }
        return size
    }

    private var wallpaper: some View {
        ZStack {
            Theme.background
            KitWallpaper().opacity(0.55)
            Theme.vignette
            LinearGradient(colors: [.clear, Color.black.opacity(0.35)], startPoint: .center, endPoint: .bottom)
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// Gold gradient frame around the view.
    func goldFrame(cornerRadius: CGFloat = Theme.cornerRadius, lineWidth: CGFloat = Theme.frameWidth) -> some View {
        overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Theme.goldFrameGradient, lineWidth: lineWidth)
        )
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .shadow(color: Color.black.opacity(0.35), radius: 6, x: 0, y: 3)
    }

    /// Cream panel with a gold frame.
    /// Wooden-framed cream panel from the UI kit (ui_panel_small); gold-framed gradient when the art is missing.
    @ViewBuilder
    func creamPanel(cornerRadius: CGFloat = Theme.panelCornerRadius, padding: CGFloat = Theme.padding) -> some View {
        if UIKitArt.has(KitPanel.small.name) {
            self
                .padding(padding)
                .padding(6)
                // Shadow on the (opaque) panel art only: on the whole view it was re-rendered offscreen whenever
                // the content changed (win screen counters, bars), same look.
                .background(SlicedArt(name: KitPanel.small.name, caps: KitPanel.small.caps, scale: KitPanel.small.scale)
                    .shadow(color: Color.black.opacity(0.3), radius: 5, x: 0, y: 3))
        } else {
            self
                .padding(padding)
                .background(Theme.creamGradient)
                .goldFrame(cornerRadius: cornerRadius)
        }
    }

    /// Puts the museum background behind the view.
    func museumBackground(_ scene: String? = nil) -> some View {
        background(MuseumBackground(scene: scene))
    }

    /// Bulging button style shortcut.
    func bulgeStyle(_ kind: ButtonKind = .primary, fullWidth: Bool = false, fontSize: CGFloat = 20) -> some View {
        buttonStyle(BulgeButtonStyle(kind: kind, fullWidth: fullWidth, fontSize: fontSize))
    }
}

// MARK: - Theme.Skins (docs/10 4.4: all skin colours are constants here; hex sources in SkinColors)

extension Theme {
    enum Skins {
        static let starryShell = SkinColors.starryShell.map { Color(hex: $0) }
        static let starrySwirls = SkinColors.starrySwirls.map { Color(hex: $0) }
        static let starryStar = Color(hex: SkinColors.starryStar)
        static let starryHead = Color(hex: SkinColors.starryHead)
        static let clockworkBrass = SkinColors.clockworkBrass.map { Color(hex: $0) }
        static let clockworkGear = Color(hex: SkinColors.clockworkGear)
        static let clockworkRivet = Color(hex: SkinColors.clockworkRivet)
        static let clockworkHands = Color(hex: SkinColors.clockworkHands)
        static let crystalFacets = SkinColors.crystalFacets.map { Color(hex: $0) }
        static let crystalWingEdge = Color(hex: SkinColors.crystalWingEdge)
        static let phoenixEmbers = SkinColors.phoenixEmbers.map { Color(hex: $0) }
        static let phoenixFeather = Color(hex: SkinColors.phoenixFeather)
        static let fabergeEnamel = Color(hex: SkinColors.fabergeEnamel)
        static let fabergeGuilloche = Color(hex: SkinColors.fabergeGuilloche)
        static let fabergeGold = SkinColors.fabergeGold.map { Color(hex: $0) }
        static let fabergeGems = SkinColors.fabergeGems.map { Color(hex: $0) }
        static let leonardo = SkinColors.leonardo.map { Color(hex: $0) }
        static let curtain = Color(hex: SkinColors.curtain)
        static let legendaryRibbon = Color(hex: SkinColors.legendaryRibbon)
        /// Rarity ribbon colour.
        static func rarity(_ r: SkinRarity) -> Color { Color(hex: r.colorHex) }
        /// A skin's palette as colours (skins.json).
        static func palette(_ skin: SkinDef) -> [Color] { skin.palette.map { Color(hex: $0) } }
    }
}
