# Final compile sweep: BugRestorers (after the Game/ redesign)

Scope: every `.swift` file in App/, GameCore/, Game/, UI/ and Tests/ (65 files, about 16.7k lines of Swift), plus the JSON resources and `Localizable.xcstrings`. No Swift toolchain was available, so nothing was compiled. The check was done in two ways.

**Tooling.** Scripts in `/tmp/sweep/` use tree-sitter-swift 0.7.4:
- `parse_errs.py`: a syntax pass. It found 0 parse errors in all 65 files.
- `index.py` and `check.py`: build a declaration index (types, funcs, inits, enum cases with associated-value labels, properties) and check every call against it. The check covers argument labels (with defaults, trailing closures and variadics), duplicate members across extensions, and member names that do not resolve.
- `memberwise.py`: checks memberwise-init label order.
- Every result was then sorted by hand: SDK APIs, Codable-synthesised inits and trailing-closure false positives were dropped.

**Manual reading.** I read these files in full: Solver, GameSession, Generator, Rules, Hint, Board, LevelModel, Species, GameSessionBridge, GameView, BoardCanvas, Theme, RulesTests and GeneratorTests. I also checked every call site of the changed APIs: `isDeadEnd`, `preview(at:)`, `betterTap`, `defaultFreeUndos`, `freeUndosLeft`, `Solver`, `Hint.next(... solver:)`, `Theme.grimeColors` and `grimeIsLight`, and all `Theme.*` / `ButtonKind` members.

## Fixes made

| File:line | Issue | Fix |
|---|---|---|
| GameCore/Economy.swift:458-471 | `consumeFreeUndo` still used the old rule (1 free undo per level, from level 15). This contradicted `GameSession.defaultFreeUndos` (3 up to level 60, then 1; daily/event 1). | Added `nonisolated static func freeUndos(forLevel:)`, which delegates to `GameSession.defaultFreeUndos(levelId:)` so there is one source of truth. `consumeFreeUndo` now counts up to that number. |
| GameCore/Economy.swift:386 | `startLevel` reset a Bool. | Now resets the counter: `s.freeUndosUsed = 0`. |
| GameCore/PlayerState.swift:293-294, 362 | `freeUndoUsed: Bool` cannot hold 3 undos. | Changed to `freeUndosUsed: Int = 0`, decoded tolerantly. Old saves only lose a transient per-level flag, and no other code or test used the old key. |
| Tests/EconomyTests.swift:153 | `testFreeUndoFromLevel15` asserted the old rule, so it would have failed. | Replaced with `testFreeUndosPerLevel`: the rule table, 3 undos at level 15, 1 at level 61, reset on a new attempt. |
| GameCore/API.md:109-110 | Docs described the old rule. | Updated. |
| README.md:14, 64-65 | README said "Xcode 15 or newer". The code relies on Xcode 16's `@MainActor` View (see risk 1). New Xcode 26 templates default to MainActor isolation. | Now requires Xcode 16+. Added the build settings Default Actor Isolation = nonisolated and Approachable Concurrency = No. |

## Verified with no change needed

- **Redesign code is clean.** Solver, GameSession (`isDeadEnd`, lazy solver, nonisolated `defaultFreeUndos`), the Hint solver path, GameView (`DeadEndBanner`), BoardCanvas (press-and-hold `DragGesture`, `better` marker) and the Theme palette have no undefined symbols, label mismatches or isolation problems under Xcode 16 in Swift 5 mode.
- **Switches.** All switches over `Phase`, `SpecialCell`, `Species` and `EatFeedback` are exhaustive.
- **Duplicates.** No duplicate declarations: the `Theme.font` pair is a legal overload, and the remaining hits were protocol requirements and their default implementations.
- **iOS version.** No iOS 17-only APIs. The borderline ones are iOS 16: `Font.system(_:design:weight:)`, `.numericText()`, `ImageRenderer`, `AnyShape`. `onChange` uses the iOS 16 one-parameter form.
- **ForEach.** Every `ForEach` without `id:` iterates an `Identifiable` type.
- **Localization.** All 225 literal `L`/`LF` keys exist in `Localizable.xcstrings` with en and ru, and the `LF` placeholder counts match. Dynamic key families also exist: `tab.`, `pack.`, `booster.`, `product.`, `offer.`, `species.`, `hall.`, `tut.`.
- **JSON.** All four files are valid. `levels_bugs.json` has 200 levels, ids 1..200, and exactly the `LevelDef` keys (`id, paintingId, fragment, width, height, grime, layers, special, charges, par, solution, difficulty, newMechanic, seed`) with the right types. The array lengths are W*H, every solution move has 3 entries, and every `paintingId` exists. `paintings.json` matches `Painting` (54 entries: 50 at 20x20, 4 masterpieces at 30x30).
- **Golden values.** I re-ran `tools/gen_levels.py --golden` (Python). All five golden levels in GeneratorTests match the Python output.

## Confidence

- **About 65%** that the app and test targets build on the first try with Xcode 16+, Swift 5 language mode, Minimal concurrency, the README settings, and the SPM packages at the documented major versions.
- **About 30%** with Xcode 15 (Swift 5.9).
- **About 25%** with an untouched Xcode 26 template (MainActor default isolation).

The remaining risk is mostly SDK and toolchain detail, not project-internal symbol errors. No unresolved project symbols remain.

## Most likely compile errors still possible

1. **"Call to main actor-isolated initializer/property ... in a synchronous nonisolated context"**
   - Cause: Xcode 15, Swift 6 mode, or Strict Concurrency = Complete. Examples: `GameView.init` creating `GameController`, and view helper properties that read `Economy.shared`.
   - Fix: use Xcode 16+ with Swift 5 and Minimal. Otherwise add `@MainActor` to the offending View struct or init.
2. **Errors across GameCore/Game in Xcode 26.** The new-project default `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` affects Codable conformances, `Task.detached` in StoreService, and nonisolated statics.
   - Fix: set Default Actor Isolation = nonisolated and Approachable Concurrency = No (now in the README).
3. **GoogleMobileAds / UMP symbol drift** (`RewardedAd.load(with:request:)`, `MobileAds.shared`, `Request`, `ConsentInformation`).
   - Cause: the code targets GMA v12 and UMP 3.x. With v11, the `GAD`-prefixed names apply.
   - Fix: pin GMA "Up to Next Major" 12.x, or rename as described in the AdsService.swift header comment. Firebase RC/Analytics names are stable.
4. **"The compiler is unable to type-check this expression in reasonable time"** on long CGFloat expressions in BugShape.swift, BoardCanvas.swift (`noise`, `drawCracks`) or SoundEngine.swift.
   - Fix: split the expression into local `let`s with explicit `CGFloat` / `Double` types.
5. **Test target: "No such module 'BugRestorers'" or missing symbols.**
   - Cause: the Product Module Name is not `BugRestorers`, the Host Application is not set, or Game/ / GameCore/ files are not in the app target.
   - Fix: follow README steps 3-4.
6. **Warnings only (they will not stop the build):**
   - `onChange(of:perform:)` and `mask(_:)` deprecations on newer SDKs.
   - Possible "assuming you mean Optional.none" warnings on `EatFeedback.none` comparisons.

## Non-compile notes

- `GameSession.updateDeadEnd()` runs the solver synchronously on the main thread after every settled move, with up to 20k nodes. On 10x10 boards this could cause a short hitch; profile it on device.
- `Economy.consumeFreeUndo` is no longer used by the app (GameSession tracks free undos in play). It is kept, now consistent, for API and test compatibility.
