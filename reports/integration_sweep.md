# Integration and compile sweep: Bug Restorers (Жуки-реставраторы)

Date: 2026-12-08. Scope: the three parallel changes (the juice layer, levels 201–500 with 6 mechanics, and gems/VIP/passes), merged and checked as a whole. No Swift compiler was available, so the "compiler" was a set of static tools (section C). All edits were made in a scratch copy and copied back. Before copying, I checked that every target file on the mount was unchanged from the snapshot I worked on.

## A. Monetization hooks (fixes)

| What | Where |
|---|---|
| TopBar gems/VIP taps open the shop (`topbar_gems`, `vip`) | UI/HomeView.swift:22-24 |
| Fail screen: gem continue button with the current escalating price plus the next price (`fail.gems_next`) | UI/FailView.swift:29-35, 90-109 |
| Continue-for-gems grants +3 ladybugs and selects the ladybug | App/GameSessionBridge.swift:303-311; UI/GameView.swift:425 |
| Free undos = base + `Economy.vipExtraFreeUndos` | App/GameSessionBridge.swift:125 |
| In-level boosters: `BoosterPayment` (stock/coins/gems) and a buy popup with a coins and a gems price when stock is empty | App/GameSessionBridge.swift:253-300; UI/GameView.swift:65, 312-367, 489-494, 724-763 (`BoosterBuyPopup`) |
| Star chest: skip timer for gems | UI/AlbumView.swift:205-210 |
| Lives empty: refill for gems | UI/LevelStartPopup.swift:241-248 |
| Auto-paywall after a campaign win on level ≥ 20, gated by `canAutoShowPaywall` and at most once a day (UserDefaults `vip_auto_paywall_day`) | App/RootView.swift:171, 186-190, 194-210 |
| Settings: Manage subscription (`AppStore.showManageSubscriptions`); Restore, Privacy and Terms already existed | UI/SettingsView.swift:71-74 |
| `AppLinks.terms` = Apple standard EULA | UI/Bridges.swift:196-199 |

## B. Mechanics in the UI (fixes)

- **UI/BoardCanvas.swift:924-1149.** The `Special cells 201+` section is complete:
  - Tunnels: a burrow with a coloured ring and the pair number.
  - Two-tone cells: a clipped second half with its own colour-blind pattern.
  - Mould: a fringe, and a flash when it hardens.
  - Resin: a drop.
  - Arrow: an arrowhead.
  - Key, and a lock that animates open.
- **UI/BoardCanvas.swift:40-43, 76, 185, 288-293.** `EatAnimation` now carries `hardened` and `unlocked`, so the board does not jump before the eat animation finishes.
- **UI/BoardCanvas.swift:606-633.** Bugs dive into and out of tunnels (`tunnelHop`, line 1137).
- **UI/TutorialOverlay.swift:7-37.** The tutorials `tut.lock`, `tut.resin`, `tut.arrow`, `tut.mold`, `tut.bridge` and `tut.tunnel` show on a mechanic's first level until that level is won.
- **UI/LevelStartPopup.swift:63-75.** Level start shows a "New: <mechanic>" chip.
- **Resources/Localizable.xcstrings.** 21 keys added in both en and ru:
  - `tut.*` ×6
  - `hall.russian_classics`, `hall.islamic_art`, `hall.chinese_painting`, `hall.art_nouveau`
  - `mech.*.name` ×6
  - `level.new_mechanic`, `booster.buy_use`, `chest.skip`, `fail.gems_next`, `settings.manage_subscription`

  `settings.terms` now says "(EULA)". The original key order is kept.

## C. Compile sweep

Tools are in /tmp/integ/tools/ and are built on tree-sitter-swift:

- **index.py:** declarations, references, call labels, duplicates and access.
- **switches.py:** switch exhaustiveness.
- **mainactor.py:** MainActor isolation.
- **strings_check.py:** string keys and format specifiers, en against ru.
- **parse_errors.py:** parse errors.

Results after the fixes:

- No unresolved types, members or call labels in project code. What remains is SDK noise.
- The DUP hits are protocol default implementations, CodingKeys and Theme.font overloads, all legal.
- No enum switch is missing a case; the NOENUM hits are switches over non-enum values and have a `default:`.
- One MainActor note: `GameSession.defaultFreeUndos` is nonisolated and pure, so it is fine.
- No iOS 17-only APIs, and no two-parameter `onChange`.
- String keys: 0 missing in en or ru. Dynamic keys (`product.*`, `vip.plan.*`, `vip.price_per.*`, `tut.*`, `mech.*`, `hall.*`) were checked against their enums. Format specifiers match between en and ru.
- All JSON and plist resources are valid.
- Remote Config: 53 keys, consistent across the enum, the plist and tools JSON.
- levels_bugs.json: all 500 levels have every key. Mechanic counts: locks 96, resin 83, arrows 70, mould 61, two-tone 55, tunnels 50.
- `LevelDef` decodes the new keys as optional, so levels 1–200 still decode.
- The parse errors in StoreService.swift are tree-sitter's known false positive on `try? await`, not real errors.

I found no compile errors in the other three agents' code. All the fixes above are missing wiring, not compile errors.

## D. Web playtest

web-playtest/index.html:

- **New level-picker group "Механики 201–500 (выборка)" (line 2801).** It holds levels 201, 251, 300, 301, 351, 401, 451 and 500, embedded together with their paintings.
- **Rules ported 1:1 from tools/gen_levels.py:**
  - `cellsToEatMech` (433) and `moldHardens` (489).
  - `applyCells` now returns `hardened` and `unlocked`.
  - Solver: `SolverMech` (616), the relaxed `_eatMech`, `bite` (712), `_splitMech` (737), and the relaxed moves and lower bound.
- **Rendering and juice:** drawing of tunnels, mechanics and locks (1867-1907), animated unlocks and hardening, and the tunnel dive. The juice layer is kept.

Test: `node /tmp/integ/web.test.js [index.html] [web_fixture.json]` → **OK 2269/2269 checks, 76 levels, about 0.7 s.** For every embedded level it checks:

- The painting exists.
- The solution replays legally: charges, freed sleepers, board clean at the end, and moves = par.
- On levels 140+, the solver's `bestUnlimited` par equals the level's par, and the level is not a dead end at start.

For the 8 mechanic levels, it also compares `cellsToEat` for every species × cell at every step, plus hardened cells, layers and grime, against a fixture from gen_levels.py (/tmp/integ/tools/web_fixture.py). The fixture is regenerated by `python3 -I web_fixture.py index.html web_fixture.json`.

## Remaining risks

1. **No real compiler was run.** The static tools do not type-check generics, result builders or overload resolution.
2. **ViewModifier bodies** in Juice.swift rely on implicit `@ViewBuilder` on `body(content:)`. This is fine on Xcode 16, but the risk is there.
3. **VIPState** decodes through `init(from:)` declared in an extension. This compiles only if the memberwise init isn't needed elsewhere. I checked that it isn't, but by grep only.
4. **`rc`/`store` properties** became private or internal in the agents' code. Every use I found is in the same file.
5. **Not reviewed by hand** beyond the tool pass: the StoreKit 2 subscription code (`Product.SubscriptionInfo.Status`, `RenewalInfo`), ShopView, VIPView, MonthlyPassView, PassView, OfferPopup, Passes, Skins, Solver/Generator mechanic code, and Tests.
6. **Two-tone cells in colour-blind mode** draw two patterns in one cell. This needs a check on a device.
7. **The once-a-day auto-paywall key** uses the device's local day (`DayKey`), not the server clock.
8. **Paid boosters** check for a target before charging: hint first computes the hint move, undo first checks `canUndo`. The ladybug always applies. One edge case remains: `session.undo(paid:)` returning false after the charge would not refund. That is not reachable, because `canUndo` is checked first.

## Honest compile-first-try estimate

**About 60–65%** that the project builds with zero errors on the first try. My most likely failure points are StoreKit 2 API details, result-builder inference in the new views, and actor-isolation warnings that become errors under strict concurrency. Any errors that do show up should be few, local and quick to fix. I expect no design-level problems.
