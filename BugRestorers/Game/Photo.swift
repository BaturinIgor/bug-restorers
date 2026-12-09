//
//  Photo.swift
//  Game
//
//  docs/09 1.3 "Отреставрируй своё фото": on-device pixelizer (port of tools/pixelize.py: centre square crop,
//  box downsample, saturation x1.15, contrast x1.05, median cut to <= 12 colours), the 4 fragment levels
//  (Generator, seed = FNV-1a of pixels + difficulty) and the server-less challenge link
//  (https://bugrestorers.app/r/#<base64url payload>, <= 280 bytes). Pure Swift except `pixelize(image:)`.
//

import Foundation
#if canImport(UIKit)
import UIKit
#endif

enum PhotoDifficulty: Int, Codable, CaseIterable {
    case easy = 0, medium = 1, hard = 2

    /// Fragments per side (3x3 = 9 levels; photos saved before Dec 2026 were 2x2 and still work).
    static let split = 3
    /// Painting size (24 / 27 / 30).
    var size: Int { fragmentSize * PhotoDifficulty.split }
    /// Fragment size (8 / 9 / 10): one level board.
    var fragmentSize: Int { [8, 9, 10][rawValue] }
    /// Campaign level whose generator parameters the 4 levels use (41 / 101 / 181: no 201+ mechanics).
    var paramsLevel: Int { [41, 101, 181][rawValue] }
    var analyticsName: String { ["easy", "medium", "hard"][rawValue] }
}

struct PhotoPainting: Equatable {
    var width: Int
    var height: Int
    var palette: [RGB]
    /// Palette indexes, row-major.
    var pixels: [UInt8]
    var difficulty: PhotoDifficulty
    var seed: UInt64

    func color(x: Int, y: Int) -> RGB {
        guard x >= 0, y >= 0, x < width, y < height else { return RGB(r: 0.5, g: 0.5, b: 0.5) }
        let k = Int(pixels[y * width + x])
        return k < palette.count ? palette[k] : RGB(r: 0.5, g: 0.5, b: 0.5)
    }

    var paletteHex: [String] { palette.map(PhotoPixelizer.hex) }

    /// As a `Painting`, so the board / reveal code draws it like a museum painting.
    func asPainting(id: String, title: String) -> Painting {
        Painting(id: id, titleEn: title, titleRu: title, author: "", authorRu: nil, year: 0, hall: "photo",
                 factEn: "", factRu: "", width: width, height: height, palette: paletteHex,
                 pixels: pixels.map { Int($0) }, placeholder: false)
    }

    /// Fragments per side, from the pixel size (2 for old saves, 3 now).
    var split: Int { max(1, width / max(1, difficulty.fragmentSize)) }
    var fragmentCount: Int { split * split }

    /// Fragment index of pixel (x, y), row-major over the split x split grid.
    func fragment(x: Int, y: Int) -> Int {
        let fs = max(1, width / split)
        return min(split - 1, y / fs) * split + min(split - 1, x / fs)
    }

    /// Pixels of fragment f (row-major over the split grid, 0 = top-left), row-major.
    func fragmentPixels(_ f: Int) -> [RGB] {
        let fs = width / split
        let fx = f % split, fy = (f / split) % split
        var out: [RGB] = []
        for r in 0..<fs { for c in 0..<fs { out.append(color(x: fx * fs + c, y: fy * fs + r)) } }
        return out
    }
}

enum PhotoPixelizer {
    static let maxColors = 12
    static let saturation = 1.15
    static let contrast = 1.05

    static func hex(_ c: RGB) -> String {
        func b(_ v: Double) -> Int { max(0, min(255, Int((v * 255).rounded()))) }
        return String(format: "#%02X%02X%02X", b(c.r), b(c.g), b(c.b))
    }

    /// Pixelizes an RGBA8 bitmap (row-major, 4 bytes per pixel). Pure and deterministic. Nil for empty input.
    static func pixelize(rgba: [UInt8], width: Int, height: Int, difficulty: PhotoDifficulty) -> PhotoPainting? {
        guard width > 0, height > 0, rgba.count >= width * height * 4 else { return nil }
        let n = difficulty.size
        let side = min(width, height)
        let ox = (width - side) / 2, oy = (height - side) / 2
        // Box downsample of the centre square.
        var cells: [(Double, Double, Double)] = []
        cells.reserveCapacity(n * n)
        for gy in 0..<n {
            let y0 = oy + gy * side / n, y1 = max(y0 + 1, oy + (gy + 1) * side / n)
            for gx in 0..<n {
                let x0 = ox + gx * side / n, x1 = max(x0 + 1, ox + (gx + 1) * side / n)
                var r = 0.0, g = 0.0, b = 0.0, k = 0.0
                for y in y0..<min(y1, height) {
                    for x in x0..<min(x1, width) {
                        let i = (y * width + x) * 4
                        r += Double(rgba[i]); g += Double(rgba[i + 1]); b += Double(rgba[i + 2]); k += 1
                    }
                }
                k = max(1, k)
                cells.append(enhance(r / k / 255, g / k / 255, b / k / 255))
            }
        }
        let (palette, idx) = medianCut(cells, maxColors: maxColors)
        // Most used colour first (like tools/pixelize.py).
        var counts = Array(repeating: 0, count: palette.count)
        for i in idx { counts[i] += 1 }
        let order = palette.indices.sorted { counts[$0] != counts[$1] ? counts[$0] > counts[$1] : $0 < $1 }
        var remap = Array(repeating: 0, count: palette.count)
        for (new, old) in order.enumerated() { remap[old] = new }
        let pal = order.map { palette[$0] }
        let pixels = idx.map { UInt8(remap[$0]) }
        let rgb = pal.map { RGB(r: $0.0, g: $0.1, b: $0.2) }
        return PhotoPainting(width: n, height: n, palette: rgb, pixels: pixels, difficulty: difficulty,
                             seed: seed(pixels: pixels, difficulty: difficulty))
    }

    /// PIL-like enhance: saturation (blend with luminance), then contrast (blend with the mean grey 0.5 approx).
    private static func enhance(_ r: Double, _ g: Double, _ b: Double) -> (Double, Double, Double) {
        let l = 0.299 * r + 0.587 * g + 0.114 * b
        var c = [r, g, b].map { l + ($0 - l) * saturation }
        c = c.map { 0.5 + ($0 - 0.5) * contrast }
        c = c.map { max(0, min(1, $0)) }
        return (c[0], c[1], c[2])
    }

    /// Median cut: split the box with the widest channel range at its median until `maxColors` boxes.
    private static func medianCut(_ px: [(Double, Double, Double)], maxColors: Int) -> ([(Double, Double, Double)], [Int]) {
        var boxes: [[Int]] = [Array(px.indices)]
        func range(_ box: [Int], _ ch: Int) -> Double {
            let v = box.map { ch == 0 ? px[$0].0 : ch == 1 ? px[$0].1 : px[$0].2 }
            return (v.max() ?? 0) - (v.min() ?? 0)
        }
        while boxes.count < maxColors {
            var best = -1, bestCh = 0, bestRange = 0.0
            for (i, box) in boxes.enumerated() where box.count > 1 {
                for ch in 0..<3 {
                    let r = range(box, ch)
                    if r > bestRange { bestRange = r; best = i; bestCh = ch }
                }
            }
            guard best >= 0, bestRange > 1.0 / 255 else { break }
            let ch = bestCh
            let sorted = boxes[best].sorted {
                let a = ch == 0 ? px[$0].0 : ch == 1 ? px[$0].1 : px[$0].2
                let b = ch == 0 ? px[$1].0 : ch == 1 ? px[$1].1 : px[$1].2
                return a != b ? a < b : $0 < $1
            }
            let mid = sorted.count / 2
            boxes[best] = Array(sorted[..<mid])
            boxes.append(Array(sorted[mid...]))
        }
        var palette: [(Double, Double, Double)] = []
        var idx = Array(repeating: 0, count: px.count)
        for (bi, box) in boxes.enumerated() {
            let k = Double(max(1, box.count))
            let avg = box.reduce((0.0, 0.0, 0.0)) { ($0.0 + px[$1].0, $0.1 + px[$1].1, $0.2 + px[$1].2) }
            // Quantize to 8-bit so the palette survives the challenge link unchanged.
            func q(_ v: Double) -> Double { (v / k * 255).rounded() / 255 }
            palette.append((q(avg.0), q(avg.1), q(avg.2)))
            for i in box { idx[i] = bi }
        }
        return (palette, idx)
    }

    #if canImport(UIKit)
    /// Pixelizes a photo (centre square crop). Draws it into a small RGBA bitmap first.
    static func pixelize(image: UIImage, difficulty: PhotoDifficulty) -> PhotoPainting? {
        // Camera photos carry an EXIF orientation that `cgImage` ignores: redraw upright first.
        var upright = image
        if image.imageOrientation != .up {
            let fmt = UIGraphicsImageRendererFormat()
            fmt.scale = 1
            upright = UIGraphicsImageRenderer(size: image.size, format: fmt).image { _ in image.draw(at: .zero) }
        }
        guard let cg = upright.cgImage else { return nil }
        let side = 120
        var data = [UInt8](repeating: 0, count: side * side * 4)
        let w = cg.width, h = cg.height
        let s = min(w, h)
        guard s > 0, let crop = cg.cropping(to: CGRect(x: (w - s) / 2, y: (h - s) / 2, width: s, height: s)) else { return nil }
        let ok: Bool = data.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(crop, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard ok else { return nil }
        return pixelize(rgba: data, width: side, height: side, difficulty: difficulty)
    }
    #endif

    /// FNV-1a 64 of the pixels and the difficulty: one photo always gives the same levels.
    static func seed(pixels: [UInt8], difficulty: PhotoDifficulty) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in pixels + [UInt8(difficulty.rawValue)] { h = (h ^ UInt64(b)) &* 0x0000_0100_0000_01B3 }
        return h
    }

    /// The fragment levels (id 0 like other non-campaign levels; fragment 0..<fragmentCount).
    static func levels(for p: PhotoPainting, paintingId: String) -> [LevelDef] {
        (0..<p.fragmentCount).compactMap { f in
            var params = Generator.params(forLevel: p.difficulty.paramsLevel)
            params.guest = nil
            params.introduce = nil
            let seed = p.seed &+ UInt64(f) &* 0x9E37_79B9_7F4A_7C15
            var sized = params
            sized.width = p.difficulty.fragmentSize
            sized.height = p.difficulty.fragmentSize
            return Generator.makeLevel(id: 0, paintingId: paintingId, fragment: f, params: sized, seed: seed)
                ?? Generator.makeLevel(id: 0, paintingId: paintingId, fragment: f, params: params, seed: seed)
        }
    }
}

// MARK: - Challenge link

struct PhotoChallenge: Equatable {
    static let currentVersion = 2
    static let maxPayloadBytes = 600

    var version: Int = PhotoChallenge.currentVersion
    var difficulty: PhotoDifficulty
    var palette: [RGB]
    var pixels: [UInt8]
    var senderName: String
    /// Sender's moves per fragment (0...255 each).
    var senderMoves: [Int]

    init(version: Int = PhotoChallenge.currentVersion, difficulty: PhotoDifficulty, palette: [RGB], pixels: [UInt8],
         senderName: String, senderMoves: [Int]) {
        self.version = version
        self.difficulty = difficulty
        self.palette = palette
        self.pixels = pixels
        self.senderName = NameFilter.sanitize(senderName)
        self.senderMoves = senderMoves
    }

    init(photo: PhotoPainting, senderName: String, senderMoves: [Int]) {
        self.init(difficulty: photo.difficulty, palette: photo.palette, pixels: photo.pixels, senderName: senderName,
                  senderMoves: senderMoves)
    }

    /// Binary: version, difficulty, colour count, palette RGB, pixels 4 bits each, move count + moves, name length, name UTF-8.
    func payload() -> [UInt8] {
        var out: [UInt8] = [UInt8(version), UInt8(difficulty.rawValue), UInt8(palette.count)]
        for c in palette {
            func b(_ v: Double) -> UInt8 { UInt8(max(0, min(255, Int((v * 255).rounded())))) }
            out += [b(c.r), b(c.g), b(c.b)]
        }
        var i = 0
        while i < pixels.count {
            let hi = pixels[i] & 0x0F
            let lo = i + 1 < pixels.count ? pixels[i + 1] & 0x0F : 0
            out.append(hi << 4 | lo)
            i += 2
        }
        let nMoves = painting.fragmentCount
        out.append(UInt8(nMoves))
        for k in 0..<nMoves { out.append(UInt8(max(0, min(255, k < senderMoves.count ? senderMoves[k] : 0)))) }
        let name = Array(senderName.utf8.prefix(32))
        out.append(UInt8(name.count))
        out += name
        return out
    }

    /// base64url without padding.
    func encode() -> String {
        Data(payload()).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    /// Validates everything (sizes, palette indexes, name filter). Nil for any malformed input.
    static func decode(_ s: String) -> PhotoChallenge? {
        guard s.count <= 820 else { return nil }
        var b64 = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64 += "=" }
        guard let data = Data(base64Encoded: b64) else { return nil }
        let bytes = [UInt8](data)
        guard bytes.count >= 3, bytes.count <= maxPayloadBytes else { return nil }
        guard Int(bytes[0]) == currentVersion, let diff = PhotoDifficulty(rawValue: Int(bytes[1])) else { return nil }
        let nColors = Int(bytes[2])
        guard nColors >= 1, nColors <= PhotoPixelizer.maxColors else { return nil }
        var i = 3
        guard bytes.count >= i + nColors * 3 else { return nil }
        var palette: [RGB] = []
        for _ in 0..<nColors {
            palette.append(RGB(r: Double(bytes[i]) / 255, g: Double(bytes[i + 1]) / 255, b: Double(bytes[i + 2]) / 255))
            i += 3
        }
        let count = diff.size * diff.size
        let packed = (count + 1) / 2
        guard bytes.count >= i + packed + 2 else { return nil }
        var pixels: [UInt8] = []
        for k in 0..<packed {
            pixels.append(bytes[i + k] >> 4)
            if pixels.count < count { pixels.append(bytes[i + k] & 0x0F) }
        }
        guard pixels.allSatisfy({ Int($0) < nColors }) else { return nil }
        i += packed
        let nMoves = Int(bytes[i])
        i += 1
        guard nMoves == PhotoDifficulty.split * PhotoDifficulty.split, bytes.count >= i + nMoves + 1 else { return nil }
        let moves = (0..<nMoves).map { Int(bytes[i + $0]) }
        i += nMoves
        let nameLen = Int(bytes[i])
        i += 1
        guard nameLen <= 32, bytes.count == i + nameLen,
              let name = String(bytes: bytes[i..<(i + nameLen)], encoding: .utf8), NameFilter.isAllowed(name) || name.isEmpty
        else { return nil }
        return PhotoChallenge(difficulty: diff, palette: palette, pixels: pixels, senderName: name, senderMoves: moves)
    }

    /// "<photo_link_base>#<payload>" (the fragment never reaches a server).
    func url(base: String) -> URL? { URL(string: base + "#" + encode()) }

    static func from(url: URL) -> PhotoChallenge? {
        guard let f = url.fragment, !f.isEmpty else { return nil }
        return decode(f)
    }

    var painting: PhotoPainting {
        PhotoPainting(width: difficulty.size, height: difficulty.size, palette: palette, pixels: pixels, difficulty: difficulty,
                      seed: PhotoPixelizer.seed(pixels: pixels, difficulty: difficulty))
    }
}

// MARK: - Sender name filter (docs/09 1.3: no free text but the name)

enum NameFilter {
    static let maxLength = 16

    /// Ready-made nicknames for players who do not type a name.
    static let presetNicks = ["Restorer", "Curator", "Painter", "Beetle", "Ladybug", "Mona", "Vincent", "Hokusai",
                              "Реставратор", "Куратор", "Художник", "Жучок", "Коровка", "Мона", "Винсент", "Хокусай"]

    /// Stop-word stems in 6 languages (en, ru, de, fr, es, it); compared on the lower-cased name without spaces.
    private static let stopStems = ["fuck", "shit", "bitch", "cunt", "dick", "nigg", "fag", "whore", "slut", "porn", "sex",
                                    "nazi", "hitler", "rape", "хуй", "хуё", "хуе", "пизд", "бля", "ебa", "еба", "ебу", "сука",
                                    "мудак", "пидор", "шлюх", "залуп", "fick", "scheiss", "hure", "fotze", "merde", "putain",
                                    "salope", "connard", "puta", "mierda", "cabron", "coño", "cazzo", "merda", "stronz",
                                    "troia", "vaffan"]

    /// Letters, digits and spaces only, <= 16 characters, no stop words.
    static func isAllowed(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed.count <= maxLength else { return false }
        guard trimmed.unicodeScalars.allSatisfy({ CharacterSet.letters.contains($0) || CharacterSet.decimalDigits.contains($0)
            || $0 == " " }) else { return false }
        let flat = trimmed.lowercased().replacingOccurrences(of: " ", with: "")
        return !stopStems.contains { flat.contains($0) }
    }

    /// Keeps letters, digits and single spaces, cuts to 16; a blocked name becomes "".
    static func sanitize(_ name: String) -> String {
        var out = ""
        for ch in name where ch.isLetter || ch.isNumber || ch == " " {
            if ch == " " && (out.isEmpty || out.hasSuffix(" ")) { continue }
            out.append(ch)
        }
        out = String(out.prefix(maxLength)).trimmingCharacters(in: .whitespaces)
        return isAllowed(out) ? out : ""
    }
}
