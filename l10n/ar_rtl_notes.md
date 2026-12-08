# Arabic (ar): RTL review notes for BugRestorers/UI/

I read GameView, HomeView, SquadBar and ShopView quickly. In RTL, SwiftUI mirrors HStack order, `.leading`/`.trailing` alignments and padding. It does **not** mirror `.offset(x:)`, `.position(x:)`, `rotationEffect`, Shape/Path coordinates or `chevron.right`/`chevron.left` symbols.

## Fix needed: hard-coded x offsets on mirrored overlays
An overlay pinned to `.topTrailing` or `.topLeading` moves to the other corner in RTL, but its `offset(x:)` keeps the same sign. Badges then sit inward or get clipped. Fix: flip the sign with `@Environment(\.layoutDirection)`, or use padding on the alignment edge.
- `HomeView.swift:141-143`: tab bar `BadgeMark` at `.topTrailing`, `.offset(x: -6, y: -4)`.
- `HomeView.swift:446`: `SideButton` `Badge` at `.topTrailing`, `.offset(x: 4, y: -4)`.
- `HomeView.swift:620-625`: current-level ant at `.topTrailing`, `.rotationEffect(.degrees(20))` + `.offset(x: 18, y: -16)`. Both the rotation and the offset need flipping.
- `SquadBar.swift:109-116`: charge counter at `.topTrailing`, `.offset(x: 6, y: -6)`.
- `SquadBar.swift:118-125`: bonus star at `.topLeading`, `.offset(x: -5, y: -5)`.
- `ShopView.swift:183-188`: Passes-tab red dot at `.topTrailing`, `.offset(x: 2, y: -2)`.
- `ShopView.swift:622-642`: gem-card "+N%" badge (`.topLeading`, `x: -4`) and the "xN first purchase" badge (`.topTrailing`, `x: 4`).

## Fix needed: arrows and directional symbols
- `ShopView.swift:517` and `ShopView.swift:834`: `Image(systemName: "chevron.right")` row disclosure. Use `chevron.forward` so it points left in RTL.
- `ShopView.swift:112`: `chevron.down` is fine.
- `GameView.swift:993`: `arrow.uturn.backward` (undo) mirrors automatically, which is expected for undo. Check the booster `symbolName` for `.undo` (SquadBar booster row): if it is `arrow.uturn.left`, switch it to `.backward`.

## Check: game board and map must not mirror
- The game board (BoardCanvas, used from GameView) must stay left-to-right. Tutorial and species texts say "left/right" and "row" about the real grid. If any board layer uses HStack/LazyHGrid, or hit-testing mixes mirrored and unmirrored coordinates, pin it with `.environment(\.layoutDirection, .leftToRight)`.
- `HomeView.swift:496-519` (`MapRowView`): nodes are placed with `.position(x: geo.size.width * x)`, and `MapPathSegment` uses absolute coordinates. Neither mirrors, so they stay consistent with each other. Do not mirror one without the other.
- Progress bars and fills (Pass/Monthly/Album views, outside the 4 files read): any `ZStack(alignment: .leading)` plus `frame(width: w * progress)` fills from the right in RTL, which is correct. Any `.offset(x:)` or `.position`-based fill does not mirror, so check those.

## Text and bidi
- Mixed number strings: "3 / 17" with spaces can show as "17 / 3" in RTL. The Arabic strings use `%ld/%ld` without spaces (`game.moves`, `pass.year.sets`). Keep it that way. `GameView.movesBox` uses `.fixedSize` + `.monospacedDigit`, which is fine.
- Strings built in code: `Text("x\(count)")` (SquadBar:178), `"+\(percent)%"` (ShopView:624) and `"%.1f%%"` (ShopView odds). These are LTR fragments in RTL text. They are acceptable, but `Text("\u{2066}x\(count)\u{2069}")` keeps them atomic.
- Brand names in Latin (`Bug Restorers`, `Game Center`, `App Store`, `VIP`) are embedded in Arabic sentences and render correctly. Line breaks around them can look odd in narrow labels.
- `VStack(alignment: .leading)` blocks (GameView header 868, Shop rows 266/297/381/405/493/545/825) mirror to right alignment automatically, which is correct. `.multilineTextAlignment(.center)` is fine.
- `ShopView.swift:161,166`: `.padding(.leading, 16)` / `.padding(.trailing, 12)` mirror correctly. No change needed.
- Arabic text runs about 10-25% longer in places. The tab bar (`HomeView` 11 pt, `minimumScaleFactor 0.7`) and SquadBar names (0.6) may shrink. Check `tab.collections`, `home.daily_puzzle`, `game.cells_left`.

## Quick test
Run the scheme with Arabic, or use the scheme option "Right-to-Left Pseudolanguage", and look at: Home map + tab bar badges, the in-level squad bar and booster row, Shop tabs and gem cards, and the Dead-end banner.
