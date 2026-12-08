# Review: GameCore + App (compile and logic review)

Scope: `BugRestorers/GameCore/**`, `BugRestorers/App/**`, `Resources/RemoteConfigDefaults.plist`, `tools/remote_config_defaults.json`, `Tests/EconomyTests.swift`, `Tests/AlbumTests.swift`, plus doc 04 section 3.6.
Method: every file was read in full and checked by hand as a compiler would (Swift 5.9, iOS 16, Xcode 16 SDK). No Swift toolchain was available, so nothing was built. Every GameCore symbol used from `UI/` and `App/` was checked by script: all member names, argument labels and `AnalyticsEvent` cases/labels exist with the signatures used.

Overall: no hard compile errors were found in scope. GoogleMobileAds v12, UMP 3.x, StoreKit 2, Firebase RC/Analytics/Crashlytics and GameKit calls use the current API names. `#if canImport` blocks don't reference SDK types outside the guarded regions. SDK callbacks are moved to the main actor with `Task { @MainActor in }`. Codable decoding tolerates missing keys everywhere, and the switches are exhaustive.

## Issues found and fixed

| # | Severity | File:line (after the fix) | Issue | Fix |
|---|---|---|---|---|
| 1 | High (revenue data) | GameCore/AdsService.swift:384 | Every `paidEventHandler` logged the standard `ad_impression`. With AdMob linked to Firebase, AdMob already logs `ad_impression` with revenue, so revenue was counted twice and ROAS in Google Ads was broken. | Always log a custom `ad_revenue_paid` (ad_platform, ad_source, ad_format, ad_unit_name, value, currency, precision). Log `ad_impression` only when RC `analytics_manual_ad_impression` is true (default false). Precision is mapped by `rawValue`, so it does not depend on the enum case spelling in each SDK version. |
| 2 | High (feature) | GameCore/Analytics.swift:90 (+name/params) | No event for our own copy of ad revenue. | New case `adRevenuePaid(...)` → `ad_revenue_paid`. |
| 3 | Medium | GameCore/RemoteConfigService.swift:29-31, 50, 67-69, 89 | Booster coin prices were hardcoded in the UI (`UI/Bridges.swift` `priceCoins`). No RC flag for the manual ad_impression. | New RC keys `booster_price_ladybug`=400, `booster_price_magnifier`=300, `booster_price_undo`=300, `analytics_manual_ad_impression`=false (in-code fallbacks + plist + json; all 30 keys checked to match across the three). |
| 4 | Medium | GameCore/Economy.swift:331, 343 | No economy accessor for booster prices. | `func boosterPrice(_ b: BoosterID) -> Int` (RC, clamped to 0 or more) and an overload `buyAndUseBooster(_:level:moveIndex:)` that charges `boosterPrice(b)`. The old `buyAndUseBooster(_:priceCoins:level:moveIndex:)` is kept (backward compatible). |
| 5 | Medium | App/GameSessionBridge.swift (useLadybug/useHint/useUndo) | In-level purchases used the UI hardcoded `BoosterID.priceCoins`. | Now uses `Economy.shared.boosterPrice(...)`. |
| 6 | Medium (analytics) | App/GameSessionBridge.swift:197 | `level_complete.boosters_used` counted only `session.boostersUsed` (paid undo). In-level ladybug and magnifier were never counted. | The bridge counts in-level boosters itself (`boostersUsedInLevel`) and adds the pre-selected ones. |
| 7 | Low (analytics) | App/GameSessionBridge.swift:177 | `level_move.result` sent `partial/group`; spec 3.3 says `ok/wasted`. | `move.wasted ? "wasted" : "ok"`. |
| 8 | Low (analytics) | App/GameSessionBridge.swift:131 | `level_start.source` for Masterpiece was `event_special`; spec says `map/daily/event`. | `"event"`. |
| 9 | Low (logic) | App/GameSessionBridge.swift:324 | Quitting the tutorial from pause cost a life (giveUp already exempted the tutorial). | `quit` still logs `level_quit` but takes no life in the tutorial. |
| 10 | Low (robustness) | GameCore/RemoteConfigService.swift:122-147 | RC settings and plist defaults were applied only in `init`. If the singleton were ever created before `FirebaseApp.configure()`, the fetch interval and defaults would silently never be set. | `configureFirebaseIfNeeded()` runs once, from `init` and before every `fetch`. |
| 11 | Low (UX) | GameCore/AdsService.swift:144, 240 | A double tap could present a second full-screen ad while one was on screen. | Guard on `isShowingAd` (completion is still called). |
| 12 | Docs | docs/04-analytics-firebase.md 3.6 + section 4, GameCore/API.md | Docs said ad_impression is always manual. | Documented `ad_revenue_paid`, the RC flag (default false, why) and the new Economy API. |
| 13 | Tests | Tests/EconomyTests.swift | No coverage for the new API. | `testBoosterPricesFromRemoteConfig`, RC defaults for the new keys, `ad_revenue_paid` name/params. All existing Economy/Album test expectations were re-traced by hand against the code and the bundled cards_bugs.json (12 sets, 108 + 8 cards, rarities 1,1,1,1,2,2,3,4,5 per set). They hold. |

## Cross-boundary items (for the UI / docs owners)

1. **UI/Bridges.swift `BoosterID.priceCoins`** (used in ShopView.swift:134/145 and SquadBar.swift:165) is still hardcoded at 400/300/300. Switch it to `Economy.shared.boosterPrice(b)`: either mark `priceCoins` `@MainActor` and return `Economy.shared.boosterPrice(self)`, or replace the call sites. GameCore can't declare `priceCoins` itself because it would clash with the UI declaration.
2. **docs/05-ads-admob-googleads.md:43** names the custom event `ad_revenue_custom`. The code and doc 04 use `ad_revenue_paid` (as requested). Doc 05 should be renamed and should also mention the RC flag `analytics_manual_ad_impression`.
3. The new RC keys `booster_price_*` are not yet listed in doc 04 section 4. I only edited that doc for the ad_impression change, as instructed.

## Remaining risks (not changed)

- **No compiler run.** The hand check can't rule out type-checker timeouts or SDK header details. The most likely spots are the long arithmetic closures in SoundEngine.swift and the GMA v12 delegate name `ad(_:didFailToPresentFullScreenContentWithError:)`. That name matches Google's v12 Swift samples, but it is an optional `@objc` requirement: a wrong name would compile and then silently never fire.
- `@ObservedObject private var x = Economy.shared` in Views (Components.swift and the UI files) relies on the Xcode 16 SDK, where `View` is `@MainActor`. With Xcode 15 this gives main-actor warnings, and with Swift 6 mode it gives errors.
- Tests run inside the host app. The app's own singletons (LiveEvents/DailySystems/GameCenter `.shared`) also subscribe to the global `CoreBus`, so test signals mutate the real `SaveStore.shared`. Assertions use in-memory stores, so they pass, but a unit-test-only launch path (skipping `AppBootstrap.launch` under XCTest) would be cleaner.
- `Album` loads card content once at init. If RC `album_season_id` changes after a later fetch, only progress is reset (`ensureSeason`); the content file isn't reloaded until the next launch.
- `StoreService` records `totalSpent` in the store's local currency, while `payer_type` thresholds assume USD. It also logs `purchase` manually. If Firebase automatic in-app purchase logging for StoreKit 2 is ever enabled, purchases would be counted twice; keep it off or switch to `Analytics.logTransaction`.
- Killing the app mid-level costs no life: the `level_quit reason=app_background` path is not implemented.
- `ServerClock`: a device clock that is wrong by more than 10 minutes, even without tampering, blocks event rewards until it is corrected. This is by design, but expect support tickets.
- The ATT prompt (after level 3) comes after ads have started. This is allowed, but the first sessions serve non-personalized ads on iOS.
