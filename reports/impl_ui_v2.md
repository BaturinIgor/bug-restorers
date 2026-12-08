# impl_ui_v2: UI + App for monetization/economy 2 and the first 30 minutes (agent B)

Specs: docs/09, docs/10 §5.4 (UI checklist), docs/08 (game feel), docs/01 §9, reports/fix_round3.md.
Scope: BugRestorers/UI/**, BugRestorers/App/**, Localizable.xcstrings (add only). No edits to GameCore/, Game/, Tests/ or tools/.

## Implemented

### Home, museum and progressive disclosure
- Museum home is the main tab. It shows rooms, tasks with star cost, decor choice (2 free / Luxury / Premium), visitors, cash and the Golden Hall teaser, with a prominent Play button and a reachable level map.
- At most 5 home elements. Tabs and segments are revealed through FeatureGate, badges come from Badges, and PopupQueue shows one popup per session start.

### FTUE (doc 10), in UI/OnboardingScenes.swift
- Beat scenes: museum intro, try-on offer (and its retry after level 12), Today intro, first packs/chest, race teaser with notification pre-prompt, photo intro, room opened, Golden Doors cliffhanger.
- Pre-level scenes: new species, first hard level (hard music, gift).
- Quick-win levels 1-3 auto-advance in WinView.

### Boosters, in UI/BoosterUI.swift, GameView.swift and BoardCanvas.swift
- Pre-level picker (Net / Anthill, max 2, buy with coins or gems, "Рекомендуем" on a boss).
- In-level bar: Undo, Magnifier (long press opens X-ray), Ladybug, and "+" for Vacuum and Rainbow.
- Vacuum and Rainbow have a targeting mode with highlight and confirm bar; X-ray marks the second move.
- Boss card «Босс! Возьми буст», with the mercy plaque and fail streak; hard/boss level frame.
- Only unlocked boosters are shown. A coin price is shown only when `canBuyWithCoins`.

### Rescue (FailView)
- Near-miss header (cleared %, "one move short").
- Mini board with a ghost of the next move.
- Escalating price ladder from `continuePackages`, plus gift / ad / coins / gems / owned ladybug options, and a gem sheet.
- A toast confirms what the rescue granted.

### Ads
- Shown only where unlocked: the TodayView ads section (goal, piggy chest seals, weekly seals) with visible caps.
- All rewarded entry points use `canOfferRewarded(placement)`. This removed the deprecated second-pack ad.

### Skins
- Collections > Outfits: showcase hero, grid, dream, my outfits with "Послушать".
- Cinematic reveal (curtains, drumroll) and try-on.
- Per-skin eat FX, trail and crunch sound from skins.json (SkinFX / SkinPainter / RunStyle). Each legendary has its own run style.
- The squad bar shows equipped skins.

### Other screens
- Album jokers: panel, marks on cards, confirmation dialog. Calls go through `Economy.shared`.
- Photo restore (UI/PhotoViews.swift):
  - PhotosPicker, crop (drag, pinch, slider), pixelization preview and difficulty;
  - fragments to play;
  - ShareLink challenge, plus `onOpenURL` leading to PhotoChallengeView, and a challenges toggle in Settings.
- Golden Hall (UI/GoldenHallView.swift): dust motes, slots for gold paintings, pedestal skin, tasks, its own music theme.
- Блёстки appear only where relevant: album chest, win rows after collections are revealed, the showcase price.

### Strings
- About 244 en+ru keys were added to Localizable.xcstrings by an add-only merge. Every `L`/`LF` literal key in UI/App resolves.

## Files
- New:
  - UI/BoosterUI.swift
  - UI/OnboardingScenes.swift
  - UI/TodayView.swift
  - UI/CollectionsView.swift
  - UI/ShowcaseView.swift
  - UI/GoldenHallView.swift
  - UI/PhotoViews.swift
- Modified:
  - UI/BoardCanvas.swift, UI/SkinFX.swift, UI/GameView.swift
  - UI/FailView.swift, UI/WinView.swift, UI/LevelStartPopup.swift
  - UI/AlbumView.swift, UI/ShopView.swift, UI/SettingsView.swift
  - UI/SquadBar.swift, UI/MuseumScene.swift, UI/PaintingCompleteView.swift
  - UI/PackOpenView.swift, UI/AdLadderView.swift
  - App/RootView.swift (`finishPreLevel`, OverlayHostV2)
  - App/GameSessionBridge.swift
  - Resources/Localizable.xcstrings

## Verification (manual, no compiler)
Every symbol used was re-checked against the actual Swift definitions, not API.md:
- GameSession v2, OnboardingDirector, Museum, Showcase, GoldenHall, DailySystemsV2, AdsService, LiveEventsV2, Boosters, Gems, Rescue, LevelFlowV2, Jokers, PhotoStudio, FeatureGate, Badges / PopupQueue, AnalyticsV2 case signatures, LevelWinResult fields, Theme tokens.
- The Overlay switches (OverlayHost plus OverlayHostV2 with default) and the BeatID / PreLevelScene switches were checked for exhaustiveness.
- No iOS 17 APIs are used, there is no emoji, and Reduce Motion is honoured in the animated views.

Fixes made in the final pass:
- Album joker calls were moved from Album to Economy.
- The second-pack ad is now gated by `canOfferRewarded(.secondPack)`, which is always false in v2.
- The life ad uses the `.extraLife` placement cap and the ad ladder uses `.adLadder`.

## Open risks
- Nothing was compiled. Type-checker time on GameView/GameScreen is the most likely problem: big bodies were split, but some remain heavy.
- Content name keys for rooms, golden tasks and skins are owned by agent A. Until they land, UI shows fallbacks.
- `photoShared` is logged when the URL is built rather than on a confirmed share.
- web-playtest booster/boss marker: skipped (optional).
- Requests: reports/impl_ui_v2_requests.md.
