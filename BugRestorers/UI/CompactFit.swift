import SwiftUI

// MARK: - Compact-screen fit (review round 12, iPhone SE 375 x 667)
//
// On the SE some popups (video ladder) and the home medallion rails were taller than the space they got: the
// popup frame ran off the bottom of the screen and the home rails pushed the hall title under the top bar.
// These helpers shrink the whole block uniformly (text stays proportional, nothing is cut or truncated) only
// when its natural height does not fit; on bigger screens they change nothing.

private struct CompactFitHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Measures the content's own height and scales it down when that height is taller than `available`
/// (minus `margin`, kept free for overhangs such as a popup's ribbon). Content that exactly fills the
/// space (a popup with a scroll view inside) is left alone.
struct ShrinkToFitHeight: ViewModifier {
    let available: CGFloat
    var margin: CGFloat = 0
    var anchor: UnitPoint = .center
    var minScale: CGFloat = 0.72
    @State private var natural: CGFloat = 0

    private var scale: CGFloat {
        guard available > 0, natural > available + 0.5 else { return 1 }
        let room = max(1, available - margin)
        return max(minScale, min(1, room / natural))
    }

    func body(content: Content) -> some View {
        content
            .background(GeometryReader { g in
                Color.clear.preference(key: CompactFitHeightKey.self, value: g.size.height)
            })
            .onPreferenceChange(CompactFitHeightKey.self) { v in
                if abs(v - natural) > 0.5 { natural = v }
            }
            .scaleEffect(scale, anchor: anchor)
    }
}

extension View {
    /// Uniformly shrinks the view when its natural height overflows `available` (see ShrinkToFitHeight).
    func shrinkToFit(height available: CGFloat, margin: CGFloat = 0, anchor: UnitPoint = .center,
                     minScale: CGFloat = 0.72) -> some View {
        modifier(ShrinkToFitHeight(available: available, margin: margin, anchor: anchor, minScale: minScale))
    }
}

/// A column (home medallion rail) that takes whatever height its parent offers instead of forcing its own:
/// laid out at its natural height from the top, and shrunk from the top when it is taller than that space.
struct TopFitColumn<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        GeometryReader { g in
            content
                .fixedSize(horizontal: false, vertical: true)
                // Never below 0.9: the rail captions are 13.5 pt on compact screens (HomeLayout.captionSize), so
                // they stay >= 12 pt (review round 12: at 0.7 they fell to ~8 pt on the SE).
                .shrinkToFit(height: g.size.height, anchor: .top, minScale: 0.9)
                .frame(width: g.size.width, height: g.size.height, alignment: .top)
        }
    }
}

/// Multi-line text whose lines are about the same length (review round 12: "…, а не / на холсте." left one
/// dangling word on the last line). Tries 1, 2, 3 ... `maxLines` balanced lines and keeps the first that fits
/// the width; falls back to normal wrapping (e.g. CJK without spaces). Font, colour, alignment come from outside.
struct BalancedText: View {
    let text: String
    var maxLines: Int = 4

    init(_ text: String, maxLines: Int = 4) {
        self.text = text
        self.maxLines = maxLines
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(text).lineLimit(1).fixedSize()
            if maxLines >= 2 { Text(Self.split(text, lines: 2)).fixedSize() }
            if maxLines >= 3 { Text(Self.split(text, lines: 3)).fixedSize() }
            if maxLines >= 4 { Text(Self.split(text, lines: 4)).fixedSize() }
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Breaks `text` at spaces into `lines` lines of roughly equal character count.
    static func split(_ text: String, lines: Int) -> String {
        let words = text.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard lines > 1, words.count > 1 else { return text }
        var out: [String] = []
        var current = ""
        var linesLeft = lines
        var charsLeft = text.count
        for w in words {
            if current.isEmpty {
                current = w
                continue
            }
            let target = Double(charsLeft) / Double(max(1, linesLeft))
            let longer = Double(current.count + 1 + w.count)
            let shorter = Double(current.count)
            if linesLeft > 1, longer > target, abs(longer - target) > abs(shorter - target) {
                out.append(current)
                charsLeft -= current.count + 1
                linesLeft -= 1
                current = w
            } else {
                current += " " + w
            }
        }
        if !current.isEmpty { out.append(current) }
        return out.joined(separator: "\n")
    }
}
