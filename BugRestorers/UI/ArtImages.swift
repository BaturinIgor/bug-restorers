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
    private static var cache: [String: CGImage] = [:]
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
        lock.lock(); cache["f:" + id] = img.cgImage; missing.remove("f:" + id); lock.unlock()
    }

    static func deletePhoto(_ id: String) {
        try? FileManager.default.removeItem(at: photoURL(id))
        lock.lock(); cache["f:" + id] = nil; lock.unlock()
    }

    private static func photoURL(_ id: String) -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("photos").appendingPathComponent(id + ".jpg")
    }

    private static func cached(_ key: String, load: () -> CGImage?) -> CGImage? {
        lock.lock()
        if let c = cache[key] { lock.unlock(); return c }
        if missing.contains(key) { lock.unlock(); return nil }
        lock.unlock()
        let img = load()
        lock.lock()
        if let img { cache[key] = img } else { missing.insert(key) }
        lock.unlock()
        return img
    }

    /// Normalized part of the full picture that one board shows: fragment k of an n x n split.
    static func region(fragment k: Int, split n: Int) -> CGRect {
        let n = max(1, n), k = max(0, k)
        let s = 1 / CGFloat(n)
        return CGRect(x: CGFloat(k % n) * s, y: CGFloat((k / n) % n) * s, width: s, height: s)
    }
}
