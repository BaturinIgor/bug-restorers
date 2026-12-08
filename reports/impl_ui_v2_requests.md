# impl_ui_v2: requests to GameCore / Game / content owners (agent B)

UI/App code only uses published APIs. Everything listed here has a UI-side fallback, so nothing blocks the build.

## 1. Content string keys (agent A, doc 10 §5.3)
UI looks these up through `L(...)` and falls back to the raw key or to an id-derived name. They are still missing from Localizable.xcstrings:
- `museum.room.<id>.title` and the museum task titles (about 40 keys), plus `golden.task.*`.
- `skin.<id>.name` and `cosmetic.<id>.name` (about 41 keys). `SkinDef.name` / `CoreLocale.text` are used where available.

## 2. Analytics semantics
- `PhotoStudio.challengeURL` logs `photoShared` when the URL is built, which happens on tap, before the share sheet. A share the user cancels is still counted. Suggest a separate `logPhotoShared` that the UI calls from ShareLink completion (iOS 16 ShareLink has no completion callback, so a UIActivityViewController bridge would be needed).

## 3. API notes found during verification (no change needed, FYI)
- Jokers are an `Economy` extension (Jokers.swift), not `Album`. API.md lists them near Album, which is misleading.
- `AdsService.canOfferRewarded` exists both as a property and as `canOfferRewarded(_ placement:)`. UI now uses the placement form everywhere, so the `.secondPack` / `.adLadder` / `.extraLife` caps apply.
- `DailySystems` has both `static let rewardCycle` (v1) and the instance `rewardCycle` (v2, RC-driven). New UI uses the instance; the legacy DailyRewardView still uses the static one. Suggest deprecating the static.
- `Showcase.endTryOn` has an extra `placement:` param with a default; API.md omits it.
- `LevelFlowV2.isHardLevel(_:difficulty:)` has an extra defaulted param; API.md omits it.

## 4. Nice to have
- `Museum.roomTitle(_:)` / `GoldenHall.taskTitle(_:)` helpers that own the key format, so UI does not hardcode it.
- A `PopupQueue` hook for an incoming challenge link that arrives during a level. Today RootView holds it in `pendingChallenge` until home.
