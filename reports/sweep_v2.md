# Sweep v2: compile sweep without a compiler

8 December 2026. Scope: `BugRestorers/` (111 Swift files, 38k lines: App, GameCore, Game, UI, Tests) plus Resources, `tools/gen_levels.py` and `web-playtest/`. Scripts are in `/tmp/sweep2/`.

## Method

- **Index:** `/tmp/sweep2/index.py` uses tree-sitter-swift (pip `tree_sitter` and `tree_sitter_swift`). It found 581 types, 5.7k member declarations, 21.9k calls and 23k member references.
- **Parser gaps:** 22 nodes did not parse, all in `StoreService.swift` and `SoundEngine.swift`. These are grammar limitations on valid code. I checked those files by grep and by reading.
- **Checks (one script each):**
  - `dups.py`: duplicate types and members across v1/v2 files and extensions, property-vs-method name clashes, static-vs-instance name clashes.
  - `check.py` / `inits.py` / `memberwise.py`: argument labels against every declaration, including default arguments, trailing closures and memberwise inits (a struct that declares an init in its body loses its memberwise init).
  - `cases.py`: labels of enum-case payloads, for example `Analytics.log(.x(...))` against both AnalyticsEvent and AnalyticsEventV2.
  - `static.py` / `typed.py` / `unknown.py` / `implicit.py`: `Type.member`, `X.shared.member`, unresolved free calls and implicit `.member` names.
  - `switch.py`: switches with no `default` must cover every enum case.
  - `codable.py`: CodingKeys against stored properties, and the keys that custom `init(from:)` and `encode` use.
  - `actor.py`: `@MainActor` members used from nonisolated code.
  - `private.py`: `private` members used from extensions in other files.
  - Imports, and iOS 17+ APIs (deployment target is iOS 16).
  - `loc.py` / `loc2.py`: localization keys (see below).
- **Localization:** every static `L`/`LF`/`LP`/`Text("a.b")` key, plus the expanded dynamic keys (`booster.*`, `product.*` for all 27 ProductIDs, `offer.*`, `tab.*`, `rarity.*`, `mech.*`, `decor.*`, `vip.*` and others), plus the 237 `name_key`/`title_key` values in skins.json and museum.json. Each must exist in `Localizable.xcstrings` with both en and ru.
- **JSON:** all 5 JSON files and the 2 plists parse. Their shape was checked against the Codable structs:
  - LevelDef against levels_bugs.json: all keys present, 500 ids in order, array sizes consistent, every paintingId exists.
  - SkinsFile, MuseumFile, CardsFile and Painting against their JSON files.

## Fixes

1. **`GameCore/PopupQueue.swift:156`: real compile error.** `static func priority(_:)` is isolated to `@MainActor PopupQueue`, but nonisolated `PopupRequest.init` calls it (`:137`). Error: "call to main actor-isolated static method in a synchronous nonisolated context". Fix: made it `nonisolated` (it is a pure switch).
2. **`UI/DailyRewardView.swift:67`: deprecation warning and a behaviour bug.** It used the deprecated `DailySystems.rewardCycle[d]`, the static v1 cycle. The tiles therefore showed v1 rewards while claiming paid out the RC cycle. Now uses `daily.rewardCycle[d]`.
3. **`Resources/Localizable.xcstrings`: missing key.** `offer.rescue_no_gems` (en/ru) was missing. `OfferTrigger.rescueNoGems` can reach `OfferPopup`, which shows `L("offer.\(trigger)")`. Without the key it showed the raw key. Catalog now has 837 keys, all with en and ru.
4. **`BugRestorers/README.md:46,51`: setup instructions.**
   - The test-target list missed `MonetizationTests`, `OnboardingShowcaseTests` and `V2Tests`, so those tests would silently never run. Added them.
   - `Game/API.md` and `GameCore/API.md` added to the "do not add to target" list: two files with the same name produce `Multiple commands produce .../API.md`.
5. **`reports/fix_round3.md` section 6:** filled with real check results (see below).

### Checked and clean

- **Labels:** every argument-label mismatch the scripts reported was a false positive (variadic `LF`, trailing closures, initializers declared in extensions, property wrappers).
- **No duplicate declarations** between v1 and v2 files.
- **`canOfferRewarded`:** the property `canOfferRewarded` and the method `canOfferRewarded(_:)` have different full names, so this is legal, and every call site passes an argument.
- **Static plus instance members with the same name are legal:** `DailySystems.rewardCycle`, `RewardBundle.coins`/`.gems`, `LevelDef.fragment`, `Album.speciesLevel`, `Museum.frameTier`.
- **Switches:** all switches over project enums are exhaustive.
- **Codable:** no key mismatches.
- **`private` access:** nothing is used across files.
- **Platform:** no iOS 17+ API, and no missing `import` (SwiftUI, UIKit, Combine).
- **SDK imports:** every Firebase, GoogleMobileAds and UMP import is behind `#if canImport`.
- **Tests and concurrency:** test classes that touch `@MainActor` types are `@MainActor`.

## fix_round3 section 6 results

- **`/tmp/sweep2/replay_levels.py`**
  - `verify_level`: 500/500 pass.
  - Rebuilding all 500 levels from seeds (23 s) gives output byte-identical to `levels_bugs.json`.
- **`/tmp/sweep2/web_replay.test.js` (node)**
  - The web Core replays the 76 embedded levels and all 500 JSON levels cleanly, each in exactly par moves.
  - Across 7,233 moves, `cellsToEat` matches Python's `cells_to_eat` with 0 differences.
  - Three stars are reachable from the start on 497/500 levels. On levels 230, 240 and 486 the solver hits its node limit, so the result is unknown.
- **Found:** 15 of the 76 embedded web levels are stale: 1–8, 11, 13–16, 301 and 451. Not fixed here: re-embedding them is round-3 data work.

## Chance of compiling on the first try: about 30%

The static checks found one definite error (fixed). What the scripts cannot see is real type checking: optionals, generic inference, CGFloat/Double mixing, and the expression-complexity limit of SwiftUI result builders in very large views. These include BoardCanvas (1.3k lines), GameView, MuseumView, ShopView and SkinFX. Given 38k lines written by many agents, I expect 1–5 errors on the first build, each fixable in minutes. The chance that the build fails only because of project setup is higher than the chance of logic errors.

## Top 5 likely Xcode errors and fixes

1. **"The compiler is unable to type-check this expression in reasonable time"**
   - Where: long Canvas arithmetic, such as `.pi * 1.4 + Double(...)` chains in BoardCanvas/SkinFX/Juice and the multi-line `sin(...) * a * exp(...)` in SoundEngine around lines 252, 284 and 323.
   - Fix: split the expression into `let` values with explicit `Double`/`CGFloat` types.
2. **Swift 6 or Strict Concurrency = Complete:** many `Sendable`/actor errors, for example the `static var cache` in `Loc` in `UI/Bridges.swift` and the Combine sinks.
   - Fix: Swift Language Version 5 and Strict Concurrency = Minimal, as the README says.
3. **`Multiple commands produce …`:** caused by `API.md` (two of them), `Info-additions.md` or `Info.plist` being in Copy Bundle Resources.
   - Fix: uncheck target membership for the docs.
4. **SDK API drift when the SDKs are linked:**
   - GoogleMobileAds before v12 uses the `GAD*` names; the code assumes v12+.
   - UMP before 3.x uses `UMPConsentInformation.sharedInstance`; the code uses the 3.x names.
   - Fix: pin GoogleMobileAds to 12.x and UMP to 3.x, or leave them unlinked (the `#if canImport` paths compile).
5. **Ambiguous use or type mismatch in a v2 SwiftUI view:**
   - For example, a ternary between different `ShapeStyle`/`Color` types, or `some View` branches.
   - Fix: wrap the branches in `AnyShapeStyle(...)`/`AnyView`, or add explicit types. The fixes are local; the error points at the line.

## Notes for the main session

- Concurrency settings (Swift 5, Minimal) come from `BugRestorers/README.md:70,177`.
- `fix_round3.md` still has other agents' placeholders: `{{PASS2}}`, `{{ARROWS}}`, `{{TUNNELS}}`, `{{FIRST}}`, `{{MM_A}}`, `{{MM_T}}`, `{{CURVE}}`, `{{WEBCHANGED}}` and `{{NODE}}`. Only `{{CHECKS}}` was filled here.
