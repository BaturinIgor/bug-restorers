# Review: Game/ + UI/ + tools (compile and logic)

Scope: BugRestorers/Game/**, UI/**, Tests/RulesTests.swift, Tests/GeneratorTests.swift, Resources (levels_bugs.json, paintings.json, Localizable.xcstrings), and tools/*.py. Nothing was compiled; this is a manual review against Swift 5.9 / iOS 16 and Xcode 16.

## Verification
- Every file in scope was read for compile problems. No iOS 17-only APIs are used. Every L()/LF() key exists in the catalog in both en and ru, and placeholder counts match the arguments.
- Rules.swift and Generator.swift were checked line by line against gen_levels.py: BFS order, ray order, varnish blocking and the SplitMix64 RNG. The Swift goldens match Python. The Swift sort is unstable, but tied elements are identical, so the result is the same.
- All 200 levels re-verified after the painting swap. The boards are byte-identical; only `paintingId` changed.
- Quick sim of levels 41–60 at N=10: the smart bot wins about 79%, against 83–84% in difficulty_report. The boards did not change, so this gap is noise.

## Issues fixed
| Sev | File:line | Issue | Fix |
|---|---|---|---|
| High | Resources/paintings.json, tools/painting_meta.py | Nude or suggestive works (Birth of Venus, Garden of Earthly Delights, Liberty Leading, Bathing of a Red Horse, Creation of Adam) | Replaced with Tower of Babel, Vertumnus, The Rooks Have Returned, Lady in a Green Jacket and Young Hare. All are public domain and all authors died before 1926. Regenerated paintings.json (54 entries) and the levels: 21–24, 45–48, 53–56, 73–76, 81–84 |
| High | Game/Paintings.swift:51,126-136; tools/* | There were no masterpieces. The RC schedule references masterpiece_1 and masterpiece_2 | Added masterpiece_1..4 (Harvesters, Almond Blossoms, Bridge over Water Lilies, The Little Street): 30×30, hall "masterpieces". They are excluded from the campaign list. Added `masterpiece(eventId:paintingId:)`, which falls back to a stable hash |
| Med | UI/Bridges.swift:97 | Booster prices were hard-coded in the UI | `Economy.shared.boosterPrice(self)` (RC-backed) |
| Med | UI/Bridges.swift:155; UI/GalleryView.swift:92,220; UI/MasterpieceView.swift:17 | The gallery and event view could not resolve masterpieces | Added MasterpieceGallery (painting per event, list of completed masterpieces, completion check) |
| Med | Game/GameSession.swift:93,119,273 | restart() reset free undos to a hard-coded value, so undos bought before the level were lost | Stores `initialFreeUndos` and restores it on restart |
| Med | UI/BoardCanvas.swift:486-502 | `Int()` truncation mapped a drag at -0.4 to cell 0. When `cell` is 0, `Int(inf)` crashes | Uses `floor`, plus a `cell > 0` guard |
| Low | UI/BoardCanvas.swift (drawParticles/drawEscapes) | Long CGFloat expressions risk "unable to type-check in reasonable time" | Split into local lets |
| Low | UI/GameView.swift:297 | 10×10 boards had cells under 34 pt on a 375 pt screen | Side padding cut from 10 to 4 |
| Low | tools/gen_levels.py, sim_players.py, placeholder_paintings.py | ModuleNotFoundError when run with `python -I` | sys.path insert. gen_levels also skips the masterpieces hall, and pixelize handles 30×30 |

## For the App/GameCore reviewer
- App/GameSessionBridge.swift:87 calls `paintings.painting(id: event?.string("painting_id") ?? "")`. If `painting_id` is missing, this falls back to the first painting. It should call `PaintingStore.shared.masterpiece(eventId:paintingId:)`.

## Remaining risks
- docs/02 still lists Venus and Red Horse. The docs need updating; docs/06 already recommends the replacement.
- Borderline works are still in the set: Third of May (violence), The Swing (suggestive) and Sistine Madonna (putti). These need a content-rating check.
- The Wikimedia file names in pixelize `--download` are unverified, and the art is still placeholder.
- If the event schedule changes, a completed masterpiece may map to its fallback painting.
- The fail rule is "no legal move", which is broader than the spec's "charges = 0". FailView offers no undo.
- `Text("\(int)")` literals may be auto-extracted into the String Catalog.
- The project relies on Xcode 16 inferring @MainActor for View helpers. Under Xcode 15 there would be warnings or errors on `Economy.shared` and similar calls.
