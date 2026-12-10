//
//  ArtImages.swift
//  Real pictures under the board (Igor, Dec 9: pixel paintings looked cheap).
//  - Paintings: Resources/Paintings/<id>.jpg (768 px centre-square crop, same crop as the pixel grid;
//    tools/ci/save_painting_art.py). Folder reference "Paintings" in the bundle.
//  - Own photos: the cropped square is saved at creation to Application Support/photos/<id>.jpg.
//  Clean cells of the board show the matching piece of the real picture; the pixel colour stays as fallback.
//

import UIKit

enum ArtImages {
    private static let lock = NSLock()
    /// Bounded (paintings are ~2.3 MB each once drawn; a gallery visit used to keep all of them forever).
    private final class Box { let image: CGImage; init(_ i: CGImage) { image = i } }
    private static let store: NSCache<NSString, Box> = {
        let c = NSCache<NSString, Box>()
        c.totalCostLimit = 96 * 1_024 * 1_024
        return c
    }()
    private static func put(_ key: String, _ img: CGImage?) {
        if let img { store.setObject(Box(img), forKey: key as NSString, cost: img.bytesPerRow * img.height) }
        else { store.removeObject(forKey: key as NSString) }
    }
    private static var missing: Set<String> = []

    /// Real painting image (nil when the bundle has none: the flat pixel colours are drawn instead).
    static func painting(_ id: String) -> CGImage? {
        cached("p:" + id) {
            let url = Bundle.main.url(forResource: id, withExtension: "jpg", subdirectory: "Paintings")
                ?? Bundle.main.url(forResource: id, withExtension: "jpg")
            return url.flatMap { UIImage(contentsOfFile: $0.path)?.cgImage }
        }
    }

    /// Saved photo of the "restore your photo" feature.
    static func photo(_ id: String) -> CGImage? {
        cached("f:" + id) { UIImage(contentsOfFile: photoURL(id).path)?.cgImage }
    }

    /// Stores the square crop the player picked (max 768 px, JPEG 0.85).
    static func savePhoto(_ id: String, image: UIImage) {
        let side: CGFloat = 768
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
        let img = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: fmt).image { _ in
            image.draw(in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        guard let data = img.jpegData(compressionQuality: 0.85) else { return }
        let url = photoURL(id)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
        put("f:" + id, img.cgImage); lock.lock(); missing.remove("f:" + id); lock.unlock()
    }

    static func deletePhoto(_ id: String) {
        try? FileManager.default.removeItem(at: photoURL(id))
        put("f:" + id, nil)
    }

    private static func photoURL(_ id: String) -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("photos").appendingPathComponent(id + ".jpg")
    }

    private static func cached(_ key: String, load: () -> CGImage?) -> CGImage? {
        if let c = store.object(forKey: key as NSString) { return c.image }
        lock.lock()
        let isMissing = missing.contains(key)
        lock.unlock()
        if isMissing { return nil }
        let img = load()
        if let img { put(key, img) } else { lock.lock(); missing.insert(key); lock.unlock() }
        return img
    }

    /// The part of a picture one board shows, cropped and decoded once into a small bitmap (max `maxSide` px),
    /// plus its "dusty glass" variant (30% saturation) baked in, so the board Canvas never decodes the JPEG or
    /// runs a saturation filter per frame (device report: hitch at level start, phone getting hot).
    /// Pure CoreGraphics: safe to call off the main thread.
    struct BoardPiece {
        let image: CGImage
        let dusty: CGImage?
    }

    static func boardPiece(_ image: CGImage, region: CGRect, maxSide: Int = 512) -> BoardPiece? {
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let r = CGRect(x: region.minX * w, y: region.minY * h, width: region.width * w, height: region.height * h)
            .integral.intersection(CGRect(x: 0, y: 0, width: w, height: h))
        guard r.width >= 1, r.height >= 1, let crop = image.cropping(to: r) else { return nil }
        let k = min(1, CGFloat(maxSide) / max(r.width, r.height))
        let ow = max(1, Int((r.width * k).rounded())), oh = max(1, Int((r.height * k).rounded()))
        let rgb = CGColorSpaceCreateDeviceRGB()
        let info = CGImageAlphaInfo.noneSkipLast.rawValue
        guard let ctx = CGContext(data: nil, width: ow, height: oh, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: rgb, bitmapInfo: info) else { return nil }
        ctx.interpolationQuality = .high
        let box = CGRect(x: 0, y: 0, width: ow, height: oh)
        ctx.draw(crop, in: box)
        guard let decoded = ctx.makeImage() else { return nil }
        // Dusty glass: 30% colour over 70% grey (what `.saturation(0.3)` did per frame).
        var dusty: CGImage?
        if let gctx = CGContext(data: nil, width: ow, height: oh, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) {
            gctx.draw(decoded, in: box)
            if let gray = gctx.makeImage() {
                ctx.setAlpha(0.7)
                ctx.draw(gray, in: box)
                dusty = ctx.makeImage()
            }
        }
        return BoardPiece(image: decoded, dusty: dusty)
    }

    /// Normalized part of the full picture that one board shows: fragment k of an n x n split.
    static func region(fragment k: Int, split n: Int) -> CGRect {
        let n = max(1, n), k = max(0, k)
        let s = 1 / CGFloat(n)
        return CGRect(x: CGFloat(k % n) * s, y: CGFloat((k / n) % n) * s, width: s, height: s)
    }
}
