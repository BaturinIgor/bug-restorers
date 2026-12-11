//
//  BoardCanvasTiles.swift
//  UI
//
//  Painted grime tiles on the board (Gemini prompts 91-104, art/tiles -> Resources/UIArt/tile_<type>.png).
//  Index of Theme.grimeColors -> tile: 0 moss, 1 dust, 2 soot, 3 mold, 4 rust, 5 lichen; each with a
//  `_double` variant for 2-layer grime. `tile_varnish` (glaze over a varnish cell) and `tile_resin`
//  (drip band on a resin cell, levels 201+). The mold tile was hue-shifted from the source teal to the
//  palette purple (#93599F) so particles / crumble overlay / other screens keep matching the board.
//
//  Tiles are seamless and drawn in world space: one texture period spans 2x2 cells and starts at the board
//  origin, so neighbouring grime cells continue the same texture. Each tile is decoded once (UIKitArt cache)
//  and resampled once per (period in pixels); the Canvas only fills paths with a cached tiled-image shading.
//  Any missing PNG -> nil -> BoardRenderer keeps the old flat colour + pattern look for that cell.
//

import SwiftUI
import UIKit

enum GrimeTiles {

    /// Tile names by grime colour index (Theme.grimeColors order).
    static let names = ["moss", "dust", "soot", "mold", "rust", "lichen"]
    /// Texture period in cells.
    static let periodCells: CGFloat = 2

    /// Resolved shadings for one board size. `grime[i]` / `double[i]` are nil when that PNG is missing.
    struct TileSet {
        let grime: [GraphicsContext.Shading?]
        let double: [GraphicsContext.Shading?]
        let varnish: GraphicsContext.Shading?
        let resin: GraphicsContext.Shading?
        /// Audit Dec 11 (BoardLookFix): extra single-layer variants per grime (mirrored / rotated texture with a
        /// shifted origin), so a big patch of one grime is not one repeating wallpaper. Empty -> variant 0 only.
        var variants: [[GraphicsContext.Shading]] = []

        /// Painted shading for a grime colour and layer count (double falls back to the single tile).
        func shading(_ color: Int, layers: Int) -> GraphicsContext.Shading? {
            guard !grime.isEmpty else { return nil }
            let k = ((color % grime.count) + grime.count) % grime.count
            if layers >= 2, let d = double[k] { return d }
            return grime[k]
        }

        /// Same, with a texture variant (0...2) for single-layer cells.
        func shading(_ color: Int, layers: Int, variant: Int) -> GraphicsContext.Shading? {
            guard variant > 0, layers < 2, !variants.isEmpty else { return shading(color, layers: layers) }
            let k = ((color % variants.count) + variants.count) % variants.count
            let list = variants[k]
            guard variant - 1 < list.count else { return shading(color, layers: layers) }
            return list[variant - 1]
        }

        static let empty = TileSet(grime: [], double: [], varnish: nil, resin: nil)
    }

    private static let lock = NSLock()
    private static var sets: [Int: TileSet] = [:]
    private static var cooled: [String: CGImage] = [:]

    /// Source tile; the dust tiles come re-tinted to slate blue (BoardLook.cooledDust, computed once).
    private static func source(_ name: String) -> CGImage? {
        guard let src = UIKitArt.image(name)?.cgImage else { return nil }
        guard name.hasPrefix("tile_dust") else { return src }
        lock.lock()
        if let c = cooled[name] { lock.unlock(); return c }
        lock.unlock()
        guard let made = BoardLook.cooledDust(src, double: name.hasSuffix("_double")) else { return src }
        lock.lock()
        cooled[name] = made
        lock.unlock()
        return made
    }

    /// Decodes the tile PNGs (call off the main thread before a level shows; the per-size resample stays lazy).
    static func prewarmSources() {
        for n in names {
            _ = source("tile_\(n)")
            _ = source("tile_\(n)_double")
        }
        _ = UIKitArt.image("tile_varnish")
        _ = UIKitArt.image("tile_resin")
    }

    /// Tile set for cells of `cell` points on a screen of `scale` pixels per point. Cached by period in pixels,
    /// so this is one dictionary lookup per frame.
    static func resolve(cell: CGFloat, scale: CGFloat) -> TileSet {
        let s = max(1, scale)
        let px = Int((cell * periodCells * s).rounded())
        guard px >= 8 else { return .empty }
        lock.lock()
        if let c = sets[px] { lock.unlock(); return c }
        lock.unlock()

        func make(_ name: String) -> GraphicsContext.Shading? {
            guard let src = source(name), let cg = resample(src, px: px) else { return nil }
            return .tiledImage(Image(decorative: cg, scale: s), origin: .zero, scale: 1)
        }
        let period = cell * periodCells
        // Variants 1 (mirrored) and 2 (rotated 180 deg), each with its own origin shift in the 2x2-cell period.
        let shifts = [CGPoint(x: period * 0.37, y: period * 0.11), CGPoint(x: period * 0.71, y: period * 0.53)]
        func variants(_ name: String) -> [GraphicsContext.Shading] {
            guard let src = source(name), let cg = resample(src, px: px) else { return [] }
            return (1...2).compactMap { v -> GraphicsContext.Shading? in
                guard let t = BoardLook.transformed(cg, variant: v) else { return nil }
                return .tiledImage(Image(decorative: t, scale: s), origin: shifts[v - 1], scale: 1)
            }
        }
        var made = TileSet(grime: names.map { make("tile_\($0)") },
                       double: names.map { make("tile_\($0)_double") },
                       varnish: make("tile_varnish"),
                       resin: make("tile_resin"))
        made.variants = names.map { variants("tile_\($0)") }
        lock.lock()
        if sets.count > 4 { sets.removeAll() }   // board sizes change rarely; keep the cache small (3 variants each)
        sets[px] = made
        lock.unlock()
        return made
    }

    /// One-time resample of a source tile to `px` x `px` (high-quality interpolation).
    private static func resample(_ src: CGImage, px: Int) -> CGImage? {
        if src.width == px && src.height == px { return src }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.interpolationQuality = .high
        c.draw(src, in: CGRect(x: 0, y: 0, width: px, height: px))
        return c.makeImage()
    }

    // MARK: Drawing helpers

    /// Raised-dirt look on top of a painted tile: soft drop shadow is drawn by the caller before the fill;
    /// this adds a light top rim, a darker bottom rim (inner shadow) and, for soot, a stronger light edge so the
    /// dark tile still separates from the dark outline and dark paintings.
    static func drawRelief(_ ctx: GraphicsContext, path: Path, tile: CGRect, color: Int) {
        var c = ctx
        c.clip(to: path)
        let soot = color % names.count == 2
        let lw = max(1.5, tile.width * 0.1)
        c.stroke(path, with: .linearGradient(Gradient(colors: [Color.white.opacity(soot ? 0.5 : 0.32), Color.white.opacity(soot ? 0.14 : 0),
                                                               Color.black.opacity(0.32)]),
                                             startPoint: CGPoint(x: tile.minX, y: tile.minY),
                                             endPoint: CGPoint(x: tile.maxX, y: tile.maxY)),
                 lineWidth: lw)
        // gentle top-light volume
        c.fill(path, with: .linearGradient(Gradient(colors: [Color.white.opacity(0.1), Color.clear, Color.black.opacity(0.14)]),
                                           startPoint: CGPoint(x: tile.midX, y: tile.minY),
                                           endPoint: CGPoint(x: tile.midX, y: tile.maxY)))
        if soot {
            ctx.stroke(path, with: .color(Color.white.opacity(0.28)), lineWidth: max(0.8, tile.width * 0.025))
        }
    }

    /// Contact shadow under a tile so it reads as dirt lying on the painting.
    static func drawContactShadow(_ ctx: GraphicsContext, tile: CGRect, radius: CGFloat) {
        let r = tile.offsetBy(dx: 0, dy: max(0.6, tile.height * 0.035))
        ctx.fill(Path(roundedRect: r, cornerRadius: radius), with: .color(Color.black.opacity(0.28)))
    }

    /// Resin drip band in the lower part of a resin cell (the drop icon is drawn on top by the caller).
    static func drawResinBand(_ ctx: GraphicsContext, shading: GraphicsContext.Shading, tilePath: Path, tile: CGRect, p: Pos) {
        let top = tile.minY + tile.height * 0.58
        let n0 = BoardRenderer.noise(p.r, p.c, 61)
        var edge = Path()
        edge.move(to: CGPoint(x: tile.minX, y: top))
        edge.addCurve(to: CGPoint(x: tile.midX, y: top + tile.height * 0.06),
                      control1: CGPoint(x: tile.minX + tile.width * 0.2, y: top + tile.height * (0.12 + 0.1 * n0)),
                      control2: CGPoint(x: tile.midX - tile.width * 0.1, y: top - tile.height * 0.04))
        edge.addCurve(to: CGPoint(x: tile.maxX, y: top - tile.height * 0.02),
                      control1: CGPoint(x: tile.midX + tile.width * 0.15, y: top + tile.height * 0.16),
                      control2: CGPoint(x: tile.maxX - tile.width * 0.15, y: top - tile.height * 0.06))
        var band = edge
        band.addLine(to: CGPoint(x: tile.maxX, y: tile.maxY))
        band.addLine(to: CGPoint(x: tile.minX, y: tile.maxY))
        band.closeSubpath()
        var c = ctx
        c.clip(to: tilePath)
        c.opacity = 0.92
        c.fill(band, with: shading)
        c.opacity = 1
        c.fill(band, with: .linearGradient(Gradient(colors: [Color.white.opacity(0.35), Color.clear]),
                                           startPoint: CGPoint(x: tile.midX, y: top - tile.height * 0.04),
                                           endPoint: CGPoint(x: tile.midX, y: top + tile.height * 0.14)))
        c.stroke(edge, with: .color(Color(red: 0.45, green: 0.25, blue: 0.05).opacity(0.7)), lineWidth: max(0.8, tile.width * 0.03))
    }
}
