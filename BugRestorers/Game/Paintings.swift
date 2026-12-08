import Foundation

/// Plain RGB colour (0...1), UI-framework free. In SwiftUI: `Color(red: c.r, green: c.g, blue: c.b)`.
struct RGB: Equatable, Hashable {
    var r: Double
    var g: Double
    var b: Double

    /// Parses "#RRGGBB" / "RRGGBB"; invalid input gives mid grey.
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else {
            r = 0.5; g = 0.5; b = 0.5
            return
        }
        r = Double((v >> 16) & 0xFF) / 255
        g = Double((v >> 8) & 0xFF) / 255
        b = Double(v & 0xFF) / 255
    }

    init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }
}

enum Hall: String, Codable, CaseIterable {
    case renaissance, baroque, dutch_golden_age, ukiyo_e, romanticism, impressionism, post_impressionism, modern,
         russian_classics, islamic_art, chinese_painting, art_nouveau
    /// Localization key "hall.<raw>".
    var nameKey: String { "hall.\(rawValue)" }
}

/// One painting from `Resources/paintings.json` (array, game order: painting k = levels 4k+1...4k+4).
struct Painting: Codable, Identifiable, Equatable {
    let id: String
    let titleEn: String
    let titleRu: String
    let author: String
    let authorRu: String?
    let year: Int
    let hall: String            // Hall raw value; see `hallKind`
    let factEn: String
    let factRu: String
    let width: Int              // source size, 20
    let height: Int
    let palette: [String]       // "#RRGGBB", <= 16
    let pixels: [Int]           // width*height palette indices, row-major
    let placeholder: Bool?      // true = procedural stand-in, not the real artwork

    var hallKind: Hall? { Hall(rawValue: hall) }

    /// Hall raw value of the "Masterpiece of the week" paintings (30x30, 3x3 fragments, event-only).
    static let masterpiecesHall = "masterpieces"
    var isMasterpiece: Bool { hall == Painting.masterpiecesHall }

    func title(ru: Bool) -> String { ru ? titleRu : titleEn }
    func fact(ru: Bool) -> String { ru ? factRu : factEn }
    func authorName(ru: Bool) -> String { ru ? (authorRu ?? author) : author }

    /// Source pixel colour (x = column, y = row); out of range -> grey.
    func color(x: Int, y: Int) -> RGB {
        guard x >= 0, y >= 0, x < width, y < height else { return RGB(r: 0.5, g: 0.5, b: 0.5) }
        let i = y * width + x
        guard i < pixels.count else { return RGB(r: 0.5, g: 0.5, b: 0.5) }
        let k = pixels[i]
        return k >= 0 && k < palette.count ? RGB(hex: palette[k]) : RGB(r: 0.5, g: 0.5, b: 0.5)
    }

    /// Whole painting resampled (nearest neighbour) to `w x h`, row-major.
    func resampled(width w: Int, height h: Int) -> [RGB] {
        var out: [RGB] = []
        out.reserveCapacity(max(0, w * h))
        for y in 0..<max(0, h) {
            for x in 0..<max(0, w) {
                out.append(color(x: x * width / max(1, w), y: y * height / max(1, h)))
            }
        }
        return out
    }

    /// Pixels under a level board: the painting is resampled (nearest neighbour) to 2W x 2H and
    /// fragment f takes quadrant (f % 2, f / 2): 0 top-left, 1 top-right, 2 bottom-left, 3 bottom-right.
    /// Board cell (r, c) shows source pixel (floor((fy*H + r) * srcH / 2H), floor((fx*W + c) * srcW / 2W)).
    /// Frame cells show no painting (UI draws the frame there).
    func fragmentPixels(fragment: Int, width w: Int, height h: Int) -> [RGB] {
        let fx = fragment % 2, fy = (fragment / 2) % 2
        var out: [RGB] = []
        out.reserveCapacity(max(0, w * h))
        for r in 0..<max(0, h) {
            for c in 0..<max(0, w) {
                let sy = (fy * h + r) * height / max(1, 2 * h)
                let sx = (fx * w + c) * width / max(1, 2 * w)
                out.append(color(x: sx, y: sy))
            }
        }
        return out
    }

    /// Fragment pixels for a level (uses the level's fragment and size).
    func fragmentPixels(for level: LevelDef) -> [RGB] {
        fragmentPixels(fragment: level.fragment, width: level.width, height: level.height)
    }
}

/// Loads `paintings.json` from the bundle; falls back to a single grey placeholder so the UI never crashes.
/// `paintings` = campaign paintings in game order (hall "masterpieces" excluded); `masterpieces` = the
/// event-only "Masterpiece of the week" paintings. `painting(id:)` finds both.
final class PaintingStore {
    static let shared = PaintingStore()

    private(set) var paintings: [Painting] = []
    private(set) var masterpieces: [Painting] = []
    private(set) var loadError: String?
    private var byId: [String: Painting] = [:]

    init(bundle: Bundle = .main, resource: String = "paintings") {
        var all: [Painting] = []
        if let url = bundle.url(forResource: resource, withExtension: "json"),
           let data = try? Data(contentsOf: url) {
            do {
                all = try JSONDecoder().decode([Painting].self, from: data)
            } catch {
                loadError = "paintings.json: \(error)"
            }
        } else {
            loadError = "paintings.json not found in bundle"
        }
        paintings = all.filter { !$0.isMasterpiece }
        masterpieces = all.filter { $0.isMasterpiece }
        if paintings.isEmpty { paintings = [PaintingStore.fallback] }
        for p in paintings + masterpieces { byId[p.id] = p }
    }

    func painting(id: String) -> Painting { byId[id] ?? paintings[0] }

    /// Painting of a "Masterpiece of the week" event: its RC `painting_id` if known, otherwise a stable
    /// pick among the masterpieces (FNV-1a of the event id), otherwise the first campaign painting.
    func masterpiece(eventId: String, paintingId: String?) -> Painting {
        if let id = paintingId, let p = byId[id] { return p }
        guard !masterpieces.isEmpty else { return paintings[0] }
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in eventId.utf8 { h = (h ^ UInt64(b)) &* 0x0000_0100_0000_01B3 }
        return masterpieces[Int(h % UInt64(masterpieces.count))]
    }

    /// Painting for a campaign level id.
    func painting(forLevel id: Int) -> Painting { paintings[LevelDef.paintingIndex(forLevel: id) % paintings.count] }

    func paintings(in hall: Hall) -> [Painting] { paintings.filter { $0.hall == hall.rawValue } }

    static let fallback = Painting(id: "placeholder", titleEn: "Untitled", titleRu: "Без названия", author: "Unknown",
                                   authorRu: "Неизвестный", year: 1900, hall: Hall.modern.rawValue, factEn: "", factRu: "",
                                   width: 2, height: 2, palette: ["#C8B898", "#8A7A5A"], pixels: [0, 1, 1, 0], placeholder: true)
}
